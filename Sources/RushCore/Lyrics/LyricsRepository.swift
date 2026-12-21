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
    }

    private let session: ProxiedSession
    private var cache: [String: LyricDocument] = [:]
    private var cacheOrder: [String] = []
    private var inFlight: [String: InFlightEntry] = [:]

    public init(session: URLSession? = nil) {
        self.session = session.map(ProxiedSession.init(fixed:)) ?? .shared
    }

    public func fetchLyrics(for track: Track) async -> LyricDocument? {
        if let cached = cache[track.id] {
            touchCacheKey(track.id)
            return cached
        }
        if let existing = inFlight[track.id], !existing.task.isCancelled {
            return await existing.task.value
        }

        let trackId = track.id
        let title = Self.cleanTitle(track.title)
        let artist = track.artists.first?.name ?? track.artistDisplay
        let durationSec = Int((track.durationSeconds ?? 0).rounded())
        let album = track.album?.name
        let session = self.session

        let task = Task<LyricDocument?, Never> {
            guard !Task.isCancelled else { return nil }

            // Fetch top 3 providers concurrently, returning in strict priority order so
            // structured concurrency cancels remaining lower-priority requests on hit.
            async let betterDoc = Self.fetchBetterLyrics(
                title: title,
                artist: artist,
                durationSec: durationSec,
                album: album,
                session: session
            )
            async let lrcRedDoc = Self.fetchLrcRed(
                title: title,
                artist: artist,
                durationSec: durationSec,
                session: session
            )
            async let lrclibDoc = Self.fetchLRCLib(
                title: title,
                artist: artist,
                durationSec: durationSec,
                album: album,
                session: session
            )

            if let doc = await betterDoc {
                return doc
            }
            guard !Task.isCancelled else { return nil }
            if let doc = await lrcRedDoc {
                return doc
            }
            guard !Task.isCancelled else { return nil }
            if let doc = await lrclibDoc {
                return doc
            }
            guard !Task.isCancelled else { return nil }

            // 4. YouTube Music native lyrics fallback
            if let (_, browseId) = try? await InnerTubeClient.shared.nextQueue(videoId: trackId),
               !Task.isCancelled,
               let browseId,
               let plain = try? await InnerTubeClient.shared.fetchYouTubeLyrics(browseId: browseId) {
                let lines = LRCParser.parsePlain(plain)
                if !lines.isEmpty {
                    return LyricDocument(source: .youtubeMusic, lines: lines, isSynced: false)
                }
            }
            return nil
        }

        let token = UUID()
        inFlight[trackId] = InFlightEntry(token: token, task: task)
        let doc = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if inFlight[trackId]?.token == token {
            inFlight.removeValue(forKey: trackId)
        }
        if let doc {
            storeCache(doc, forKey: trackId)
        }
        return doc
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

    // MARK: - Providers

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
        artist: String,
        durationSec: Int,
        session: ProxiedSession
    ) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrc.red/search.json")
        comps?.queryItems = [URLQueryItem(name: "q", value: "\(title) \(artist)".trimmingCharacters(in: .whitespaces))]
        guard let url = comps?.url,
              let data = await getData(url, session: session),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hits = json["hits"] as? [[String: Any]] else {
            return nil
        }

        let cleanTarget = title.lowercased()
        let bestHit = hits.first { hit in
            let hitTitle = (hit["title"] as? String ?? hit["name"] as? String ?? "").lowercased()
            let hitDur = (hit["duration"] as? Double) ?? Double(hit["durationMs"] as? Int ?? 0) / 1000.0
            let durOk = durationSec <= 0 || hitDur <= 0 || abs(hitDur - Double(durationSec)) <= 4.0
            return durOk && (hitTitle.contains(cleanTarget) || cleanTarget.contains(hitTitle))
        } ?? hits.first

        guard let rawIsrc = bestHit?["isrc"] as? String else { return nil }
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

        guard let url = comps?.url,
              let data = await getData(url, session: session),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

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

    private nonisolated static func getData(_ url: URL, session: ProxiedSession) async -> Data? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Rush/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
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
