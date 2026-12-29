import Foundation
import os

private let appleCatalogLog = Logger(subsystem: "com.kresmusic", category: "AppleMusicCatalog")

/// An album or playlist link copied from Apple Music:
/// `music.apple.com/{storefront}/{album|playlist}/{name}/{id}`.
public struct AppleMusicLink: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable { case album, playlist }

    public let kind: Kind
    public let storefront: String
    public let id: String

    private static let hosts: Set<String> = ["music.apple.com", "geo.music.apple.com", "itunes.apple.com"]

    public init?(_ text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              Self.hosts.contains(url.host()?.lowercased() ?? "") else { return nil }

        // The name is optional, and a `?i=` song link still points at its album.
        let path = url.pathComponents.filter { $0 != "/" }
        guard (3...4).contains(path.count), path[0].count == 2,
              let kind = Kind(rawValue: path[1]) else { return nil }

        var id = path[path.count - 1]
        switch kind {
        case .album:
            if id.hasPrefix("id") { id.removeFirst(2) }
            guard !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        case .playlist:
            // "pl.…" for Apple's own, "pl.u-…" for a person's. It goes back into a URL,
            // so nothing but those characters is let through.
            guard id.hasPrefix("pl."),
                  id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) }) else { return nil }
        }

        self.kind = kind
        self.storefront = path[0].lowercased()
        self.id = id
    }
}

public struct ImportedTrack: Sendable, Hashable {
    public let title: String
    public let artist: String
    public let album: String
    public let durationSeconds: TimeInterval?
    public let isExplicit: Bool
    public let isrc: String?

    public init(title: String, artist: String, album: String, durationSeconds: TimeInterval?, isExplicit: Bool, isrc: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSeconds = durationSeconds
        self.isExplicit = isExplicit
        self.isrc = isrc
    }
}

public struct ImportedAlbum: Sendable, Hashable {
    public let title: String
    public let artist: String
    public let tracks: [ImportedTrack]
    /// Songs the album has that Apple did not send, so they cannot be imported.
    public let missingTrackCount: Int

    public init(title: String, artist: String, tracks: [ImportedTrack], missingTrackCount: Int = 0) {
        self.title = title
        self.artist = artist
        self.tracks = tracks
        self.missingTrackCount = missingTrackCount
    }
}

public enum AlbumImportError: Error, Equatable, LocalizedError {
    case albumNotFound
    case unreadablePage
    case noSongs
    case requestFailed(Int)

    public var errorDescription: String? {
        switch self {
        case .albumNotFound: return String(localized: "Apple Music has nothing public at that link.")
        case .unreadablePage: return String(localized: "Apple Music's playlist page has changed, so it could not be read.")
        case .noSongs: return String(localized: "Apple Music did not list any songs there.")
        case .requestFailed(let status): return String(localized: "Apple Music refused the request (HTTP \(status)). Try again in a minute.")
        }
    }
}

/// Reads track lists without a developer token or sign-in: albums from Apple's public
/// lookup service, playlists (which it does not cover) from their public web page.
public struct AppleMusicCatalog: Sendable {
    public typealias Load = @Sendable (URL) async throws -> (Data, URLResponse)

    private let load: Load

    public init(load: Load? = nil) {
        self.load = load ?? { try await ProxiedSession.shared.data(from: $0) }
    }

    /// The songs behind a link. A playlist comes back in the same shape, with its curator
    /// as the artist and each song keeping the album it is from.
    public func album(for link: AppleMusicLink) async throws -> ImportedAlbum {
        if link.kind == .playlist { return try await playlist(for: link) }

        guard var components = URLComponents(string: "https://itunes.apple.com/lookup") else {
            throw AlbumImportError.unreadablePage
        }
        components.queryItems = [
            URLQueryItem(name: "id", value: link.id),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: link.storefront),
            URLQueryItem(name: "limit", value: "200")
        ]
        guard let url = components.url else {
            throw AlbumImportError.unreadablePage
        }
        return try Self.parse(try await data(from: url))
    }

    private func playlist(for link: AppleMusicLink) async throws -> ImportedAlbum {
        // The name in the path is ignored by Apple, so any will do.
        guard let url = URL(string: "https://music.apple.com/\(link.storefront)/playlist/x/\(link.id)") else {
            throw AlbumImportError.unreadablePage
        }
        return try Self.parsePage(String(decoding: try await data(from: url), as: UTF8.self))
    }

    private func data(from url: URL) async throws -> Data {
        let (data, response) = try await load(url)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 404 ? AlbumImportError.albumNotFound : AlbumImportError.requestFailed(status)
        }
        return data
    }

    private static func parsePage(_ html: String) throws -> ImportedAlbum {
        guard let json = script(withID: "serialized-server-data", in: html) else {
            throw AlbumImportError.unreadablePage
        }
        let page: Page
        do {
            page = try JSONDecoder().decode(Page.self, from: Data(json.utf8))
        } catch {
            appleCatalogLog.debug("Failed to decode Apple Music page payload: \(error.localizedDescription, privacy: .public)")
            throw AlbumImportError.unreadablePage
        }
        guard let sections = page.data.first?.data.sections else { throw AlbumImportError.unreadablePage }
        func items(_ kind: String) -> [PageItem] {
            sections.filter { $0.itemKind == kind }.flatMap { $0.items ?? [] }
        }

        guard let header = items("containerDetailHeaderLockup").first,
              let title = header.title else { throw AlbumImportError.unreadablePage }
        let tracks = items("trackLockup").compactMap { item -> ImportedTrack? in
            guard let name = item.title else { return nil }
            return ImportedTrack(
                title: name,
                artist: item.artistName ?? "",
                album: item.tertiaryLinks?.first?.title ?? "",
                durationSeconds: item.duration.map { TimeInterval($0) / 1000 },
                isExplicit: item.showExplicitBadge ?? false
            )
        }
        guard !tracks.isEmpty else { throw AlbumImportError.noSongs }

        // Public playlists state their size; personal ones only in the text under the list.
        let stated = script(withID: "schema:music-playlist", in: html)
            .flatMap { try? JSONDecoder().decode(Summary.self, from: Data($0.utf8)).numTracks }
        let footer = items("containerDetailTracklistFooterLockup").first?.description ?? ""
        let counted = Int(footer.prefix { $0.isNumber || $0 == "," }.filter(\.isNumber))

        return ImportedAlbum(
            title: title,
            artist: header.subtitleLinks?.first?.title ?? "Apple Music",
            tracks: tracks,
            missingTrackCount: max(0, (stated ?? counted ?? tracks.count) - tracks.count)
        )
    }

    /// The text of the page's `<script>` with this id, which may or may not be quoted.
    private static func script(withID id: String, in html: String) -> String? {
        let pattern = "<script[^>]*\\sid=\"?" + NSRegularExpression.escapedPattern(for: id) + "\"?[\\s>]"
        guard let start = html.range(of: pattern, options: .regularExpression),
              let open = html.range(of: ">", range: html.index(before: start.upperBound)..<html.endIndex),
              let close = html.range(of: "</script>", range: open.upperBound..<html.endIndex) else { return nil }
        return String(html[open.upperBound..<close.lowerBound])
    }

    private struct Summary: Decodable {
        let numTracks: Int?
    }

    private struct Page: Decodable {
        struct Entry: Decodable { let data: Body }
        struct Body: Decodable { let sections: [Section] }
        struct Section: Decodable {
            let itemKind: String?
            let items: [PageItem]?

            private enum Key: CodingKey { case itemKind, items }

            // The page has many other sections, shaped however Apple likes.
            init(from decoder: Decoder) throws {
                let values = try decoder.container(keyedBy: Key.self)
                itemKind = try? values.decode(String.self, forKey: .itemKind)
                items = try? values.decode([PageItem].self, forKey: .items)
            }
        }
        let data: [Entry]
    }

    private struct PageItem: Decodable {
        struct Link: Decodable { let title: String? }
        let title: String?
        let artistName: String?
        let duration: Int?
        let showExplicitBadge: Bool?
        let subtitleLinks: [Link]?
        let tertiaryLinks: [Link]?
        let description: String?
    }

    private static func parse(_ data: Data) throws -> ImportedAlbum {
        let items = try JSONDecoder().decode(Lookup.self, from: data).results
        guard let collection = items.first(where: { $0.wrapperType == "collection" }),
              let title = collection.collectionName else { throw AlbumImportError.albumNotFound }

        let songs = items
            .filter { $0.wrapperType == "track" && $0.kind == "song" && $0.trackName != nil }
            .sorted { ($0.discNumber ?? 1, $0.trackNumber ?? 0) < ($1.discNumber ?? 1, $1.trackNumber ?? 0) }
        guard !songs.isEmpty else { throw AlbumImportError.noSongs }

        let artist = collection.artistName ?? ""
        // Only each disc's own count is reliable; the album's also counts booklets and the like.
        let listed = Dictionary(grouping: songs) { $0.discNumber ?? 1 }
            .values.reduce(0) { total, disc in total + (disc.compactMap(\.trackCount).max() ?? disc.count) }

        return ImportedAlbum(
            title: title,
            artist: artist,
            tracks: songs.map { song in
                ImportedTrack(
                    title: song.trackName ?? "",
                    artist: song.artistName ?? artist,
                    album: title,
                    durationSeconds: song.trackTimeMillis.map { TimeInterval($0) / 1000 },
                    isExplicit: song.trackExplicitness == "explicit"
                )
            },
            missingTrackCount: max(0, listed - songs.count)
        )
    }

    private struct Lookup: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let wrapperType: String?
        let kind: String?
        let collectionName: String?
        let artistName: String?
        let trackName: String?
        let discNumber: Int?
        let trackNumber: Int?
        let trackCount: Int?
        let trackTimeMillis: Int?
        let trackExplicitness: String?
    }
}
