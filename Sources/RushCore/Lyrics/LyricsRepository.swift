import Foundation

public actor LyricsRepository {
    public static let shared = LyricsRepository()

    private static let maxCacheEntries = 128
    private static let titleCleanupRegexes: [NSRegularExpression] = [
        #"\s*\(Official[^)]*\)"#,
        #"\s*\[Official[^\]]*\]"#,
        #"\s*\(Lyrics?\)"#,
        #"\s*\(Audio\)"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    private struct InFlightEntry {
        let token: UUID
        let task: Task<LyricDocument?, Never>
        var waiters: Set<UUID>
    }

    private let session: ProxiedSession
    private var cache: [String: LyricDocument] = [:]
    private var cacheOrder: [String] = []
    private var inFlight: [String: InFlightEntry] = [:]

    public typealias NativeLyrics = @Sendable (_ videoId: String) async -> String?

    private let nativeLyrics: NativeLyrics?

    /// Without `nativeLyrics`, YouTube Music is asked. That is a direct call and not a default closure:
    /// debug builds from Xcode 26.5 and 26.6 gave such a closure too little memory, and it crashed.
    public init(session: URLSession? = nil, nativeLyrics: NativeLyrics? = nil) {
        self.session = session.map(ProxiedSession.init(fixed:)) ?? .shared
        self.nativeLyrics = nativeLyrics
    }

    /// Lyrics as YouTube Music has them, which are not timed.
    private func untimedLyrics(videoId: String) async -> LyricDocument? {
        let text: String?
        if let nativeLyrics {
            text = await nativeLyrics(videoId)
        } else {
            text = try? await InnerTubeClient.shared.lyrics(videoId: videoId)
        }
        let lines = LRCParser.parsePlain(text ?? "")
        return lines.isEmpty ? nil : LyricDocument(source: .youtubeMusic, lines: lines, isSynced: false)
    }

    /// The lyrics sites are run by other people and get the title and artist. Without them,
    /// only YouTube Music is asked, which knows the song anyway.
    public func fetchLyrics(for track: Track, asksLyricsSites: Bool = true) async -> LyricDocument? {
        if let cached = cache[track.id] {
            touchCacheKey(track.id)
            return cached
        }
        guard asksLyricsSites else {
            // Not cached, so the timed version is still looked for next time.
            return await untimedLyrics(videoId: track.id)
        }
        let waiterId = UUID()
        if let existing = inFlight[track.id], !existing.task.isCancelled {
            let token = existing.token
            let task = existing.task
            var updated = existing
            updated.waiters.insert(waiterId)
            inFlight[track.id] = updated
            let doc = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                Task { await self.releaseWaiter(trackId: track.id, token: token, waiterId: waiterId, cancelIfEmpty: true) }
            }
            releaseWaiter(trackId: track.id, token: token, waiterId: waiterId, cancelIfEmpty: false)
            if let doc {
                storeCache(doc, forKey: track.id)
            }
            return doc
        }

        let session = self.session
        let task = Task<LyricDocument?, Never> {
            await self.fetchFromProviders(for: track, session: session)
        }

        let token = UUID()
        inFlight[track.id] = InFlightEntry(token: token, task: task, waiters: [waiterId])
        let doc = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { await self.releaseWaiter(trackId: track.id, token: token, waiterId: waiterId, cancelIfEmpty: true) }
        }
        releaseWaiter(trackId: track.id, token: token, waiterId: waiterId, cancelIfEmpty: false)
        if let doc {
            storeCache(doc, forKey: track.id)
        }
        return doc
    }

    private func fetchFromProviders(for track: Track, session: ProxiedSession) async -> LyricDocument? {
        guard !Task.isCancelled else { return nil }
        let title = Self.cleanTitle(track.title)
        // Never search for the "Unknown Artist" placeholder.
        let artist = track.artists.first?.name ?? ""
        let artistNames = track.artists.map(\.name)
        let durationSec = Int((track.durationSeconds ?? 0).rounded())
        let album = track.album?.name

        // Fetch top 4 providers concurrently, returning in strict priority order so
        // structured concurrency cancels remaining lower-priority requests on hit.
        async let betterDoc = Self.fetchBetterLyrics(
            title: title, artist: artist, durationSec: durationSec, album: album, session: session
        )
        async let lrcRedDoc = Self.fetchLrcRed(
            title: title, artists: artistNames, durationSec: durationSec, session: session
        )
        async let simpMusicDoc = Self.fetchSimpMusic(trackId: track.id, session: session)
        async let lrclibDoc = Self.fetchLRCLib(
            title: title, artist: artist, durationSec: durationSec, album: album, session: session
        )

        if let doc = await betterDoc { return doc }
        guard !Task.isCancelled else { return nil }
        if let doc = await lrcRedDoc { return doc }
        guard !Task.isCancelled else { return nil }
        if let doc = await simpMusicDoc { return doc }
        guard !Task.isCancelled else { return nil }
        if let doc = await lrclibDoc { return doc }
        guard !Task.isCancelled else { return nil }
        // 5. YouTube Music native lyrics fallback
        return await untimedLyrics(videoId: track.id)
    }

    private func releaseWaiter(trackId: String, token: UUID, waiterId: UUID, cancelIfEmpty: Bool) {
        guard var entry = inFlight[trackId], entry.token == token else { return }
        entry.waiters.remove(waiterId)
        if entry.waiters.isEmpty {
            inFlight.removeValue(forKey: trackId)
            if cancelIfEmpty {
                entry.task.cancel()
            }
        } else {
            inFlight[trackId] = entry
        }
    }

    private func touchCacheKey(_ key: String) {
        if let idx = cacheOrder.firstIndex(of: key), idx != cacheOrder.count - 1 {
            cacheOrder.remove(at: idx)
            cacheOrder.append(key)
        }
    }

    private func storeCache(_ doc: LyricDocument, forKey key: String) {
        if let idx = cacheOrder.firstIndex(of: key) {
            cacheOrder.remove(at: idx)
        }
        cacheOrder.append(key)
        cache[key] = doc
        while cacheOrder.count > Self.maxCacheEntries {
            let evicted = cacheOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }
}

// MARK: - Providers

extension LyricsRepository {

    private nonisolated static func fetchBetterLyrics(
        title: String,
        artist: String,
        durationSec: Int,
        album: String?,
        session: ProxiedSession
    ) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lyrics-api.boidu.dev/getLyrics")
        var items = [
            URLQueryItem(name: "s", value: title),
            URLQueryItem(name: "a", value: artist)
        ]
        if durationSec > 0 { items.append(URLQueryItem(name: "d", value: "\(durationSec)")) }
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "al", value: album)) }
        comps?.queryItems = items

        guard let url = comps?.url, let body = await getText(url, session: session) else { return nil }
        if let ttml = extractTTMLPayload(from: body) {
            let lines = TTMLParser.parse(ttml)
            if !lines.isEmpty {
                return LyricDocument(source: .betterLyrics, lines: lines, isSynced: true)
            }
        }
        let lrcLines = LRCParser.parse(body)
        if !lrcLines.isEmpty {
            return LyricDocument(source: .betterLyrics, lines: lrcLines, isSynced: true)
        }
        return nil
    }

    private nonisolated static func fetchLrcRed(
        title: String,
        artists: [String],
        durationSec: Int,
        session: ProxiedSession
    ) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrc.red/search.json")
        comps?.queryItems = [URLQueryItem(name: "q", value: "\(title) \(artists.first ?? "")".trimmingCharacters(in: .whitespaces))]
        guard let url = comps?.url,
              let data = await getData(url, session: session),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hits = json["hits"] as? [[String: Any]] else {
            return nil
        }

        guard let hit = bestLrcRedHit(hits, title: title, artists: artists, durationSec: durationSec),
              let rawIsrc = hit["isrc"] as? String else { return nil }
        let safeIsrc = rawIsrc.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard !safeIsrc.isEmpty,
              let ttmlURL = URL(string: "https://lrc.red/s/\(safeIsrc).ttml"),
              let ttml = await getText(ttmlURL, session: session) else {
            return nil
        }
        let lines = TTMLParser.parse(ttml)
        guard !lines.isEmpty else { return nil }
        return LyricDocument(source: .lrcRed, lines: lines, isSynced: true)
    }

    /// Picks the hit for this song, or nil: no lyrics beat another song's lyrics.
    private nonisolated static func bestLrcRedHit(
        _ hits: [[String: Any]],
        title: String,
        artists: [String],
        durationSec: Int
    ) -> [String: Any]? {
        let wantedTitle = matchKey(title)
        let wantedArtists = artists.map(matchKey).filter { !$0.isEmpty }

        func overlaps(_ lhs: String, _ rhs: String) -> Bool {
            !lhs.isEmpty && !rhs.isEmpty && (lhs.contains(rhs) || rhs.contains(lhs))
        }
        func hitTitle(_ hit: [String: Any]) -> String {
            matchKey(hit["title"] as? String ?? hit["name"] as? String ?? "")
        }
        func durationGap(_ hit: [String: Any]) -> Double? {
            let hitDuration = (hit["duration"] as? Double) ?? Double(hit["durationMs"] as? Int ?? 0) / 1000.0
            return durationSec > 0 && hitDuration > 0 ? abs(hitDuration - Double(durationSec)) : nil
        }

        let sameArtist = hits.first { hit in
            let hitArtist = matchKey(hit["artist"] as? String ?? "")
            return overlaps(hitTitle(hit), wantedTitle)
                && (durationGap(hit) ?? 0) <= 4
                && wantedArtists.contains { overlaps(hitArtist, $0) }
        }
        // Artist names can differ by script or spelling, so an exact title and length also count.
        return sameArtist ?? hits.first { hit in
            guard let gap = durationGap(hit) else { return false }
            return !wantedTitle.isEmpty && hitTitle(hit) == wantedTitle && gap <= 2
        }
    }

    /// Case-, accent- and punctuation-insensitive form used to compare names.
    private nonisolated static func matchKey(_ text: String) -> String {
        String(text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber })
    }

    private nonisolated static func fetchSimpMusic(
        trackId: String,
        session: ProxiedSession
    ) async -> LyricDocument? {
        let trimmed = trackId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix(LocalFiles.idPrefix),
              !trimmed.hasPrefix("subsonic:"),
              let base = URL(string: "https://api-lyrics.simpmusic.org/v1/") else {
            return nil
        }
        let url = base.appendingPathComponent(trimmed)
        guard let data = await getData(url, session: session),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["data"] as? [[String: Any]],
              let first = items.first else {
            return nil
        }
        if let synced = first["syncedLyrics"] as? String {
            let lines = LRCParser.parse(synced)
            if !lines.isEmpty {
                return LyricDocument(source: .simpMusic, lines: lines, isSynced: true)
            }
        }
        if let plain = first["plainLyrics"] as? String {
            let lines = LRCParser.parsePlain(plain)
            if !lines.isEmpty {
                return LyricDocument(source: .simpMusic, lines: lines, isSynced: false)
            }
        }
        return nil
    }

    private nonisolated static func fetchLRCLib(
        title: String,
        artist: String,
        durationSec: Int,
        album: String?,
        session: ProxiedSession
    ) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if durationSec > 0 { items.append(URLQueryItem(name: "duration", value: "\(durationSec)")) }
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        comps?.queryItems = items

        if let url = comps?.url,
           let data = await getData(url, session: session),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let doc = parseLRCLibItem(json) {
            return doc
        }

        guard !Task.isCancelled else { return nil }
        return await fetchLRCLibSearch(title: title, artist: artist, durationSec: durationSec, session: session)
    }

    private nonisolated static func fetchLRCLibSearch(
        title: String,
        artist: String,
        durationSec: Int,
        session: ProxiedSession
    ) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrclib.net/api/search")
        var items = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        comps?.queryItems = items

        guard let url = comps?.url,
              let data = await getData(url, session: session),
              let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return nil
        }

        guard let best = bestLRCLibSearchHit(results, title: title, artist: artist, durationSec: durationSec) else {
            return nil
        }
        return parseLRCLibItem(best)
    }

    private struct LRCLibHitScore: Comparable {
        let titleMismatch: Int
        let unsyncedPenalty: Int
        let largeGapPenalty: Int
        let durationGap: Double

        static func < (lhs: LRCLibHitScore, rhs: LRCLibHitScore) -> Bool {
            if lhs.titleMismatch != rhs.titleMismatch { return lhs.titleMismatch < rhs.titleMismatch }
            if lhs.unsyncedPenalty != rhs.unsyncedPenalty { return lhs.unsyncedPenalty < rhs.unsyncedPenalty }
            if lhs.largeGapPenalty != rhs.largeGapPenalty { return lhs.largeGapPenalty < rhs.largeGapPenalty }
            return lhs.durationGap < rhs.durationGap
        }
    }

    private nonisolated static func bestLRCLibSearchHit(
        _ hits: [[String: Any]],
        title: String,
        artist: String,
        durationSec: Int
    ) -> [String: Any]? {
        let wantedTitle = matchKey(title)
        let wantedArtist = matchKey(artist)
        guard !wantedTitle.isEmpty else { return nil }

        func overlaps(_ lhs: String, _ rhs: String) -> Bool {
            !lhs.isEmpty && !rhs.isEmpty && (lhs.contains(rhs) || rhs.contains(lhs))
        }

        struct MatchScore: Comparable {
            let titleMismatch: Int
            let unsyncedPenalty: Int
            let durationFarPenalty: Int
            let durationGap: Double

            static func < (lhs: MatchScore, rhs: MatchScore) -> Bool {
                if lhs.titleMismatch != rhs.titleMismatch { return lhs.titleMismatch < rhs.titleMismatch }
                if lhs.unsyncedPenalty != rhs.unsyncedPenalty { return lhs.unsyncedPenalty < rhs.unsyncedPenalty }
                if lhs.durationFarPenalty != rhs.durationFarPenalty { return lhs.durationFarPenalty < rhs.durationFarPenalty }
                return lhs.durationGap < rhs.durationGap
            }
        }

        var bestHit: [String: Any]?
        var bestScore: MatchScore?

        for hit in hits {
            if (hit["instrumental"] as? Bool) == true { continue }
            let hasSynced = (hit["syncedLyrics"] as? String).map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
            let hasPlain = (hit["plainLyrics"] as? String).map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
            guard hasSynced || hasPlain else { continue }

            let hitTitle = matchKey(hit["trackName"] as? String ?? hit["name"] as? String ?? "")
            let hitArtist = matchKey(hit["artistName"] as? String ?? "")
            guard overlaps(hitTitle, wantedTitle) else { continue }
            if !wantedArtist.isEmpty && !hitArtist.isEmpty && !overlaps(hitArtist, wantedArtist) {
                continue
            }

            let hitDuration = (hit["duration"] as? Double) ?? Double(hit["duration"] as? Int ?? 0)
            let gap: Double
            if durationSec > 0 && hitDuration > 0 {
                gap = abs(hitDuration - Double(durationSec))
                if gap > 15 { continue }
            } else {
                gap = durationSec > 0 ? 10 : 0
            }

            let score = MatchScore(
                titleMismatch: hitTitle == wantedTitle ? 0 : 1,
                unsyncedPenalty: hasSynced ? 0 : 1,
                durationFarPenalty: gap <= 4 ? 0 : 1,
                durationGap: gap
            )
            if let current = bestScore {
                if score < current {
                    bestScore = score
                    bestHit = hit
                }
            } else {
                bestScore = score
                bestHit = hit
            }
        }
        return bestHit
    }

    private nonisolated static func parseLRCLibItem(_ json: [String: Any]) -> LyricDocument? {
        if let synced = json["syncedLyrics"] as? String {
            let lines = LRCParser.parse(synced)
            if !lines.isEmpty {
                return LyricDocument(source: .lrclib, lines: lines, isSynced: true)
            }
        }
        if let plain = json["plainLyrics"] as? String {
            let lines = LRCParser.parsePlain(plain)
            if !lines.isEmpty {
                return LyricDocument(source: .lrclib, lines: lines, isSynced: false)
            }
        }
        return nil
    }

    private nonisolated static let maxResponseBytes = 2 * 1024 * 1024

    private nonisolated static func getData(_ url: URL, session: ProxiedSession) async -> Data? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("KresMusic/1.3 (macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              data.count <= maxResponseBytes else {
            return nil
        }
        return data
    }

    private nonisolated static func getText(_ url: URL, session: ProxiedSession) async -> String? {
        guard let data = await getData(url, session: session) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private nonisolated static func extractTTMLPayload(from body: String) -> String? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<tt") || trimmed.hasPrefix("<?xml") {
            return trimmed
        }
        if let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ttml = json["ttml"] as? String {
            return ttml
        }
        return nil
    }

    private nonisolated static func cleanTitle(_ title: String) -> String {
        var result = title
        for regex in titleCleanupRegexes {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
