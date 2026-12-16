import Foundation

public actor LyricsRepository {
    public static let shared = LyricsRepository()

    private let session: URLSession
    private var cache: [String: LyricDocument] = [:]

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchLyrics(for track: Track) async -> LyricDocument? {
        if let cached = cache[track.id] {
            return cached
        }
        let title = Self.cleanTitle(track.title)
        let artist = track.artists.first?.name ?? track.artistDisplay
        let durationSec = Int((track.durationSeconds ?? 0).rounded())
        let album = track.album?.name

        // 1. BetterLyrics (Apple Music word-synced TTML)
        if let doc = await fetchBetterLyrics(title: title, artist: artist, durationSec: durationSec, album: album) {
            cache[track.id] = doc
            return doc
        }

        // 2. lrc.red (Apple Music TTML by search/ISRC)
        if let doc = await fetchLrcRed(title: title, artist: artist, durationSec: durationSec) {
            cache[track.id] = doc
            return doc
        }

        // 3. LRCLIB (Synced LRC / Plain fallback)
        if let doc = await fetchLRCLib(title: title, artist: artist, durationSec: durationSec, album: album) {
            cache[track.id] = doc
            return doc
        }

        // 4. YouTube Music native lyrics fallback
        if let (_, browseId) = try? await InnerTubeClient.shared.nextQueue(videoId: track.id),
           let browseId,
           let plain = try? await InnerTubeClient.shared.fetchYouTubeLyrics(browseId: browseId) {
            let lines = LRCParser.parsePlain(plain)
            if !lines.isEmpty {
                let doc = LyricDocument(source: .youtubeMusic, lines: lines, isSynced: false)
                cache[track.id] = doc
                return doc
            }
        }

        return nil
    }

    // MARK: - Providers

    private func fetchBetterLyrics(title: String, artist: String, durationSec: Int, album: String?) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lyrics-api.boidu.dev/getLyrics")
        var items = [
            URLQueryItem(name: "s", value: title),
            URLQueryItem(name: "a", value: artist)
        ]
        if durationSec > 0 { items.append(URLQueryItem(name: "d", value: "\(durationSec)")) }
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "al", value: album)) }
        comps?.queryItems = items

        guard let url = comps?.url, let body = await getText(url) else { return nil }
        if let ttml = Self.extractTTMLPayload(from: body) {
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

    private func fetchLrcRed(title: String, artist: String, durationSec: Int) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrc.red/search.json")
        comps?.queryItems = [URLQueryItem(name: "q", value: "\(title) \(artist)".trimmingCharacters(in: .whitespaces))]
        guard let url = comps?.url,
              let body = await getText(url),
              let data = body.data(using: .utf8),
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

        guard let isrc = bestHit?["isrc"] as? String,
              !isrc.isEmpty,
              let ttmlURL = URL(string: "https://lrc.red/s/\(isrc.uppercased()).ttml"),
              let ttml = await getText(ttmlURL) else {
            return nil
        }
        let lines = TTMLParser.parse(ttml)
        guard !lines.isEmpty else { return nil }
        return LyricDocument(source: .lrcRed, lines: lines, isSynced: true)
    }

    private func fetchLRCLib(title: String, artist: String, durationSec: Int, album: String?) async -> LyricDocument? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist)
        ]
        if durationSec > 0 { items.append(URLQueryItem(name: "duration", value: "\(durationSec)")) }
        if let album, !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        comps?.queryItems = items

        if let url = comps?.url,
           let body = await getText(url),
           let data = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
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
        }
        return nil
    }

    private func getText(_ url: URL) async -> String? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Rush/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private static func extractTTMLPayload(from body: String) -> String? {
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

    private static func cleanTitle(_ title: String) -> String {
        let patterns = [
            #"\s*\(Official[^)]*\)"#,
            #"\s*\[Official[^\]]*\]"#,
            #"\s*\(Lyrics?\)"#,
            #"\s*\(Audio\)"#
        ]
        var result = title
        for p in patterns {
            result = result.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
