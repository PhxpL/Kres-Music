import CryptoKit
import Foundation

/// Finds the short silent loop that some albums have as their cover, on Apple Music's public pages.
public struct MovingCoverFinder: Sendable {
    public typealias Load = @Sendable (URL) async throws -> (Data, URLResponse)

    private static let pagesToTry = 3
    private static let lengthTolerance: TimeInterval = 3
    /// Sharp enough for a large cover without a download many times the size.
    private static let wantedSide = 960

    /// A list of loops by song and artist, kept by volunteers. Asked only when Apple's album has none.
    public static let communityList = URL(string: "https://vivimusicanvas.mkmdevilmi.workers.dev/canvas.json")!

    private let load: Load
    private let list: CommunityList?

    public init(load: Load? = nil, community: URL? = nil) {
        self.load = load ?? { try await ProxiedSession.shared.data(from: $0) }
        self.list = community.map(CommunityList.init)
    }

    /// The loop's file, or nil when the album has only a still cover. Throws when Apple cannot be reached.
    /// When `preferTall` is true, tries Apple's 3:4 portrait artwork (`motionDetailTall`) before square.
    public func loop(for track: Track, preferTall: Bool = false) async throws -> URL? {
        for page in try await albumPages(for: track) {
            let html = try await text(at: page)
            guard let master = Self.video(inPage: html, preferTall: preferTall) else { continue }
            guard let playlist = Self.bestPlaylist(in: try await text(at: master), at: master) else { continue }
            return Self.file(in: try await text(at: playlist), at: playlist)
        }
        return nil
    }

    // MARK: - Community list

    /// The list's loop for this very song, or nil. The whole list is downloaded, so no song is named to it.
    public func listedLoop(for track: Track) async throws -> URL? {
        guard let list else { return nil }
        let title = MatchText.titleKey(track.title)
        let artists = track.artists.reduce(into: Set<String>()) { $0.formUnion(MatchText.artistKeys($1.name)) }
        let album = track.album.map { MatchText.baseTitleKey($0.name) }
        let entry = try await list.entries(load).first { entry in
            guard MatchText.titleKey(entry.song) == title,
                  !artists.isDisjoint(with: MatchText.artistKeys(entry.artist)) else { return false }
            guard let album, let listed = entry.album, !listed.isEmpty else { return true }
            return MatchText.baseTitleKey(listed) == album
        }
        // Anyone may have written the address, so only the list's own host and Apple are followed.
        guard let url = entry.flatMap({ URL(string: $0.url) }), url.scheme == "https",
              url.host() == list.url.host() || Self.fromApple(url) != nil else { return nil }
        switch url.pathExtension.lowercased() {
        case "mp4":
            return url
        case "m3u8":
            guard let playlist = Self.bestPlaylist(in: try await text(at: url), at: url) else { return nil }
            return Self.file(in: try await text(at: playlist), at: playlist)
        default:
            return nil
        }
    }

    private actor CommunityList {
        struct Entry: Decodable {
            let song: String
            let artist: String
            let album: String?
            let url: String
        }
        private struct Body: Decodable { let items: [Entry] }

        let url: URL
        private var held: (entries: [Entry], at: Date)?

        init(url: URL) { self.url = url }

        func entries(_ load: Load) async throws -> [Entry] {
            if let held, held.at.timeIntervalSinceNow > -6 * 3600 { return held.entries }
            let (data, response) = try await load(url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let entries = try JSONDecoder().decode(Body.self, from: data).items
            held = (entries, Date())
            return entries
        }
    }

    private func text(at url: URL) async throws -> String {
        let (data, response) = try await load(url)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw AlbumImportError.requestFailed(status)
        }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Album

    private struct Search: Decodable {
        struct Song: Decodable {
            let trackName: String?
            let artistName: String?
            let collectionName: String?
            let collectionId: Int?
            let trackTimeMillis: Int?
            let collectionViewUrl: String?
        }
        let results: [Song]
    }

    /// The pages of the album this recording is on. A single, or a song with no album named, may use the
    /// album that carries the same recording. Any other cover would be the wrong picture.
    private func albumPages(for track: Track) async throws -> [URL] {
        guard let artist = track.artists.first?.name else { return [] }
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: "\(MatchText.plainTitle(track.title)) \(artist)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "25")
        ]
        let songs = try JSONDecoder().decode(Search.self, from: Data(try await text(at: components.url!).utf8)).results

        let title = MatchText.titleKey(track.title)
        let artists = track.artists.reduce(into: Set<String>()) { $0.formUnion(MatchText.artistKeys($1.name)) }
        let album = track.album.map { MatchText.baseTitleKey($0.name) }
        let isSingle = album == MatchText.baseTitleKey(track.title)
        var seen = Set<Int>()
        var own: [URL] = []
        var borrowed: [URL] = []
        for song in songs {
            guard MatchText.titleKey(song.trackName ?? "") == title,
                  !artists.isDisjoint(with: MatchText.artistKeys(song.artistName ?? "")) else { continue }
            let isOwn = album != nil && MatchText.baseTitleKey(song.collectionName ?? "") == album
            if !isOwn {
                guard album == nil || isSingle, let wanted = track.durationSeconds, let length = song.trackTimeMillis,
                      abs(wanted - TimeInterval(length) / 1000) <= Self.lengthTolerance else { continue }
            }
            guard let id = song.collectionId, seen.insert(id).inserted,
                  var page = song.collectionViewUrl.flatMap(URLComponents.init(string:)) else { continue }
            page.query = nil
            guard let url = page.url.flatMap(Self.fromApple) else { continue }
            if isOwn { own.append(url) } else { borrowed.append(url) }
        }
        return Array(own.prefix(Self.pagesToTry)) + Array(borrowed.prefix(Self.pagesToTry))
    }

    // MARK: - Video

    private static func video(inPage html: String, preferTall: Bool = false) -> URL? {
        if preferTall,
           let tall = html.firstMatch(of: /"motionDetailTall":\{.*?"video":"([^"]+\.m3u8)"/.dotMatchesNewlines()),
           let url = URL(string: String(tall.1)).flatMap(fromApple) {
            return url
        }
        guard let match = html.firstMatch(of: /"motionDetailSquare":\{.*?"video":"([^"]+\.m3u8)"/.dotMatchesNewlines()) else { return nil }
        return URL(string: String(match.1)).flatMap(fromApple)
    }

    /// What a page links to is only followed when it stays with Apple.
    private static func fromApple(_ url: URL) -> URL? {
        guard url.scheme == "https", let host = url.host()?.lowercased(), host.hasSuffix(".apple.com") else { return nil }
        return url
    }

    private static func bestPlaylist(in master: String, at url: URL) -> URL? {
        let lines = master.split(whereSeparator: \.isNewline).map(String.init)
        let choices = zip(lines, lines.dropFirst()).compactMap { info, name -> (side: Int, rate: Int, name: String)? in
            guard info.hasPrefix("#EXT-X-STREAM-INF:"), !name.hasPrefix("#"),
                  !info.contains("VIDEO-RANGE=PQ"), !info.contains("VIDEO-RANGE=HLG"),
                  let side = info.firstMatch(of: /RESOLUTION=(\d+)x/).flatMap({ Int($0.1) }),
                  let rate = info.firstMatch(of: /[:,]BANDWIDTH=(\d+)/).flatMap({ Int($0.1) }) else { return nil }
            return (side, rate, name)
        }
        let sharp = choices.filter { $0.side >= wantedSide }
        let best = sharp.min { ($0.rate, $0.side) < ($1.rate, $1.side) } ?? choices.max { $0.side < $1.side }
        return best.flatMap { URL(string: $0.name, relativeTo: url) }.flatMap { fromApple($0.absoluteURL) }
    }

    /// Apple cuts one file into parts, so the whole loop is that file.
    private static func file(in playlist: String, at url: URL) -> URL? {
        let names = Set(playlist.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") })
        guard names.count == 1, let name = names.first, name.hasSuffix(".mp4") else { return nil }
        return URL(string: String(name), relativeTo: url).flatMap { fromApple($0.absoluteURL) }
    }
}

/// Keeps the loops on this device, so a repeated album costs nothing.
public actor MovingCoverStore {
    public typealias Download = @Sendable (URL) async throws -> Data

    public static let shared = MovingCoverStore(
        folder: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.rush.moving-covers", isDirectory: true)
    )

    private static let largestLoop = 60 * 1024 * 1024

    private let folder: URL
    private let limit: Int
    private let finder: MovingCoverFinder
    private let download: Download
    private var lookups: [String: Task<URL?, any Error>] = [:]

    public init(
        folder: URL,
        limit: Int = 200 * 1024 * 1024,
        finder: MovingCoverFinder? = nil,
        download: Download? = nil
    ) {
        self.folder = folder
        self.limit = limit
        self.finder = finder ?? MovingCoverFinder(
            load: { try await MovingCoverStore.polite($0) }, community: MovingCoverFinder.communityList
        )
        self.download = download ?? { url in
            let (data, response) = try await MovingCoverStore.polite(url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            return data
        }
    }

    /// Decoration only: nothing is fetched while Low Data Mode is on.
    @Sendable public static func polite(_ url: URL) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.allowsConstrainedNetworkAccess = false
        return try await ProxiedSession.shared.data(for: request)
    }

    /// The same for every song of an album.
    public static func key(for track: Track) -> String {
        track.album.map { "\(track.artists.first?.name ?? "")\n\($0.name)" } ?? track.id
    }

    /// The loop for this song's cover, or nil when it has none or could not be fetched.
    /// Waterfall: Apple Music (Tall 3:4 if `preferTall`, else Square) → Community Canvas List → optional fallback resolver.
    public func file(
        for track: Track,
        preferTall: Bool = false,
        fallbackResolver: (@Sendable () async -> URL?)? = nil
    ) async -> URL? {
        let baseKey = Self.key(for: track)
        let key = preferTall ? "tall:\(baseKey)" : baseKey
        let lookup = lookups[key] ?? Task { try await save(finder.loop(for: track, preferTall: preferTall)) }
        lookups[key] = lookup
        do {
            if let file = try await lookup.value {
                if FileManager.default.fileExists(atPath: file.path) { return file }
                lookups[key] = nil
                return nil
            }
            // Apple's answer holds for the whole album, the community list's only for this song.
            if let listed = try? await save(finder.listedLoop(for: track)) {
                return listed
            }
            // Final optional fallback (e.g. Rust `kres-canvas` iTunes preview video resolver).
            if let fallbackResolver, let remote = await fallbackResolver() {
                return try? await save(remote)
            }
            return nil
        } catch {
            // Not the same as "has none": the next time this song plays, ask again.
            lookups[key] = nil
            return nil
        }
    }

    private func save(_ remote: URL?) async throws -> URL? {
        guard let remote else { return nil }
        let file = folder.appendingPathComponent("\(remote.absoluteString.sha256Hex).mp4")
        if FileManager.default.fileExists(atPath: file.path) { return file }

        let data = try await download(remote)
        guard data.count <= Self.largestLoop else { return nil }
        try SecureFileStore.writeAtomic(data, to: file)
        SecureFileStore.excludeFromBackup(folder)
        trim(keeping: file)
        return file
    }

    private func trim(keeping newest: URL) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        var entries = files.compactMap { file -> (file: URL, size: Int, date: Date)? in
            guard let values = try? file.resourceValues(forKeys: keys) else { return nil }
            return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
        entries.sort { $0.date < $1.date }
        var total = entries.reduce(0) { $0 + $1.size }
        for entry in entries where total > limit && entry.file.lastPathComponent != newest.lastPathComponent {
            try? FileManager.default.removeItem(at: entry.file)
            total -= entry.size
        }
    }
}
