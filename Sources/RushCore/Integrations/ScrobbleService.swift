import CryptoKit
import Foundation

public actor ScrobbleService {
    public static let shared = ScrobbleService()

    private static let lastFmEndpoint = URL(string: "https://ws.audioscrobbler.com/2.0/")!
    private static let listenBrainzEndpoint = URL(string: "https://api.listenbrainz.org/1/submit-listens")!

    private let session: ProxiedSession
    private var trackedTrackId: String?
    private var startedAtUnix: Int = 0
    private var accumulatedPlaySeconds: TimeInterval = 0
    private var lastUpdateDate: Date?
    private var nowPlayingSent = false
    private var scrobbledCurrentTrack = false

    public init(session: URLSession? = nil) {
        self.session = session.map(ProxiedSession.init(fixed:)) ?? .shared
    }

    // MARK: - Threshold Calculation

    // Last.fm's rule: longer than 30 seconds, and heard for half of it or for 4 minutes.

    public static func scrobbleThresholdSeconds(forDuration duration: TimeInterval) -> TimeInterval? {
        guard duration >= 30.0 else { return nil }
        return min(duration / 2.0, 240.0)
    }

    public static func lastFmSignature(params: [String: String], secret: String) -> String {
        let sorted = params.keys.sorted()
        var sigBase = ""
        for k in sorted where k != "format" {
            sigBase += k + (params[k] ?? "")
        }
        sigBase += secret
        let digest = Insecure.MD5.hash(data: Data(sigBase.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Playback Hooks

    public func onPlaybackStateChanged(
        track: Track?,
        isPlaying: Bool,
        duration: TimeInterval,
        listenBrainzEnabled: Bool,
        listenBrainzToken: String,
        lastFmEnabled: Bool,
        lastFmApiKey: String,
        lastFmApiSecret: String,
        lastFmSessionKey: String
    ) async {
        guard let track else {
            trackedTrackId = nil
            lastUpdateDate = nil
            nowPlayingSent = false
            return
        }

        let now = Date()
        if trackedTrackId != track.id {
            trackedTrackId = track.id
            startedAtUnix = Int(now.timeIntervalSince1970)
            accumulatedPlaySeconds = 0
            lastUpdateDate = isPlaying ? now : nil
            nowPlayingSent = false
            scrobbledCurrentTrack = false
        } else if isPlaying {
            if let last = lastUpdateDate {
                // Clamp per-tick delta to guard against macOS sleep/wake wall-clock jumps.
                accumulatedPlaySeconds += min(10.0, max(0, now.timeIntervalSince(last)))
            }
            lastUpdateDate = now
        } else {
            if let last = lastUpdateDate {
                accumulatedPlaySeconds += min(10.0, max(0, now.timeIntervalSince(last)))
            }
            lastUpdateDate = nil
        }

        if isPlaying && !nowPlayingSent {
            nowPlayingSent = true
            startedAtUnix = Int(now.timeIntervalSince1970)
            if listenBrainzEnabled, !listenBrainzToken.isEmpty {
                await submitListenBrainz(track: track, type: "playing_now", listenedAt: nil, duration: duration, token: listenBrainzToken)
            }
            if lastFmEnabled, !lastFmApiKey.isEmpty, !lastFmApiSecret.isEmpty, !lastFmSessionKey.isEmpty {
                await updateLastFmNowPlaying(track: track, duration: duration, apiKey: lastFmApiKey, secret: lastFmApiSecret, sessionKey: lastFmSessionKey)
            }
        }

        if !scrobbledCurrentTrack,
           let threshold = Self.scrobbleThresholdSeconds(forDuration: duration > 0 ? duration : (track.durationSeconds ?? 0)),
           accumulatedPlaySeconds >= threshold {
            scrobbledCurrentTrack = true
            if listenBrainzEnabled, !listenBrainzToken.isEmpty {
                await submitListenBrainz(track: track, type: "single", listenedAt: startedAtUnix, duration: duration, token: listenBrainzToken)
            }
            if lastFmEnabled, !lastFmApiKey.isEmpty, !lastFmApiSecret.isEmpty, !lastFmSessionKey.isEmpty {
                await scrobbleLastFm(track: track, timestamp: startedAtUnix, duration: duration, apiKey: lastFmApiKey, secret: lastFmApiSecret, sessionKey: lastFmSessionKey)
            }
        }
    }

    // MARK: - Last.fm Auth & API

    public func signInLastFm(username: String, password: String, apiKey: String, secret: String) async throws -> (name: String, sessionKey: String) {
        var params = [
            "api_key": apiKey,
            "method": "auth.getMobileSession",
            "password": password,
            "username": username
        ]
        params["api_sig"] = Self.lastFmSignature(params: params, secret: secret)
        params["format"] = "json"

        let data = try await postForm(url: Self.lastFmEndpoint, params: params)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InnerTubeError.decodingError("Last.fm returned an invalid response")
        }
        if let message = json["message"] as? String, !message.isEmpty, json["session"] == nil {
            throw InnerTubeError.decodingError("Last.fm: \(message)")
        }
        guard let session = json["session"] as? [String: Any],
              let key = session["key"] as? String else {
            throw InnerTubeError.decodingError("Last.fm did not return a session key")
        }
        let name = (session["name"] as? String) ?? username
        return (name, key)
    }

    private func updateLastFmNowPlaying(track: Track, duration: TimeInterval, apiKey: String, secret: String, sessionKey: String) async {
        var params = [
            "method": "track.updateNowPlaying",
            "artist": track.artists.first?.name ?? track.artistDisplay,
            "track": track.title,
            "api_key": apiKey,
            "sk": sessionKey
        ]
        if let album = track.album?.name { params["album"] = album }
        if duration > 0 { params["duration"] = "\(Int(duration))" }
        params["api_sig"] = Self.lastFmSignature(params: params, secret: secret)
        params["format"] = "json"
        _ = try? await postForm(url: Self.lastFmEndpoint, params: params)
    }

    private func scrobbleLastFm(track: Track, timestamp: Int, duration: TimeInterval, apiKey: String, secret: String, sessionKey: String) async {
        var params = [
            "method": "track.scrobble",
            "artist": track.artists.first?.name ?? track.artistDisplay,
            "track": track.title,
            "timestamp": "\(timestamp)",
            "api_key": apiKey,
            "sk": sessionKey
        ]
        if let album = track.album?.name { params["album"] = album }
        if duration > 0 { params["duration"] = "\(Int(duration))" }
        params["api_sig"] = Self.lastFmSignature(params: params, secret: secret)
        params["format"] = "json"
        _ = try? await postForm(url: Self.lastFmEndpoint, params: params)
    }

    private func submitListenBrainz(track: Track, type: String, listenedAt: Int?, duration: TimeInterval, token: String) async {
        var trackMetadata: [String: Any] = [
            "artist_name": track.artists.first?.name ?? track.artistDisplay,
            "track_name": track.title
        ]
        if let album = track.album?.name { trackMetadata["release_name"] = album }
        if duration > 0 {
            trackMetadata["additional_info"] = ["duration_ms": Int(duration * 1000)]
        }

        var item: [String: Any] = ["track_metadata": trackMetadata]
        if let listenedAt { item["listened_at"] = listenedAt }

        let body: [String: Any] = [
            "listen_type": type,
            "payload": [item]
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: Self.listenBrainzEndpoint)
        req.httpMethod = "POST"
        req.httpBody = data
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        _ = try? await session.data(for: req)
    }

    private func postForm(url: URL, params: [String: String]) async throws -> Data {
        var comps = URLComponents()
        comps.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves literal '+' unencoded in query items, which form-urlencoded servers decode as spaces.
        let encoded = (comps.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(encoded.utf8)
        let (data, _) = try await session.data(for: req)
        return data
    }
}
