import Foundation
import os

private let spotifyLog = Logger(subsystem: "com.kresmusic", category: "SpotifyCatalog")

/// An album or playlist link copied from Spotify, as a web address or a `spotify:` one.
public struct SpotifyLink: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable { case album, playlist }

    public let kind: Kind
    public let id: String

    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String]
        if text.lowercased().hasPrefix("spotify:") {
            parts = text.split(separator: ":").dropFirst().map(String.init)
        } else {
            guard let url = URL(string: text.contains("://") ? text : "https://" + text),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  url.host()?.lowercased() == "open.spotify.com" else { return nil }
            parts = url.pathComponents.filter { $0 != "/" }
            // Links copied outside the US carry a language, such as "intl-th".
            if parts.first?.hasPrefix("intl-") == true { parts.removeFirst() }
        }
        guard parts.count == 2, let kind = Kind(rawValue: parts[0]), parts[1].count == 22,
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        self.kind = kind
        self.id = parts[1]
    }
}

public enum SpotifyImportError: Error, Equatable, LocalizedError {
    case notFound
    case unreadablePage
    case noSongs
    case requestFailed(Int)

    public var errorDescription: String? {
        switch self {
        case .notFound: return String(localized: "Spotify has nothing public at that link.")
        case .unreadablePage: return String(localized: "Spotify's page has changed, so it could not be read.")
        case .noSongs: return String(localized: "Spotify did not list any songs there.")
        case .requestFailed(let status): return String(localized: "Spotify refused the request (HTTP \(status)). Try again in a minute.")
        }
    }
}

/// Reads track lists without a sign-in, from the public page Spotify makes for embedding.
/// That page lists 100 songs at most; the rest are reported as missing.
public struct SpotifyCatalog: Sendable {
    private let load: AppleMusicCatalog.Load

    public init(load: AppleMusicCatalog.Load? = nil) {
        self.load = load ?? { try await ProxiedSession.shared.data(from: $0) }
    }

    /// Comes back in the same shape as an Apple Music import, so the same matching applies.
    public func album(for link: SpotifyLink) async throws -> ImportedAlbum {
        let html = try await page("https://open.spotify.com/embed/\(link.kind.rawValue)/\(link.id)")
        guard let json = Self.pageData(in: html) else {
            throw SpotifyImportError.unreadablePage
        }
        let decodedPage: Page
        do {
            decodedPage = try JSONDecoder().decode(Page.self, from: Data(json.utf8))
        } catch {
            spotifyLog.debug("Failed to decode Spotify embed payload: \(error.localizedDescription, privacy: .public)")
            throw SpotifyImportError.unreadablePage
        }
        let props = decodedPage.props.pageProps
        guard let list = props.state?.data.entity else {
            throw props.status == 404 ? SpotifyImportError.notFound : .unreadablePage
        }
        guard !list.trackList.isEmpty else { throw SpotifyImportError.noSongs }

        // Only the full page says how many songs there really are, and only as a hint to show.
        var total = list.trackList.count
        if link.kind == .playlist,
           let full = try? await page("https://open.spotify.com/playlist/\(link.id)"),
           let count = Self.songCount(in: full) {
            total = max(total, count)
        }

        return ImportedAlbum(
            title: list.title,
            artist: list.subtitle ?? "Spotify",
            tracks: list.trackList.map { song in
                ImportedTrack(
                    title: song.title,
                    // Spotify joins the names with a non-breaking space.
                    artist: (song.subtitle ?? "").replacingOccurrences(of: "\u{a0}", with: " "),
                    album: link.kind == .album ? list.title : "",
                    durationSeconds: song.duration.flatMap { $0 > 0 ? TimeInterval($0) / 1000 : nil },
                    isExplicit: song.isExplicit ?? false
                )
            },
            missingTrackCount: total - list.trackList.count
        )
    }

    private func page(_ address: String) async throws -> String {
        guard let url = URL(string: address) else { throw SpotifyImportError.unreadablePage }
        let (data, response) = try await load(url)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 404 ? SpotifyImportError.notFound : .requestFailed(status)
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func pageData(in html: String) -> String? {
        guard let start = html.range(of: #"<script id="__NEXT_DATA__"[^>]*>"#, options: .regularExpression),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex) else { return nil }
        return String(html[start.upperBound..<end.lowerBound])
    }

    private static func songCount(in html: String) -> Int? {
        guard let match = html.firstMatch(of: /music:song_count" content="(\d+)"/) else { return nil }
        return Int(match.1)
    }

    private struct Page: Decodable {
        struct Props: Decodable { let pageProps: PageProps }
        struct PageProps: Decodable {
            let status: Int?
            let state: State?
        }
        struct State: Decodable { let data: Body }
        struct Body: Decodable { let entity: List }
        let props: Props
    }

    private struct List: Decodable {
        struct Song: Decodable {
            let title: String
            let subtitle: String?
            let duration: Int?
            let isExplicit: Bool?
        }
        let title: String
        let subtitle: String?
        let trackList: [Song]
    }
}

/// A link from any service songs can be imported from.
public enum ImportLink: Sendable, Hashable {
    public enum Service: String, Sendable {
        case appleMusic = "Apple Music", spotify = "Spotify"
    }

    case appleMusic(AppleMusicLink)
    case spotify(SpotifyLink)

    public init?(_ text: String) {
        if let link = AppleMusicLink(text) {
            self = .appleMusic(link)
        } else if let link = SpotifyLink(text) {
            self = .spotify(link)
        } else {
            return nil
        }
    }

    public var service: Service {
        switch self {
        case .appleMusic: .appleMusic
        case .spotify: .spotify
        }
    }

    public func album() async throws -> ImportedAlbum {
        switch self {
        case .appleMusic(let link): try await AppleMusicCatalog().album(for: link)
        case .spotify(let link): try await SpotifyCatalog().album(for: link)
        }
    }
}
