import CryptoKit
import Foundation

public enum PendingScrobbleDestination: String, Codable, Sendable, Equatable {
    case lastFm
    case listenBrainz
}

public struct PendingScrobble: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let destination: PendingScrobbleDestination
    public let artist: String
    public let track: String
    public let album: String?
    public let durationSeconds: TimeInterval?
    public let timestamp: Int
    public let createdAt: Date
    public var attemptCount: Int
    public var nextAttemptAt: Date

    public init(
        id: UUID = UUID(),
        destination: PendingScrobbleDestination,
        artist: String,
        track: String,
        album: String?,
        durationSeconds: TimeInterval?,
        timestamp: Int,
        createdAt: Date,
        attemptCount: Int = 1,
        nextAttemptAt: Date
    ) {
        self.id = id
        self.destination = destination
        self.artist = artist
        self.track = track
        self.album = album
        self.durationSeconds = durationSeconds
        self.timestamp = timestamp
        self.createdAt = createdAt
        self.attemptCount = attemptCount
        self.nextAttemptAt = nextAttemptAt
    }
}

public actor ScrobbleService {
    public static let shared = ScrobbleService()

    public static let maxQueueSize = 200
    public static let maxRetryAttempts = 10
    public static let maxQueueAgeSeconds: TimeInterval = 14 * 24 * 3600

    private static let lastFmEndpoint = URL(string: "https://ws.audioscrobbler.com/2.0/")!
    private static let listenBrainzEndpoint = URL(string: "https://api.listenbrainz.org/1/submit-listens")!
    private static let requestTimeoutSeconds: TimeInterval = 10

    private enum DeliveryResult {
        case success
        case transientFailure
        case permanentFailure
    }

    private let session: ProxiedSession
    private let queueFileURL: URL
    private let nowProvider: @Sendable () -> Date
    private let queueEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let queueDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private var trackedTrackId: String?
    private var startedAtUnix: Int = 0
    private var accumulatedPlaySeconds: TimeInterval = 0
    private var lastUpdateDate: Date?
    private var nowPlayingSent = false
    private var scrobbledCurrentTrack = false

    private var queueLoaded = false
    private var pendingQueue: [PendingScrobble] = []
    private var isFlushing = false

    public init(
        session: URLSession? = nil,
        queueFileURL: URL? = nil,
        now: (@Sendable () -> Date)? = nil
    ) {
        self.session = session.map(ProxiedSession.init(fixed:)) ?? .shared
        self.queueFileURL = queueFileURL ?? AppFolder.url.appendingPathComponent("pending-scrobbles.json")
        self.nowProvider = now ?? { Date() }
    }

    // MARK: - Threshold & Backoff Calculation

    // Last.fm's rule: longer than 30 seconds, and heard for half of it or for 4 minutes.

    public static func scrobbleThresholdSeconds(forDuration duration: TimeInterval) -> TimeInterval? {
        guard duration >= 30.0 else { return nil }
        return min(duration / 2.0, 240.0)
    }

    public static func retryDelay(forAttempt attempt: Int) -> TimeInterval {
        let exponent = max(0, min(attempt - 1, 10))
        return min(21_600, 30.0 * pow(2.0, Double(exponent)))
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

        let now = nowProvider()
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

        let hasListenBrainz = listenBrainzEnabled && !listenBrainzToken.isEmpty
        let hasLastFm = lastFmEnabled && !lastFmApiKey.isEmpty && !lastFmApiSecret.isEmpty && !lastFmSessionKey.isEmpty
        var shouldFlushListenBrainz = false
        var shouldFlushLastFm = false

        if isPlaying && !nowPlayingSent {
            nowPlayingSent = true
            startedAtUnix = Int(now.timeIntervalSince1970)
            if hasListenBrainz {
                let result = await submitListenBrainz(
                    artist: track.artists.first?.name ?? track.artistDisplay,
                    title: track.title,
                    album: track.album?.name,
                    type: "playing_now",
                    listenedAt: nil,
                    duration: duration,
                    token: listenBrainzToken
                )
                if result == .success { shouldFlushListenBrainz = true }
            }
            if hasLastFm {
                let result = await updateLastFmNowPlaying(
                    track: track,
                    duration: duration,
                    apiKey: lastFmApiKey,
                    secret: lastFmApiSecret,
                    sessionKey: lastFmSessionKey
                )
                if result == .success { shouldFlushLastFm = true }
            }
        }

        if !scrobbledCurrentTrack,
           let threshold = Self.scrobbleThresholdSeconds(forDuration: duration > 0 ? duration : (track.durationSeconds ?? 0)),
           accumulatedPlaySeconds >= threshold {
            scrobbledCurrentTrack = true
            let artist = track.artists.first?.name ?? track.artistDisplay
            let album = track.album?.name
            let effectiveDuration: TimeInterval? = duration > 0 ? duration : track.durationSeconds

            if hasListenBrainz {
                let result = await submitListenBrainz(
                    artist: artist,
                    title: track.title,
                    album: album,
                    type: "single",
                    listenedAt: startedAtUnix,
                    duration: effectiveDuration ?? 0,
                    token: listenBrainzToken
                )
                switch result {
                case .success:
                    shouldFlushListenBrainz = true
                case .transientFailure:
                    enqueue(
                        destination: .listenBrainz,
                        artist: artist,
                        track: track.title,
                        album: album,
                        durationSeconds: effectiveDuration,
                        timestamp: startedAtUnix
                    )
                case .permanentFailure:
                    break
                }
            }
            if hasLastFm {
                let result = await scrobbleLastFm(
                    artist: artist,
                    title: track.title,
                    album: album,
                    timestamp: startedAtUnix,
                    duration: effectiveDuration ?? 0,
                    apiKey: lastFmApiKey,
                    secret: lastFmApiSecret,
                    sessionKey: lastFmSessionKey
                )
                switch result {
                case .success:
                    shouldFlushLastFm = true
                case .transientFailure:
                    enqueue(
                        destination: .lastFm,
                        artist: artist,
                        track: track.title,
                        album: album,
                        durationSeconds: effectiveDuration,
                        timestamp: startedAtUnix
                    )
                case .permanentFailure:
                    break
                }
            }
        }

        // Flush queued offline scrobbles asynchronously so playback hooks never block.
        if shouldFlushListenBrainz || shouldFlushLastFm {
            let lbToken = shouldFlushListenBrainz ? listenBrainzToken : ""
            let lfKey = shouldFlushLastFm ? lastFmApiKey : ""
            let lfSecret = shouldFlushLastFm ? lastFmApiSecret : ""
            let lfSession = shouldFlushLastFm ? lastFmSessionKey : ""
            Task { [weak self] in
                await self?.flushPendingScrobbles(
                    listenBrainzToken: lbToken,
                    lastFmApiKey: lfKey,
                    lastFmApiSecret: lfSecret,
                    lastFmSessionKey: lfSession
                )
            }
        }
    }

    // MARK: - Offline Retry Queue

    public func pendingScrobbleCount() -> Int {
        ensureQueueLoaded()
        return pendingQueue.count
    }

    public func pendingScrobbles() -> [PendingScrobble] {
        ensureQueueLoaded()
        return pendingQueue
    }

    public func flushPendingScrobbles(
        listenBrainzToken: String = "",
        lastFmApiKey: String = "",
        lastFmApiSecret: String = "",
        lastFmSessionKey: String = ""
    ) async {
        ensureQueueLoaded()
        guard !isFlushing, !pendingQueue.isEmpty else { return }
        isFlushing = true
        defer { isFlushing = false }

        let now = nowProvider()
        let hasListenBrainz = !listenBrainzToken.isEmpty
        let hasLastFm = !lastFmApiKey.isEmpty && !lastFmApiSecret.isEmpty && !lastFmSessionKey.isEmpty
        var blockedDestinations: Set<PendingScrobbleDestination> = []
        var mutated = false
        var remaining: [PendingScrobble] = []

        for var item in pendingQueue {
            if now.timeIntervalSince(item.createdAt) > Self.maxQueueAgeSeconds || item.attemptCount >= Self.maxRetryAttempts {
                mutated = true
                continue
            }

            if blockedDestinations.contains(item.destination) || item.nextAttemptAt > now {
                remaining.append(item)
                continue
            }

            switch item.destination {
            case .listenBrainz:
                guard hasListenBrainz else {
                    remaining.append(item)
                    continue
                }
                let result = await submitListenBrainz(
                    artist: item.artist,
                    title: item.track,
                    album: item.album,
                    type: "single",
                    listenedAt: item.timestamp,
                    duration: item.durationSeconds ?? 0,
                    token: listenBrainzToken
                )
                switch result {
                case .success, .permanentFailure:
                    mutated = true
                case .transientFailure:
                    item.attemptCount += 1
                    mutated = true
                    if item.attemptCount < Self.maxRetryAttempts {
                        item.nextAttemptAt = now.addingTimeInterval(Self.retryDelay(forAttempt: item.attemptCount))
                        remaining.append(item)
                    }
                    blockedDestinations.insert(.listenBrainz)
                }

            case .lastFm:
                guard hasLastFm else {
                    remaining.append(item)
                    continue
                }
                let result = await scrobbleLastFm(
                    artist: item.artist,
                    title: item.track,
                    album: item.album,
                    timestamp: item.timestamp,
                    duration: item.durationSeconds ?? 0,
                    apiKey: lastFmApiKey,
                    secret: lastFmApiSecret,
                    sessionKey: lastFmSessionKey
                )
                switch result {
                case .success, .permanentFailure:
                    mutated = true
                case .transientFailure:
                    item.attemptCount += 1
                    mutated = true
                    if item.attemptCount < Self.maxRetryAttempts {
                        item.nextAttemptAt = now.addingTimeInterval(Self.retryDelay(forAttempt: item.attemptCount))
                        remaining.append(item)
                    }
                    blockedDestinations.insert(.lastFm)
                }
            }
        }

        if mutated {
            pendingQueue = remaining
            saveQueue()
        }
    }

    private func enqueue(
        destination: PendingScrobbleDestination,
        artist: String,
        track: String,
        album: String?,
        durationSeconds: TimeInterval?,
        timestamp: Int
    ) {
        ensureQueueLoaded()
        let now = nowProvider()
        pendingQueue.append(PendingScrobble(
            destination: destination,
            artist: artist,
            track: track,
            album: album,
            durationSeconds: durationSeconds,
            timestamp: timestamp,
            createdAt: now,
            attemptCount: 1,
            nextAttemptAt: now.addingTimeInterval(Self.retryDelay(forAttempt: 1))
        ))
        if pendingQueue.count > Self.maxQueueSize {
            pendingQueue.removeFirst(pendingQueue.count - Self.maxQueueSize)
        }
        saveQueue()
    }

    private static let maxQueueFileBytes = 2 * 1024 * 1024 // 2 MB

    private func ensureQueueLoaded() {
        guard !queueLoaded else { return }
        queueLoaded = true
        if let size = (try? queueFileURL.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
           size > Self.maxQueueFileBytes {
            pendingQueue = []
            return
        }
        guard let data = try? Data(contentsOf: queueFileURL),
              data.count <= Self.maxQueueFileBytes,
              let decoded = try? queueDecoder.decode([PendingScrobble].self, from: data) else {
            pendingQueue = []
            return
        }
        let now = nowProvider()
        pendingQueue = decoded.filter {
            now.timeIntervalSince($0.createdAt) <= Self.maxQueueAgeSeconds && $0.attemptCount < Self.maxRetryAttempts
        }
        if pendingQueue.count > Self.maxQueueSize {
            pendingQueue.removeFirst(pendingQueue.count - Self.maxQueueSize)
        }
    }

    private func saveQueue() {
        let fm = FileManager.default
        if pendingQueue.isEmpty {
            try? fm.removeItem(at: queueFileURL)
            return
        }
        let dir = queueFileURL.deletingLastPathComponent()
        try? fm.createDirectory(
            at: dir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: dir.path)
        guard let data = try? queueEncoder.encode(pendingQueue) else { return }
        let tmp = dir.appendingPathComponent(".\(queueFileURL.lastPathComponent).tmp-\(UUID().uuidString)")
        guard fm.createFile(
            atPath: tmp.path,
            contents: data,
            attributes: [.posixPermissions: NSNumber(value: 0o600)]
        ) else {
            return
        }
        do {
            if fm.fileExists(atPath: queueFileURL.path) {
                _ = try fm.replaceItemAt(queueFileURL, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: queueFileURL)
            }
        } catch {
            try? fm.removeItem(at: tmp)
            return
        }
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: queueFileURL.path)
        var queueURL = queueFileURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? queueURL.setResourceValues(values)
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

        let (data, _) = try await postForm(url: Self.lastFmEndpoint, params: params)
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

    private func updateLastFmNowPlaying(track: Track, duration: TimeInterval, apiKey: String, secret: String, sessionKey: String) async -> DeliveryResult {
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
        return await sendLastFm(params: params)
    }

    private func scrobbleLastFm(
        artist: String,
        title: String,
        album: String?,
        timestamp: Int,
        duration: TimeInterval,
        apiKey: String,
        secret: String,
        sessionKey: String
    ) async -> DeliveryResult {
        var params = [
            "method": "track.scrobble",
            "artist": artist,
            "track": title,
            "timestamp": "\(timestamp)",
            "api_key": apiKey,
            "sk": sessionKey
        ]
        if let album, !album.isEmpty { params["album"] = album }
        if duration > 0 { params["duration"] = "\(Int(duration))" }
        params["api_sig"] = Self.lastFmSignature(params: params, secret: secret)
        params["format"] = "json"
        return await sendLastFm(params: params)
    }

    private func sendLastFm(params: [String: String]) async -> DeliveryResult {
        do {
            let (data, status) = try await postForm(url: Self.lastFmEndpoint, params: params)
            if !(200..<300).contains(status) {
                return Self.isRetryableHTTPStatus(status) ? .transientFailure : .permanentFailure
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let errorCode = json["error"] as? Int {
                return Self.isRetryableLastFmError(errorCode) ? .transientFailure : .permanentFailure
            }
            return .success
        } catch {
            return .transientFailure
        }
    }

    private func submitListenBrainz(
        artist: String,
        title: String,
        album: String?,
        type: String,
        listenedAt: Int?,
        duration: TimeInterval,
        token: String
    ) async -> DeliveryResult {
        var trackMetadata: [String: Any] = [
            "artist_name": artist,
            "track_name": title
        ]
        if let album, !album.isEmpty { trackMetadata["release_name"] = album }
        if duration > 0 {
            trackMetadata["additional_info"] = ["duration_ms": Int(duration * 1000)]
        }

        var item: [String: Any] = ["track_metadata": trackMetadata]
        if let listenedAt { item["listened_at"] = listenedAt }

        let body: [String: Any] = [
            "listen_type": type,
            "payload": [item]
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            return .permanentFailure
        }
        var req = URLRequest(url: Self.listenBrainzEndpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = Self.requestTimeoutSeconds
        req.httpBody = data
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty, !cleanToken.contains("\r"), !cleanToken.contains("\n") else {
            return .permanentFailure
        }
        req.setValue("Token \(cleanToken)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await session.data(for: req)
            if let status = (response as? HTTPURLResponse)?.statusCode {
                if (200..<300).contains(status) { return .success }
                return Self.isRetryableHTTPStatus(status) ? .transientFailure : .permanentFailure
            }
            return .success
        } catch {
            return .transientFailure
        }
    }

    private func postForm(url: URL, params: [String: String]) async throws -> (Data, Int) {
        var comps = URLComponents()
        comps.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves literal '+' unencoded in query items, which form-urlencoded servers decode as spaces.
        let encoded = (comps.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = Self.requestTimeoutSeconds
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(encoded.utf8)
        let (data, response) = try await session.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        return (data, status)
    }

    private static func isRetryableHTTPStatus(_ status: Int) -> Bool {
        status == 408 || status == 429 || (500...599).contains(status)
    }

    private static func isRetryableLastFmError(_ code: Int) -> Bool {
        // 11 = Service Offline, 16 = Temporarily unavailable, 29 = Rate limit exceeded.
        code == 11 || code == 16 || code == 29
    }
}
