import Foundation

/// What the playback engine needs from stream resolution.
protocol StreamResolving: Sendable {
    func resolve(videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) async throws -> StreamAsset
    func prefetch(videoIds: [String], quality: AudioQuality, preferProgressiveMP4: Bool) async
    func invalidate(videoId: String) async
    func clearCache() async
}

public actor StreamResolver: StreamResolving {
    public static let shared = StreamResolver()

    private static let allClients: [PlayerClient] = [.ios, .visionOS, .tvHtml5]
    private static let maxCacheEntries = 64
    private static let cpnChars: [Character] = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")

    private let session: ProxiedSession
    private var cache: [String: StreamAsset] = [:]
    private var inFlight: [String: Task<(clientName: String, asset: StreamAsset), Error>] = [:]
    private var preferredClientName: String?
    private var cacheEpoch: UInt64 = 0

    /// Gives the visitor token to ask with. Passing the token YouTube just refused gets a new one.
    typealias VisitorData = @Sendable (_ refused: String?) async -> String?
    private let visitorData: VisitorData

    public init() {
        self.init(session: ProxiedSession(configuration: { Self.makeDefaultConfiguration() }))
    }

    public init(session: URLSession) {
        self.init(session: ProxiedSession(fixed: session))
    }

    init(session: ProxiedSession, visitorData: VisitorData? = nil) {
        self.session = session
        self.visitorData = visitorData ?? { await InnerTubeClient.shared.anonymousVisitorData(replacing: $0) }
    }

    private static func makeDefaultConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 8
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 20
        config.waitsForConnectivity = false
        return config
    }

    public func clearCache() {
        cacheEpoch &+= 1
        cache.removeAll()
        preferredClientName = nil
        for (_, task) in inFlight {
            task.cancel()
        }
        inFlight.removeAll()
    }

    /// Forgets one song's streams so the next attempt asks YouTube for a fresh URL.
    public func invalidate(videoId: String) {
        cache = cache.filter { $0.value.videoId != videoId }
    }

    private static func cacheKey(_ videoId: String, _ quality: AudioQuality, _ preferProgressiveMP4: Bool) -> String {
        "\(videoId)-\(quality.rawValue)-\(preferProgressiveMP4 ? "mp4" : "auto")"
    }

    func cachedAsset(videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) -> StreamAsset? {
        let cached = cache[Self.cacheKey(videoId, quality, preferProgressiveMP4)]
        return cached.flatMap { $0.expiresAt > Date().addingTimeInterval(60) ? $0 : nil }
    }

    public func resolve(videoId: String, quality: AudioQuality = .high, preferProgressiveMP4: Bool = false) async throws -> StreamAsset {
        if videoId.hasPrefix(LocalFiles.idPrefix) {
            guard let file = LocalFiles.url(for: videoId) else {
                throw InnerTubeError.unplayable(String(localized: "Couldn't play this song"))
            }
            return StreamAsset(
                videoId: videoId, url: file, mimeType: "", bitrateKbps: 0, loudnessDb: nil,
                clientName: "local", mediaHeaders: [:], expiresAt: .distantFuture, isHLS: false
            )
        }
        if videoId.hasPrefix(SubsonicFiles.idPrefix) {
            if let offlineURL = await SubsonicOfflineCache.shared.cachedFileURL(for: videoId) {
                return StreamAsset(
                    videoId: videoId, url: offlineURL, mimeType: "", bitrateKbps: 0, loudnessDb: nil,
                    clientName: "subsonic-offline", mediaHeaders: [:], expiresAt: .distantFuture, isHLS: false
                )
            }
            guard let streamURL = SubsonicFiles.url(for: videoId) else {
                throw InnerTubeError.unplayable(String(localized: "Couldn't reach this server track"))
            }
            return StreamAsset(
                videoId: videoId, url: streamURL, mimeType: "", bitrateKbps: 0, loudnessDb: nil,
                clientName: "subsonic", mediaHeaders: [:], expiresAt: .distantFuture, isHLS: false
            )
        }
        if let cached = cachedAsset(videoId: videoId, quality: quality, preferProgressiveMP4: preferProgressiveMP4) {
            return cached
        }
        let cacheKey = Self.cacheKey(videoId, quality, preferProgressiveMP4)
        if let existingTask = inFlight[cacheKey] {
            return try await existingTask.value.asset
        }

        let epoch = cacheEpoch
        let clients = prioritizedClients()
        let session = self.session
        let getVisitorData = self.visitorData
        let task = Task<(clientName: String, asset: StreamAsset), Error> {
            let token = await getVisitorData(nil)
            try Task.checkCancellation()
            do {
                return try await Self.raceClients(
                    clients, videoId: videoId, visitorData: token,
                    quality: quality, preferProgressiveMP4: preferProgressiveMP4, session: session
                )
            } catch InnerTubeError.unplayable(let reason) where Self.isAboutToken(reason) {
                // A refused token would fail every song until the app is restarted.
                let newToken = await getVisitorData(token)
                try Task.checkCancellation()
                return try await Self.raceClients(
                    clients, videoId: videoId, visitorData: newToken,
                    quality: quality, preferProgressiveMP4: preferProgressiveMP4, session: session
                )
            }
        }

        inFlight[cacheKey] = task
        do {
            let (winningClientName, asset) = try await task.value
            if cacheEpoch == epoch {
                inFlight.removeValue(forKey: cacheKey)
                storeCachedAsset(asset, videoId: videoId, quality: quality, preferProgressiveMP4: preferProgressiveMP4)
                preferredClientName = winningClientName
            }
            return asset
        } catch {
            if cacheEpoch == epoch {
                inFlight.removeValue(forKey: cacheKey)
            }
            throw error
        }
    }

    /// The app always asks in English, so the answer's wording can be recognised.
    private static func isAboutToken(_ reason: String) -> Bool {
        reason.localizedCaseInsensitiveContains("reload") || reason.localizedCaseInsensitiveContains("not a bot")
    }

    public func prefetch(videoIds: [String], quality: AudioQuality = .high, preferProgressiveMP4: Bool = false) {
        for id in videoIds.prefix(2) {
            if cachedAsset(videoId: id, quality: quality, preferProgressiveMP4: preferProgressiveMP4) != nil {
                continue
            }
            if inFlight[Self.cacheKey(id, quality, preferProgressiveMP4)] != nil {
                continue
            }
            Task(priority: .utility) {
                _ = try? await self.resolve(videoId: id, quality: quality, preferProgressiveMP4: preferProgressiveMP4)
            }
        }
    }

    private func prioritizedClients() -> [PlayerClient] {
        guard let preferredClientName,
              let idx = Self.allClients.firstIndex(where: { $0.clientName == preferredClientName }),
              idx > 0 else {
            return Self.allClients
        }
        var ordered = Self.allClients
        let preferred = ordered.remove(at: idx)
        ordered.insert(preferred, at: 0)
        return ordered
    }

    func storeCachedAsset(_ asset: StreamAsset, videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) {
        cache[Self.cacheKey(videoId, quality, preferProgressiveMP4)] = asset
        guard cache.count > Self.maxCacheEntries else { return }
        let now = Date()
        for (k, v) in cache where v.expiresAt <= now {
            cache.removeValue(forKey: k)
        }
        while cache.count > Self.maxCacheEntries {
            if let oldestKey = cache.min(by: { $0.value.expiresAt < $1.value.expiresAt })?.key {
                cache.removeValue(forKey: oldestKey)
            } else {
                break
            }
        }
    }

    private enum RaceEvent: Sendable {
        case clientFinished(clientName: String, Result<StreamAsset?, Error>)
        case hedgeTimeout
    }

    nonisolated static func raceClients(
        _ clients: [PlayerClient],
        videoId: String,
        visitorData: String?,
        quality: AudioQuality,
        preferProgressiveMP4: Bool,
        session: ProxiedSession
    ) async throws -> (String, StreamAsset) {
        guard let firstClient = clients.first else {
            throw InnerTubeError.unplayable("No playable audio stream found for \(videoId)")
        }

        let result = await withTaskGroup(of: RaceEvent.self, returning: Result<(String, StreamAsset), Error>.self) { group in
            group.addTask {
                await Self.attemptClient(
                    firstClient,
                    videoId: videoId,
                    visitorData: visitorData,
                    quality: quality,
                    preferProgressiveMP4: preferProgressiveMP4,
                    session: session
                )
            }

            let remaining = Array(clients.dropFirst())
            var launchedRemaining = remaining.isEmpty
            if !launchedRemaining {
                group.addTask {
                    try? await Task.sleep(for: .milliseconds(220))
                    return .hedgeTimeout
                }
            }

            var lastError: Error = InnerTubeError.unplayable("No playable audio stream found for \(videoId)")
            // HLS can't go through the sound tools, so it waits for the other clients to answer.
            var hlsFallback: (String, StreamAsset)?

            while let event = await group.next() {
                switch event {
                case .clientFinished(let clientName, .success(let asset?)):
                    guard asset.isHLS && preferProgressiveMP4 else {
                        group.cancelAll()
                        return .success((clientName, asset))
                    }
                    hlsFallback = hlsFallback ?? (clientName, asset)
                case .clientFinished(_, .failure(let error)) where !(error is CancellationError):
                    // One client blaming the token says more than another one's "unplayable".
                    if case .unplayable(let reason) = lastError as? InnerTubeError, isAboutToken(reason) { break }
                    lastError = error
                case .clientFinished, .hedgeTimeout:
                    break
                }

                guard !launchedRemaining else { continue }
                launchedRemaining = true
                for client in remaining {
                    group.addTask {
                        await Self.attemptClient(
                            client,
                            videoId: videoId,
                            visitorData: visitorData,
                            quality: quality,
                            preferProgressiveMP4: preferProgressiveMP4,
                            session: session
                        )
                    }
                }
            }

            return hlsFallback.map { .success($0) } ?? .failure(lastError)
        }
        return try result.get()
    }

    private nonisolated static func attemptClient(
        _ client: PlayerClient,
        videoId: String,
        visitorData: String?,
        quality: AudioQuality,
        preferProgressiveMP4: Bool,
        session: ProxiedSession
    ) async -> RaceEvent {
        do {
            try Task.checkCancellation()
            guard let asset = try await queryPlayer(
                videoId: videoId,
                client: client,
                visitorData: visitorData,
                quality: quality,
                preferProgressiveMP4: preferProgressiveMP4,
                session: session
            ) else {
                return .clientFinished(clientName: client.clientName, .success(nil))
            }
            try Task.checkCancellation()
            let isReachable: Bool
            if asset.isHLS {
                // AVPlayer fetches HLS itself and would bypass the proxy.
                isReachable = !AppNetwork.shared.isProxied
            } else {
                isReachable = await probeStreamURL(asset.url, headers: asset.mediaHeaders, session: session)
            }
            return .clientFinished(clientName: client.clientName, .success(isReachable ? asset : nil))
        } catch {
            return .clientFinished(clientName: client.clientName, .failure(error))
        }
    }

    private nonisolated static func queryPlayer(
        videoId: String,
        client: PlayerClient,
        visitorData: String?,
        quality: AudioQuality,
        preferProgressiveMP4: Bool,
        session: ProxiedSession
    ) async throws -> StreamAsset? {
        let host = client.origin ?? YouTubeAuthManager.youtubeOrigin
        guard let url = URL(string: "\(host)/youtubei/v1/player?prettyPrint=false") else {
            throw InnerTubeError.invalidURL
        }

        let cpn = generateCPN()
        let body: [String: Any] = [
            "context": client.contextDictionary(visitorData: visitorData),
            "videoId": videoId,
            "cpn": cpn,
            "contentCheckOk": true,
            "racyCheckOk": true
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(client.clientId, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let origin = client.origin {
            request.setValue(origin, forHTTPHeaderField: "Origin")
            request.setValue("\(origin)/", forHTTPHeaderField: "Referer")
            let authHeaders = await YouTubeAuthManager.shared.authHeaders(origin: host)
            for (k, v) in authHeaders {
                request.setValue(v, forHTTPHeaderField: k)
            }
        }
        if let visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let playability = json["playabilityStatus"] as? [String: Any]
        let status = playability?["status"] as? String ?? ""
        if status != "OK" {
            let reason = playability?["reason"] as? String ?? "Unplayable (\(status))"
            throw InnerTubeError.unplayable(reason)
        }

        let streamingData = json["streamingData"] as? [String: Any]
        let expiresInSec: TimeInterval = {
            if let str = streamingData?["expiresInSeconds"] as? String, let val = TimeInterval(str), val > 180 {
                return min(val - 120, 5 * 3600)
            }
            if let num = streamingData?["expiresInSeconds"] as? Double, num > 180 {
                return min(num - 120, 5 * 3600)
            }
            return 5 * 3600
        }()
        let expiresAt = Date().addingTimeInterval(expiresInSec)
        let loudnessDb = ((json["playerConfig"] as? [String: Any])?["audioConfig"] as? [String: Any])?["loudnessDb"] as? Double
        let adaptive = streamingData?["adaptiveFormats"] as? [[String: Any]] ?? []
        let formats = streamingData?["formats"] as? [[String: Any]] ?? []

        // Prefer native HLS for Apple clients on live streams (progressive live URLs hang on byte-range
        // probes) and whenever progressive audio/mp4 is not needed for real-time DSP tap.
        let isLive = (json["videoDetails"] as? [String: Any])?["isLive"] as? Bool == true
        if (isLive || !preferProgressiveMP4),
           client.clientName == "IOS" || client.clientName == "VISIONOS",
           let hls = streamingData?["hlsManifestUrl"] as? String,
           let hlsURL = URL(string: hls) {
            let audioBitrates = adaptive
                .filter { ($0["mimeType"] as? String ?? "").lowercased().contains("audio/mp4") }
                .compactMap { $0["bitrate"] as? Int }
            let bestAudioBitrate = quality == .low ? audioBitrates.min() : audioBitrates.max()
            return StreamAsset(
                videoId: videoId,
                url: hlsURL,
                mimeType: "application/x-mpegURL",
                bitrateKbps: (bestAudioBitrate ?? 128_000) / 1000,
                loudnessDb: loudnessDb,
                clientName: client.clientName,
                mediaHeaders: client.mediaHeaders(),
                expiresAt: expiresAt,
                isHLS: true,
                isLive: isLive
            )
        }

        // Prefer AVFoundation-native audio/mp4 (AAC) streams sorted by bitrate under quality ceiling
        var candidates: [[String: Any]] = []
        candidates.reserveCapacity(adaptive.count + formats.count)
        for fmt in adaptive {
            let mime = (fmt["mimeType"] as? String ?? "").lowercased()
            if mime.contains("audio/mp4") || mime.contains("audio/m4a") {
                candidates.append(fmt)
            }
        }
        for fmt in formats {
            let mime = (fmt["mimeType"] as? String ?? "").lowercased()
            if mime.contains("audio/mp4") || mime.contains("audio/m4a") {
                candidates.append(fmt)
            }
        }

        let maxBps = quality.maxBitrateKbps == Int.max ? Int.max : quality.maxBitrateKbps * 1000
        let preferAtmos = UserDefaults.standard.string(forKey: "rush.dolbyAtmosMode") != DolbyAtmosMode.off.rawValue
        let sorted = candidates.sorted { lhs, rhs in
            let lb = lhs["bitrate"] as? Int ?? 0
            let rb = rhs["bitrate"] as? Int ?? 0
            let lValid = lb <= maxBps
            let rValid = rb <= maxBps
            if lValid != rValid { return lValid }
            if preferAtmos {
                let lMulti = LiveAudioFormat.isMultichannelMime(lhs["mimeType"] as? String ?? "")
                let rMulti = LiveAudioFormat.isMultichannelMime(rhs["mimeType"] as? String ?? "")
                if lMulti != rMulti { return lMulti }
            }
            return lb > rb
        }

        for fmt in sorted {
            try Task.checkCancellation()
            let bitrate = (fmt["bitrate"] as? Int ?? 128_000) / 1000
            let mime = fmt["mimeType"] as? String ?? "audio/mp4"
            if let urlStr = fmt["url"] as? String, let streamURL = URL(string: urlStr) {
                let matchedClient = PlayerClient.forStreamURL(streamURL)
                return StreamAsset(
                    videoId: videoId,
                    url: streamURL,
                    mimeType: mime,
                    bitrateKbps: bitrate,
                    loudnessDb: loudnessDb,
                    clientName: matchedClient.clientName,
                    mediaHeaders: matchedClient.mediaHeaders(),
                    expiresAt: expiresAt
                )
            }
            if let cipher = fmt["signatureCipher"] as? String ?? fmt["cipher"] as? String,
               let streamURL = Self.unsignedStreamURL(fromCipher: cipher) {
                let matchedClient = PlayerClient.forStreamURL(streamURL)
                return StreamAsset(
                    videoId: videoId,
                    url: streamURL,
                    mimeType: mime,
                    bitrateKbps: bitrate,
                    loudnessDb: loudnessDb,
                    clientName: matchedClient.clientName,
                    mediaHeaders: matchedClient.mediaHeaders(),
                    expiresAt: expiresAt
                )
            }
        }

        if let hls = streamingData?["hlsManifestUrl"] as? String, let hlsURL = URL(string: hls) {
            return StreamAsset(
                videoId: videoId,
                url: hlsURL,
                mimeType: "application/x-mpegURL",
                bitrateKbps: 128,
                loudnessDb: loudnessDb,
                clientName: client.clientName,
                mediaHeaders: client.mediaHeaders(),
                expiresAt: expiresAt,
                isHLS: true,
                isLive: isLive
            )
        }

        return nil
    }

    /// The last bytes of a stream. A blocked one plays for a megabyte or two and is refused after that.
    static func farProbeRange(for url: URL) -> String {
        let length = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "clen" }?.value.flatMap(Int64.init)
        guard let length, length > 0 else { return "bytes=1048576-1048831" }
        return "bytes=\(max(0, length - 256))-\(length - 1)"
    }

    private nonisolated static func probeStreamURL(
        _ url: URL,
        headers: [String: String],
        session: ProxiedSession
    ) async -> Bool {
        async let startOk = probeSingleRange(url, range: "bytes=0-255", allow416: false, headers: headers, session: session)
        async let farOk = probeSingleRange(url, range: farProbeRange(for: url), allow416: true, headers: headers, session: session)
        let (start, far) = await (startOk, farOk)
        return start && far
    }

    private nonisolated static func probeSingleRange(
        _ url: URL,
        range: String,
        allow416: Bool,
        headers: [String: String],
        session: ProxiedSession
    ) async -> Bool {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 5
        req.setValue(range, forHTTPHeaderField: "Range")
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        guard let (_, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse else {
            return false
        }
        if allow416 && http.statusCode == 416 {
            return true
        }
        return http.statusCode == 200 || http.statusCode == 206
    }

    /// Returns the URL inside a `signatureCipher` only when it needs no signature; signed
    /// entries would answer HTTP 403, so they are skipped.
    private nonisolated static func unsignedStreamURL(fromCipher cipher: String) -> URL? {
        var params: [String: String] = [:]
        for pair in cipher.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            guard kv.count == 2 else { continue }
            params[String(kv[0])] = String(kv[1]).removingPercentEncoding ?? String(kv[1])
        }
        guard params["s"] == nil, let url = params["url"] else { return nil }
        return URL(string: url)
    }

    private nonisolated static func generateCPN() -> String {
        var out = String()
        out.reserveCapacity(16)
        let count = cpnChars.count
        for _ in 0..<16 {
            out.append(cpnChars[Int.random(in: 0..<count)])
        }
        return out
    }
}
