import Foundation

public struct MusicLinkResolution: Sendable, Equatable {
    public let link: MusicTrackLink
    public let sourceTitle: String?
    public let sourceArtist: String?
    public let tracks: [Track]
    public let isExactMatch: Bool

    public init(
        link: MusicTrackLink,
        sourceTitle: String?,
        sourceArtist: String?,
        tracks: [Track],
        isExactMatch: Bool
    ) {
        self.link = link
        self.sourceTitle = sourceTitle
        self.sourceArtist = sourceArtist
        self.tracks = tracks
        self.isExactMatch = isExactMatch
    }
}

public enum MusicLinkResolverError: Error, LocalizedError, Sendable {
    case notFound
    case unreadableMetadata
    case requestFailed(Int)

    public var errorDescription: String? {
        switch self {
        case .notFound:
            return String(localized: "Couldn't find a playable song for that link.")
        case .unreadableMetadata:
            return String(localized: "Couldn't read song details from that link.")
        case .requestFailed(let status):
            return String(localized: "The music service returned HTTP \(status).")
        }
    }
}

/// Resolves single-track links (YouTube, Apple Music, Spotify) to playable YouTube Music tracks
/// via `ProxiedSession`, with strict host/ID validation and bounded in-memory caching.
public actor MusicLinkResolver {
    public static let shared = MusicLinkResolver()

    public typealias Load = @Sendable (URL) async throws -> (Data, URLResponse)
    public typealias LookupYouTube = @Sendable (String) async throws -> Track?
    public typealias SearchSongs = @Sendable (String) async throws -> [Track]

    private static let maxResponseBytes = 2 * 1024 * 1024
    private static let maxCacheEntries = 32

    private let load: Load
    private let lookupYouTube: LookupYouTube
    private let searchSongs: SearchSongs

    private var cache: [MusicTrackLink: MusicLinkResolution] = [:]
    private var cacheOrder: [MusicTrackLink] = []

    public init(
        load: Load? = nil,
        lookupYouTube: LookupYouTube? = nil,
        searchSongs: SearchSongs? = nil
    ) {
        self.load = load ?? { try await ProxiedSession.shared.data(from: $0) }
        self.lookupYouTube = lookupYouTube ?? { videoId in
            let next = try await InnerTubeClient.shared.nextQueue(videoId: videoId)
            return next.tracks.first(where: { $0.id == videoId }) ?? next.tracks.first
        }
        self.searchSongs = searchSongs ?? { query in
            try await InnerTubeClient.shared.searchSongs(query: query)
        }
    }

    public func resolve(_ link: MusicTrackLink) async throws -> MusicLinkResolution {
        if let cached = cache[link] {
            touchCache(link)
            return cached
        }

        let resolution: MusicLinkResolution
        switch link {
        case .youTube(let videoId):
            resolution = try await resolveYouTube(link: link, videoId: videoId)
        case .appleMusic(let storefront, let trackId):
            let imported = try await fetchAppleTrack(storefront: storefront, trackId: trackId)
            resolution = try await matchImportedTrack(imported, link: link)
        case .spotify(let trackId):
            let imported = try await fetchSpotifyTrack(trackId: trackId)
            resolution = try await matchImportedTrack(imported, link: link)
        }

        if !resolution.tracks.isEmpty {
            storeCache(resolution, for: link)
        }
        return resolution
    }

    public func clearCache() {
        cache.removeAll()
        cacheOrder.removeAll()
    }

    private func resolveYouTube(link: MusicTrackLink, videoId: String) async throws -> MusicLinkResolution {
        if let track = try await lookupYouTube(videoId) {
            return MusicLinkResolution(
                link: link,
                sourceTitle: track.title,
                sourceArtist: track.artistDisplay,
                tracks: [track],
                isExactMatch: true
            )
        }
        throw MusicLinkResolverError.notFound
    }

    private func matchImportedTrack(_ source: ImportedTrack, link: MusicTrackLink) async throws -> MusicLinkResolution {
        let plainTitle = MatchText.plainTitle(source.title)
        let query = "\(plainTitle) \(source.artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw MusicLinkResolverError.unreadableMetadata }

        let candidates = try await searchSongs(query)
        let ranked: [Track]
        let isExact: Bool

        switch TrackMatcher.match(source, in: candidates) {
        case .matched(let best):
            ranked = [best] + candidates.filter { $0.id != best.id }
            isExact = true
        case .uncertain(let possible):
            let ids = Set(possible.map(\.id))
            ranked = possible + candidates.filter { !ids.contains($0.id) }
            isExact = false
        case .notFound:
            ranked = candidates
            isExact = false
        }

        guard !ranked.isEmpty else { throw MusicLinkResolverError.notFound }
        return MusicLinkResolution(
            link: link,
            sourceTitle: source.title,
            sourceArtist: source.artist.isEmpty ? nil : source.artist,
            tracks: Array(ranked.prefix(10)),
            isExactMatch: isExact
        )
    }

    private func fetchAppleTrack(storefront: String, trackId: String) async throws -> ImportedTrack {
        var comps = URLComponents(string: "https://itunes.apple.com/lookup")
        comps?.queryItems = [
            URLQueryItem(name: "id", value: trackId),
            URLQueryItem(name: "country", value: storefront),
            URLQueryItem(name: "entity", value: "song")
        ]
        guard let url = comps?.url else { throw MusicLinkResolverError.unreadableMetadata }
        let data = try await fetchBoundedData(url)
        let decoded = try JSONDecoder().decode(AppleLookupResponse.self, from: data)
        guard let song = decoded.results.first(where: { ($0.trackName ?? "").isEmpty == false }),
              let title = song.trackName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else {
            throw MusicLinkResolverError.notFound
        }
        return ImportedTrack(
            title: title,
            artist: song.artistName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            album: song.collectionName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            durationSeconds: song.trackTimeMillis.flatMap { $0 > 0 ? TimeInterval($0) / 1000 : nil },
            isExplicit: song.trackExplicitness == "explicit"
        )
    }

    private func fetchSpotifyTrack(trackId: String) async throws -> ImportedTrack {
        guard let url = URL(string: "https://open.spotify.com/embed/track/\(trackId)") else {
            throw MusicLinkResolverError.unreadableMetadata
        }
        guard let data = try? await fetchBoundedData(url),
              let html = String(data: data, encoding: .utf8),
              let json = Self.extractNextDataJSON(from: html),
              let jsonData = json.data(using: .utf8) else {
            throw MusicLinkResolverError.unreadableMetadata
        }
        let page = try JSONDecoder().decode(SpotifyEmbedPage.self, from: jsonData)
        guard let entity = page.props.pageProps.state?.data.entity else {
            throw page.props.pageProps.status == 404
                ? MusicLinkResolverError.notFound
                : MusicLinkResolverError.unreadableMetadata
        }
        let rawTitle = (entity.name ?? entity.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawTitle.isEmpty else { throw MusicLinkResolverError.unreadableMetadata }

        let artistNames = (entity.artists ?? [])
            .compactMap { $0.name?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let fallbackArtist = (entity.subtitle ?? "")
            .replacingOccurrences(of: "\u{a0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = artistNames.isEmpty ? fallbackArtist : artistNames.joined(separator: ", ")

        return ImportedTrack(
            title: rawTitle,
            artist: artist,
            album: entity.album?.name ?? "",
            durationSeconds: entity.duration.flatMap { $0 > 0 ? TimeInterval($0) / 1000 : nil },
            isExplicit: entity.isExplicit ?? false
        )
    }

    private func fetchBoundedData(_ url: URL) async throws -> Data {
        let (data, response) = try await load(url)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 404 ? MusicLinkResolverError.notFound : MusicLinkResolverError.requestFailed(status)
        }
        guard data.count <= Self.maxResponseBytes else {
            throw MusicLinkResolverError.unreadableMetadata
        }
        return data
    }

    private static func extractNextDataJSON(from html: String) -> String? {
        guard let start = html.range(of: #"<script id="__NEXT_DATA__"[^>]*>"#, options: .regularExpression),
              let end = html.range(of: "</script>", range: start.upperBound..<html.endIndex) else {
            return nil
        }
        return String(html[start.upperBound..<end.lowerBound])
    }

    private func touchCache(_ key: MusicTrackLink) {
        if let idx = cacheOrder.firstIndex(of: key), idx != cacheOrder.count - 1 {
            cacheOrder.remove(at: idx)
            cacheOrder.append(key)
        }
    }

    private func storeCache(_ value: MusicLinkResolution, for key: MusicTrackLink) {
        if let idx = cacheOrder.firstIndex(of: key) {
            cacheOrder.remove(at: idx)
        }
        cacheOrder.append(key)
        cache[key] = value
        while cacheOrder.count > Self.maxCacheEntries {
            let evicted = cacheOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }
}

private struct AppleLookupResponse: Decodable {
    struct Item: Decodable {
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let trackTimeMillis: Double?
        let trackExplicitness: String?
    }
    let results: [Item]
}

private struct SpotifyEmbedPage: Decodable {
    let props: SpotifyEmbedProps
}
private struct SpotifyEmbedProps: Decodable {
    let pageProps: SpotifyEmbedPageProps
}
private struct SpotifyEmbedPageProps: Decodable {
    let status: Int?
    let state: SpotifyEmbedState?
}
private struct SpotifyEmbedState: Decodable {
    let data: SpotifyEmbedBody
}
private struct SpotifyEmbedBody: Decodable {
    let entity: SpotifyEmbedEntity?
}
private struct SpotifyEmbedEntity: Decodable {
    let name: String?
    let title: String?
    let subtitle: String?
    let artists: [SpotifyEmbedNamed]?
    let album: SpotifyEmbedNamed?
    let duration: Double?
    let isExplicit: Bool?
}
private struct SpotifyEmbedNamed: Decodable {
    let name: String?
}
