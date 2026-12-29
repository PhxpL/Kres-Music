import CryptoKit
import Foundation
import Network

public struct RemoteControlConfig: Sendable, Equatable {
    public var isEnabled: Bool
    public var allowLAN: Bool
    public var port: UInt16
    /// A party opens the server to Wi-Fi for guests, whatever the two switches say.
    public var isParty: Bool

    public init(isEnabled: Bool, allowLAN: Bool, port: UInt16 = 26369, isParty: Bool = false) {
        self.isEnabled = isEnabled
        self.allowLAN = allowLAN
        self.port = port
        self.isParty = isParty
    }

    var listens: Bool { isEnabled || isParty }
    var opensLAN: Bool { acceptsPhones || isParty }
    /// Paired phones and the PIN.
    var acceptsPhones: Bool { isEnabled && allowLAN }
    var acceptsThisMac: Bool { isEnabled }
}

public struct RemotePlaybackSnapshot: Codable, Sendable {
    public var trackId: String?
    public var title: String
    public var artist: String
    public var album: String?
    public var artworkURL: String?
    public var isPlaying: Bool
    public var position: Double
    public var duration: Double
    public var volume: Double
    public var playbackRate: Double
    public var isShuffle: Bool
    public var repeatMode: String
    public var isPrivateSession: Bool
    public var isLiked: Bool

    public init(
        trackId: String?,
        title: String,
        artist: String,
        album: String?,
        artworkURL: String?,
        isPlaying: Bool,
        position: Double,
        duration: Double,
        volume: Double,
        playbackRate: Double,
        isShuffle: Bool,
        repeatMode: String,
        isPrivateSession: Bool,
        isLiked: Bool
    ) {
        self.trackId = trackId
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
        self.volume = volume
        self.playbackRate = playbackRate
        self.isShuffle = isShuffle
        self.repeatMode = repeatMode
        self.isPrivateSession = isPrivateSession
        self.isLiked = isLiked
    }
}

public enum RemoteCommand: Sendable {
    case play
    case pause
    case playPause
    case next
    case previous
    case seek(Double)
    case setVolume(Double)
    case toggleShuffle
    case cycleRepeat
    case toggleLike
    case togglePrivateSession
    case setPlaybackRate(Double)
    case playQueueIndex(Int)
    case moveQueueItem(from: Int, to: Int)
    case removeQueueItem(at: Int)
    case getQueue
    case getLyrics
    case getState
}

/// Zero-dependency Apple `Network.framework` HTTP + WebSocket server.
/// - Serves the bundled `bilalgursen/liquid-glass` Web Remote over HTTP (`GET /`).
/// - Upgrades `/ws` (or `/` with Upgrade: websocket) to RFC 6455 WebSocket with Cider-compatible JSON actions.
/// - Defaults to `127.0.0.1` (off by default); opt-in LAN mode binds `0.0.0.0` and lets in only paired phones and the PIN.
public actor RemoteControlServer {
    public static let shared = RemoteControlServer()

    private static let headerTerminator = Data("\r\n\r\n".utf8)
    private static let maxWebSocketPayloadBytes = 1_048_576
    static let maxConcurrentConnections = 64
    private static let httpHeaderTimeoutSeconds: TimeInterval = 5
    public nonisolated static let contentSecurityPolicy = [
        "default-src 'self'",
        "script-src 'self' 'unsafe-inline'",
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' https: http: data:",
        "connect-src 'self' ws: wss:",
        "base-uri 'none'",
        "frame-ancestors 'none'",
        "object-src 'none'"
    ].joined(separator: "; ")

    /// Sliding 1-second window limiting WebSocket messages per connection.
    struct WebSocketRateLimiter: Sendable {
        static let maxMessagesPerSecond = 30
        private var windowStart: Date = .distantPast
        private var count: Int = 0

        mutating func allow(at now: Date = .now) -> Bool {
            if now.timeIntervalSince(windowStart) >= 1.0 {
                windowStart = now
                count = 1
                return true
            }
            if count >= Self.maxMessagesPerSecond {
                return false
            }
            count += 1
            return true
        }
    }

    private struct StateEnvelope: Encodable {
        let status = 0
        let type = "playbackStateUpdate"
        let message = "OK"
        let data: RemotePlaybackSnapshot
    }

    /// What guests may know: not the volume, the likes or whether the session is private.
    private struct GuestStateEnvelope: Encodable {
        struct Song: Encodable {
            let title: String
            let artist: String
            let artworkURL: String?
            let isPlaying: Bool
            let position: Double
            let duration: Double
        }

        let status = 0
        let type = "playbackStateUpdate"
        let message = "OK"
        let data: Song

        init(_ snapshot: RemotePlaybackSnapshot) {
            let safeArt = snapshot.artworkURL.flatMap { raw -> String? in
                guard let url = URL(string: raw),
                      let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return raw }
                let hasSubsonicAuth = (components.queryItems ?? []).contains { ["u", "t", "s"].contains($0.name.lowercased()) }
                return hasSubsonicAuth ? nil : raw
            }
            data = Song(
                title: snapshot.title,
                artist: snapshot.artist,
                artworkURL: safeArt,
                isPlaying: snapshot.isPlaying,
                position: snapshot.position,
                duration: snapshot.duration
            )
        }
    }

    private let queue = DispatchQueue(label: "com.kresmusic.remote-server", qos: .userInitiated)
    private let jsonEncoder = JSONEncoder()
    private var listener: NWListener?
    /// Still giving its port back. A new listener cannot have the port before that.
    private var closing: NWListener?
    private var startsWhenClosed = false
    private var config = RemoteControlConfig(isEnabled: false, allowLAN: false, port: 26369)
    private var pairing = RemotePairing(pin: RemoteControlServer.generateToken())
    var guesses = GuessLimiter()
    /// Kept apart from `pairing`, which is replaced whenever the remote's settings change.
    var party: Party?
    private var onPhonesChanged: (@Sendable ([PairedPhone]) async -> Void)?
    var webSockets: [ObjectIdentifier: NWConnection] = [:]
    /// How each connection got in. A connection without an entry may do nothing.
    var webSocketAccess: [ObjectIdentifier: RemotePairing.Access] = [:]
    private var webSocketRateLimiters: [ObjectIdentifier: WebSocketRateLimiter] = [:]
    private var allConnections: [ObjectIdentifier: NWConnection] = [:]
    private var tvWebSocketIsLoopback: [ObjectIdentifier: Bool] = [:]
    private var latestSnapshot: RemotePlaybackSnapshot?
    private var latestQueue: (tracks: [Track], currentIndex: Int, owners: [String: PartyGuest]) = ([], 0, [:])
    private var latestLyricsJSON: [String: Any] = [:]
    private var commandHandler: (@Sendable (RemoteCommand) async -> Void)?
    private var webRemoteHTML: Data?
    private var tvStageHTML: Data?
    var tvPartyInfo: (joinLink: String?, guestCount: Int, qrPNG: Data?) = (nil, 0, nil)
    /// Separate rotatable token for remote LAN Smart TV browsers (`/ws/tv`, `/api/party/qr.png`).
    var tvToken: String = RemoteControlServer.generateTVToken()

    public static func generateToken() -> String {
        let digits = (0..<6).map { _ in String(Int.random(in: 0...9)) }.joined()
        return digits
    }

    public static func generateTVToken() -> String {
        RemotePairing.randomText(bytes: 16)
    }

    public func currentTVToken() -> String {
        tvToken
    }

    /// Rotates the TV browser token and disconnects any remote LAN TV WebSockets authenticated with the old token.
    @discardableResult
    public func rotateTVToken() -> String {
        tvToken = Self.generateTVToken()
        let toClose = webSocketAccess.compactMap { id, access -> ObjectIdentifier? in
            guard case .tvStage = access, tvWebSocketIsLoopback[id] != true else { return nil }
            return id
        }
        for id in toClose {
            removeWebSocket(id: id)
        }
        return tvToken
    }

    public func configure(
        config: RemoteControlConfig,
        webRemoteHTML: Data?,
        tvStageHTML: Data? = nil,
        onCommand: @escaping @Sendable (RemoteCommand) async -> Void
    ) {
        self.webRemoteHTML = webRemoteHTML
        if let tvStageHTML { self.tvStageHTML = tvStageHTML }
        self.commandHandler = onCommand
        let needsRestart = (self.config.listens != config.listens)
            || (self.config.opensLAN != config.opensLAN)
            || (self.config.port != config.port)
        self.config = config

        if !config.listens {
            stop()
        } else if needsRestart || listener == nil {
            stop()
            start()
        } else {
            closeWebSockets { !isAccepted($0) }
        }
    }

    private func isAccepted(_ access: RemotePairing.Access) -> Bool {
        switch access {
        case .phone, .pin: config.acceptsPhones
        case .thisMac: config.acceptsThisMac
        case .guest, .tvStage: config.isParty
        }
    }

    // MARK: - Pairing

    /// Call before `configure`, so that phones paired earlier are known from the start.
    public func setPairing(
        pin: String,
        phones: [PairedPhone],
        onPhonesChanged: @escaping @Sendable ([PairedPhone]) async -> Void
    ) {
        pairing = RemotePairing(pin: pin, phones: phones)
        self.onPhonesChanged = onPhonesChanged
    }

    /// Phones with a key stay connected; whoever came in with the old PIN has to pair again.
    public func updatePIN(_ pin: String) {
        guard pairing.pin != pin else { return }
        pairing.pin = pin
        guesses.reset()
        closeWebSockets { $0 == .pin }
    }

    public func offerPairingCode() -> String {
        pairing.offerCode()
    }

    public func withdrawPairingCode() {
        pairing.withdrawCode()
    }

    public func removePhone(_ id: UUID) {
        pairing.remove(id)
        closeWebSockets { $0 == .phone(id) }
        reportPhones()
    }

    private func closeWebSockets(where matches: (RemotePairing.Access) -> Bool) {
        for (id, access) in webSocketAccess where matches(access) { removeWebSocket(id: id) }
    }

    private func reportPhones() {
        let phones = pairing.phones
        Task { [onPhonesChanged] in await onPhonesChanged?(phones) }
    }

    public func broadcastState(_ snapshot: RemotePlaybackSnapshot) {
        latestSnapshot = snapshot
        guard !webSockets.isEmpty else { return }
        let full = try? jsonEncoder.encode(StateEnvelope(data: snapshot))
        let reduced = try? jsonEncoder.encode(GuestStateEnvelope(snapshot))
        broadcast { access in
            switch access {
            case .guest, .tvStage: reduced
            case .phone, .pin, .thisMac: full
            }
        }
    }

    public func updateQueue(_ tracks: [Track], currentIndex: Int, owners: [String: PartyGuest] = [:]) {
        latestQueue = (tracks, currentIndex, owners)
        guard !webSockets.isEmpty else { return }
        let full = Self.message(type: "queue", data: queueJSON(for: nil))
        let tv = Self.message(type: "queue", data: queueJSON(for: .tvStage))
        broadcast { access in
            switch access {
            case .guest: Self.message(type: "queue", data: queueJSON(for: access))
            case .tvStage: tv
            case .phone, .pin, .thisMac: full
            }
        }
    }

    public func updatePartyTVInfo(joinLink: String?, guestCount: Int, qrPNG: Data?) {
        tvPartyInfo = (joinLink, guestCount, qrPNG)
        let payload = Self.message(
            type: "tv-party-info",
            data: [
                "joinLink": joinLink ?? "",
                "guestCount": guestCount,
                "hasQR": qrPNG != nil
            ]
        )
        broadcast { access in
            if case .tvStage = access { payload } else { nil }
        }
    }

    public func broadcastPartyCheer(cheer: String, name: String, place: Double) {
        let payload = Self.message(
            type: "party-cheer",
            data: ["cheer": cheer, "name": name, "place": place]
        )
        broadcast { access in
            if case .tvStage = access { payload } else { nil }
        }
    }

    public func broadcastPartyTVKaraokeState(
        keyShift: Int,
        reducesVocals: Bool,
        scoreEnabled: Bool,
        twoSingers: Bool,
        singerLabel: String
    ) {
        let payload = Self.message(
            type: "tv-karaoke-state",
            data: [
                "keyShift": keyShift,
                "reducesVocals": reducesVocals,
                "scoreEnabled": scoreEnabled,
                "twoSingers": twoSingers,
                "singerLabel": singerLabel
            ]
        )
        broadcast { access in
            if case .tvStage = access { payload } else { nil }
        }
    }

    private func queueJSON(for access: RemotePairing.Access?) -> [[String: Any]] {
        switch access {
        case .guest(let id):
            return Self.queuePayload(
                latestQueue.tracks, currentIndex: latestQueue.currentIndex, owners: latestQueue.owners, viewer: id
            )
        case .tvStage:
            return Self.queuePayload(
                latestQueue.tracks, currentIndex: latestQueue.currentIndex, owners: latestQueue.owners, viewer: nil, forTV: true
            )
        default:
            return Self.queuePayload(
                latestQueue.tracks, currentIndex: latestQueue.currentIndex, owners: latestQueue.owners, viewer: nil
            )
        }
    }

    public func updateLyrics(_ doc: LyricDocument?) {
        defer {
            let message = Self.message(type: "lyrics", data: latestLyricsJSON)
            broadcast { _ in message }
        }
        guard let doc else {
            latestLyricsJSON = ["lines": [], "source": "None"]
            return
        }
        latestLyricsJSON = [
            "source": doc.source.rawValue,
            "isSynced": doc.isSynced,
            "lines": doc.lines.map { line in
                [
                    "time": Double(line.startMs) / 1000.0,
                    "text": line.text
                ]
            }
        ]
    }

    public func localLANIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            guard let ifaAddr = interface.ifa_addr else { continue }
            let addrFamily = ifaAddr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "en1" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        ifaAddr,
                        socklen_t(ifaAddr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    let trimmed = hostname.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                    let ip = String(bytes: trimmed, encoding: .utf8) ?? ""
                    if !ip.isEmpty && !ip.hasPrefix("127.") {
                        address = ip
                        if name == "en0" { break }
                    }
                }
            }
        }
        return address
    }

    // MARK: - Listener Lifecycle

    private func start() {
        guard closing == nil else {
            startsWhenClosed = true
            return
        }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        if !config.opensLAN {
            params.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: .ipv4(.loopback),
                port: NWEndpoint.Port(rawValue: config.port) ?? 26369
            )
        }

        do {
            let newListener: NWListener
            if config.opensLAN {
                newListener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: config.port) ?? 26369)
            } else {
                newListener = try NWListener(using: params)
            }
            newListener.newConnectionHandler = { [weak self] conn in
                Task { await self?.handleConnection(conn) }
            }
            newListener.start(queue: queue)
            listener = newListener
        } catch {
            listener = nil
        }
    }

    /// Starts listening again with the same settings, guests and keys.
    public func reopen() {
        guard config.listens else { return }
        stop()
        start()
    }

    private func closed(_ old: NWListener) {
        guard closing === old else { return }
        closing = nil
        guard startsWhenClosed else { return }
        startsWhenClosed = false
        start()
    }

    public func stop() {
        startsWhenClosed = false
        if let old = listener {
            closing = old
            old.stateUpdateHandler = { [weak self] state in
                if case .cancelled = state { Task { await self?.closed(old) } }
            }
            old.cancel()
        }
        listener = nil
        for (_, conn) in webSockets {
            conn.cancel()
        }
        for (_, conn) in allConnections {
            conn.cancel()
        }
        webSockets.removeAll()
        webSocketAccess.removeAll()
        webSocketRateLimiters.removeAll()
        tvWebSocketIsLoopback.removeAll()
        allConnections.removeAll()
    }

    // MARK: - Connection Handling (HTTP + RFC 6455 WebSocket Upgrade)

    private func handleConnection(_ conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        guard allConnections.count < Self.maxConcurrentConnections else {
            conn.cancel()
            return
        }
        allConnections[id] = conn
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed:
                Task { await self?.releaseConnection(id: id) }
            default:
                break
            }
        }
        conn.start(queue: queue)
        let deadline = Task { [weak conn] in
            do {
                try await Task.sleep(for: .seconds(Self.httpHeaderTimeoutSeconds))
            } catch {
                return
            }
            conn?.cancel()
        }
        readHTTPRequest(conn: conn, buffer: Data(), headerDeadline: deadline)
    }

    private func releaseConnection(id: ObjectIdentifier) {
        allConnections.removeValue(forKey: id)
        webSockets.removeValue(forKey: id)
        webSocketAccess.removeValue(forKey: id)
        webSocketRateLimiters.removeValue(forKey: id)
        tvWebSocketIsLoopback.removeValue(forKey: id)
    }

    private nonisolated func readHTTPRequest(conn: NWConnection, buffer: Data, headerDeadline: Task<Void, Never>) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else {
                headerDeadline.cancel()
                conn.cancel()
                return
            }
            var acc = buffer
            if let data { acc.append(data) }
            if let headerEnd = acc.range(of: Self.headerTerminator) {
                headerDeadline.cancel()
                let headerData = acc[..<headerEnd.lowerBound]
                let leftover = headerEnd.upperBound < acc.endIndex ? Data(acc[headerEnd.upperBound...]) : Data()
                if let headerText = String(data: headerData, encoding: .utf8) {
                    Task { await self.dispatchHTTP(headerText: headerText, leftover: leftover, conn: conn) }
                    return
                }
                conn.cancel()
                return
            }
            if isComplete || error != nil || acc.count > 32_768 {
                headerDeadline.cancel()
                conn.cancel()
                return
            }
            self.readHTTPRequest(conn: conn, buffer: acc, headerDeadline: headerDeadline)
        }
    }

    private func dispatchHTTP(headerText: String, leftover: Data, conn: NWConnection) {
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            conn.cancel()
            return
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            conn.cancel()
            return
        }
        let rawPath = String(parts[1])
        guard rawPath.hasPrefix("/"),
              rawPath.count <= 2_048,
              !rawPath.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            sendHTTP(conn: conn, status: "400 Bad Request", contentType: "application/json", body: Data("{\"error\":\"Invalid request path\"}".utf8))
            return
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }

        guard Self.isTrustedRequest(host: headers["host"], origin: headers["origin"]) else {
            sendHTTP(conn: conn, status: "403 Forbidden", contentType: "application/json", body: Data("{\"error\":\"Untrusted host or origin\"}".utf8))
            return
        }

        // Check WebSocket upgrade
        if headers["upgrade"]?.lowercased() == "websocket", let wsKey = headers["sec-websocket-key"] {
            if rawPath == "/ws/tv" || rawPath.hasPrefix("/ws/tv?") {
                guard config.isParty else {
                    sendUnauthorized(conn)
                    return
                }
                guard isAuthorizedForTV(rawPath: rawPath, headers: headers, conn: conn) else {
                    sendUnauthorized(conn)
                    return
                }
                let id = ObjectIdentifier(conn)
                webSocketAccess[id] = .tvStage
                tvWebSocketIsLoopback[id] = Self.isThisMac(conn)
                completeWebSocketHandshake(conn: conn, wsKey: wsKey, initialBuffer: leftover)
                return
            }
            guard let access = access(rawPath: rawPath, headers: headers, conn: conn) else {
                sendUnauthorized(conn)
                return
            }
            webSocketAccess[ObjectIdentifier(conn)] = access
            completeWebSocketHandshake(conn: conn, wsKey: wsKey, initialBuffer: leftover)
            return
        }

        // Serve Smart TV Karaoke Stage UI
        if rawPath == "/tv" || rawPath == "/tv/" || rawPath.hasPrefix("/tv?") {
            let body = tvStageHTML ?? Data(Self.fallbackTVHTML.utf8)
            sendHTTP(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8", body: body)
            return
        }

        if rawPath == "/api/party/qr.png" || rawPath.hasPrefix("/api/party/qr.png?") {
            guard config.isParty, let png = tvPartyInfo.qrPNG else {
                sendHTTP(conn: conn, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
                return
            }
            guard isAuthorizedForTV(rawPath: rawPath, headers: headers, conn: conn) else {
                sendUnauthorized(conn)
                return
            }
            sendHTTP(conn: conn, status: "200 OK", contentType: "image/png", body: png)
            return
        }

        // Serve Web Remote UI
        if rawPath == "/" || rawPath.hasPrefix("/?") || rawPath == "/index.html" {
            let body = webRemoteHTML ?? Data(Self.fallbackRemoteHTML.utf8)
            sendHTTP(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8", body: body)
            return
        }

        if rawPath == "/api/pair", parts[0] == "POST" {
            pair(headers: headers, conn: conn)
            return
        }

        if rawPath == "/api/party/join", parts[0] == "POST" {
            joinParty(headers: headers, conn: conn)
            return
        }

        if rawPath == "/api/party/me" {
            confirmGuest(access(rawPath: rawPath, headers: headers, conn: conn), conn: conn)
            return
        }

        if rawPath.hasPrefix("/api/state") {
            // Everything about the player, so only for those who control it.
            switch access(rawPath: rawPath, headers: headers, conn: conn) {
            case .phone, .pin, .thisMac: break
            case .guest, .tvStage, nil:
                sendUnauthorized(conn)
                return
            }
            let data = (try? jsonEncoder.encode(latestSnapshot)) ?? Data("{}".utf8)
            sendHTTP(conn: conn, status: "200 OK", contentType: "application/json", body: data)
            return
        }

        sendHTTP(conn: conn, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }

    /// Blocks other websites from driving the player through the user's browser: `Host` must be
    /// present and an address or local name (anti DNS rebinding), and `Origin`, when sent, must be this server.
    public nonisolated static func isTrustedRequest(host: String?, origin: String?) -> Bool {
        guard let host = host?.trimmingCharacters(in: .whitespaces).lowercased(), !host.isEmpty else {
            return false
        }
        let name: Substring
        if host.hasPrefix("[") {
            name = host.dropFirst().prefix { $0 != "]" }
        } else {
            name = host.prefix { $0 != ":" }
        }
        let isLocalName = name == "localhost" || name.hasSuffix(".localhost") || name.hasSuffix(".local")
        guard isLocalName || IPv4Address(String(name)) != nil || IPv6Address(String(name)) != nil else {
            return false
        }
        guard let origin else { return true }
        guard let components = URLComponents(string: origin.lowercased()), let originHost = components.host else {
            return false
        }
        let originAuthority = components.port.map { "\(originHost):\($0)" } ?? originHost
        return originAuthority == host
    }

    /// Authorizes `/ws/tv` and `/api/party/qr.png` via loopback OR valid `?tv=`/`X-KresMusic-TV-Token` (constant-time).
    public nonisolated static func isAuthorizedTVToken(
        _ offered: String?,
        expected: String?,
        isLoopback: Bool
    ) -> Bool {
        if isLoopback { return true }
        guard let offered, !offered.isEmpty,
              let expected, !expected.isEmpty else {
            return false
        }
        return constantTimeEqual(offered, expected)
    }

    private nonisolated static func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        RemotePairing.constantTimeEqual(lhs, rhs)
    }

    private func isAuthorizedForTV(rawPath: String, headers: [String: String], conn: NWConnection) -> Bool {
        if Self.isThisMac(conn) { return true }
        let host = Self.address(of: conn)
        guard !guesses.isLocked(host) else { return false }

        let components = URLComponents(string: "http://localhost\(rawPath)")
        let queryTV = components?.queryItems?.first(where: { $0.name == "tv" })?.value
        let headerTV = headers["x-kresmusic-tv-token"]
        let offeredTV = [headerTV, queryTV].compactMap { $0 }.filter { !$0.isEmpty }
        if offeredTV.contains(where: { Self.isAuthorizedTVToken($0, expected: tvToken, isLoopback: false) }) {
            guesses.recordSuccess(from: host)
            return true
        }

        // Also allow paired phone / PIN auth header or token query parameter.
        let queryToken = components?.queryItems?.first(where: { $0.name == "token" })?.value
        let offeredPair = [headers["x-kresmusic-token"], queryToken].compactMap { $0 }.filter { !$0.isEmpty }
        if config.acceptsPhones, offeredPair.contains(where: {
            if let acc = pairing.access(with: $0) {
                switch acc {
                case .phone, .pin: return true
                case .guest, .tvStage, .thisMac: return false
                }
            }
            return false
        }) {
            guesses.recordSuccess(from: host)
            return true
        }

        let allOffered = offeredTV + offeredPair
        if !allOffered.isEmpty {
            guesses.recordFailure(from: host, offered: allOffered)
        }
        return false
    }

    /// Swaps the code from the QR picture, or the PIN, for a key that belongs to this phone.
    private func pair(headers: [String: String], conn: NWConnection) {
        let host = Self.address(of: conn)
        let secret = headers["x-kresmusic-pair"] ?? ""
        let name = RemotePairing.deviceName(userAgent: headers["user-agent"] ?? "")
        guard config.acceptsPhones, !secret.isEmpty, !guesses.isLocked(host),
              let key = pairing.redeem(secret, name: name) else {
            guesses.recordFailure(from: host, offered: [secret])
            sendUnauthorized(conn)
            return
        }
        guesses.recordSuccess(from: host)
        reportPhones()
        let body = (try? JSONSerialization.data(withJSONObject: ["key": key])) ?? Data("{}".utf8)
        sendHTTP(conn: conn, status: "200 OK", contentType: "application/json", body: body)
    }

    private func access(rawPath: String, headers: [String: String], conn: NWConnection) -> RemotePairing.Access? {
        let host = Self.address(of: conn)
        let queryToken = URLComponents(string: "http://localhost\(rawPath)")?
            .queryItems?.first(where: { $0.name == "token" })?.value
        let offered = [headers["x-kresmusic-token"], queryToken].compactMap { $0 }.filter { !$0.isEmpty }
        if !guesses.isLocked(host), let key = offered.first(where: { self.access(withKey: $0) != nil }),
           let access = access(withKey: key) {
            if case .guest = access {
                // Being a guest must not help to guess the PIN, which opens far more.
                let others = offered.filter { $0 != key }
                if !others.isEmpty { guesses.recordFailure(from: host, offered: others) }
            } else {
                guesses.recordSuccess(from: host)
            }
            return access
        }
        if Self.isThisMac(conn) { return config.acceptsThisMac ? .thisMac : nil }
        if !guesses.isLocked(host) { guesses.recordFailure(from: host, offered: offered) }
        return nil
    }

    private func access(withKey key: String) -> RemotePairing.Access? {
        if config.isParty, let guest = party?.guests.guest(withKey: key) { return .guest(guest.id) }
        return config.acceptsPhones ? pairing.access(with: key) : nil
    }

    static func address(of conn: NWConnection) -> String {
        guard case .hostPort(let host, _) = conn.endpoint else { return "unknown" }
        return "\(host)"
    }

    private static func isThisMac(_ conn: NWConnection) -> Bool {
        ["127.0.0.1", "::1", "::ffff:127.0.0.1", "localhost"].contains(address(of: conn))
    }

    func sendUnauthorized(_ conn: NWConnection) {
        sendHTTP(conn: conn, status: "401 Unauthorized", contentType: "application/json", body: Data("{\"error\":\"Not paired\"}".utf8))
    }

    func sendHTTP(conn: NWConnection, status: String, contentType: String, body: Data) {
        let header = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Content-Security-Policy: \(Self.contentSecurityPolicy)",
            "Permissions-Policy: camera=(), geolocation=()",
            "Cache-Control: no-store",
            "Referrer-Policy: no-referrer",
            "X-Content-Type-Options: nosniff",
            "X-Frame-Options: DENY",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        var payload = Data(header.utf8)
        payload.append(body)
        conn.send(content: payload, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func completeWebSocketHandshake(conn: NWConnection, wsKey: String, initialBuffer: Data) {
        let magic = wsKey + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        let accept = Data(Insecure.SHA1.hash(data: Data(magic.utf8))).base64EncodedString()
        let response = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: \(accept)\r\n\r\n"

        let id = ObjectIdentifier(conn)
        webSockets[id] = conn

        conn.send(content: Data(response.utf8), completion: .contentProcessed { [weak self] err in
            guard let self else { return }
            if err != nil {
                Task { await self.removeWebSocket(id: id) }
                return
            }
            Task {
                await self.sendInitialState(to: conn)
                self.readWebSocketFrame(conn: conn, id: id, buffer: initialBuffer)
            }
        })
    }

    private func sendInitialState(to conn: NWConnection) {
        guard let access = webSocketAccess[ObjectIdentifier(conn)] else { return }
        if case .guest(let id) = access {
            let allowed = party?.guests.canControl(id) ?? false
            sendJSON(to: conn, object: ["status": 0, "type": "party-remote-access", "data": ["allowed": allowed]])
        }
        if case .tvStage = access {
            sendJSON(
                to: conn,
                object: Self.object(
                    type: "tv-party-info",
                    data: [
                        "joinLink": tvPartyInfo.joinLink ?? "",
                        "guestCount": tvPartyInfo.guestCount,
                        "hasQR": tvPartyInfo.qrPNG != nil
                    ]
                )
            )
        }
        if let snap = latestSnapshot {
            let state = switch access {
            case .guest, .tvStage:
                try? jsonEncoder.encode(GuestStateEnvelope(snap))
            case .phone, .pin, .thisMac:
                try? jsonEncoder.encode(StateEnvelope(data: snap))
            }
            if let state { sendTextPayload(state, to: conn) }
        }
        sendJSON(to: conn, object: Self.object(type: "queue", data: queueJSON(for: access)))
        sendJSON(to: conn, object: Self.object(type: "lyrics", data: latestLyricsJSON))
    }

    func detachWebSocketForDrain(id: ObjectIdentifier) -> NWConnection? {
        webSocketAccess[id] = nil
        webSocketRateLimiters.removeValue(forKey: id)
        tvWebSocketIsLoopback.removeValue(forKey: id)
        allConnections.removeValue(forKey: id)
        return webSockets.removeValue(forKey: id)
    }

    private func removeWebSocket(id: ObjectIdentifier) {
        webSockets[id]?.cancel()
        webSockets.removeValue(forKey: id)
        webSocketAccess.removeValue(forKey: id)
        webSocketRateLimiters.removeValue(forKey: id)
        tvWebSocketIsLoopback.removeValue(forKey: id)
        allConnections.removeValue(forKey: id)
    }

    private nonisolated func readWebSocketFrame(conn: NWConnection, id: ObjectIdentifier, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                conn.cancel()
                return
            }
            if error != nil {
                Task { await self.removeWebSocket(id: id) }
                return
            }
            var acc = buffer
            if let data { acc.append(data) }
            if acc.count > Self.maxWebSocketPayloadBytes + 16 {
                Task { await self.removeWebSocket(id: id) }
                return
            }

            while acc.count >= 2 {
                let b0 = acc[acc.startIndex]
                let b1 = acc[acc.startIndex + 1]
                let opcode = b0 & 0x0F
                let isMasked = (b1 & 0x80) != 0
                // RFC 6455 §5.1: clients MUST mask all frames sent to the server.
                if !isMasked {
                    Task { await self.removeWebSocket(id: id) }
                    return
                }
                var payloadLen = Int(b1 & 0x7F)
                var offset = 2

                if payloadLen == 126 {
                    guard acc.count >= 4 else { break }
                    payloadLen = Int(acc[acc.startIndex + 2]) << 8 | Int(acc[acc.startIndex + 3])
                    offset = 4
                } else if payloadLen == 127 {
                    guard acc.count >= 10 else { break }
                    var len64: UInt64 = 0
                    for i in 0..<8 {
                        len64 = (len64 << 8) | UInt64(acc[acc.startIndex + 2 + i])
                    }
                    if len64 > UInt64(Self.maxWebSocketPayloadBytes) {
                        Task { await self.removeWebSocket(id: id) }
                        return
                    }
                    payloadLen = Int(len64)
                    offset = 10
                }

                let maskLen = isMasked ? 4 : 0
                if (opcode & 0x08) != 0 && payloadLen > 125 {
                    Task { await self.removeWebSocket(id: id) }
                    return
                }
                guard acc.count >= offset + maskLen + payloadLen else { break }

                var payload = Data(acc[(acc.startIndex + offset + maskLen)..<(acc.startIndex + offset + maskLen + payloadLen)])
                if isMasked {
                    let maskStart = acc.startIndex + offset
                    for i in 0..<payload.count {
                        payload[i] ^= acc[maskStart + (i % 4)]
                    }
                }
                acc.removeFirst(offset + maskLen + payloadLen)
                if acc.isEmpty { acc = Data() }

                if opcode == 0x8 { // Close
                    Task { await self.removeWebSocket(id: id) }
                    return
                } else if opcode == 0x9 { // Ping -> Pong
                    let pong = Self.encodeWebSocketFrame(opcode: 0xA, payload: payload)
                    conn.send(content: pong, completion: .idempotent)
                } else if opcode == 0x1, let text = String(data: payload, encoding: .utf8) {
                    Task { await self.handleWebSocketText(text, conn: conn) }
                }
            }

            if isComplete {
                Task { await self.removeWebSocket(id: id) }
                return
            }
            self.readWebSocketFrame(conn: conn, id: id, buffer: acc)
        }
    }

    private func handleWebSocketText(_ text: String, conn: NWConnection) async {
        let connId = ObjectIdentifier(conn)
        var limiter = webSocketRateLimiters[connId] ?? WebSocketRateLimiter()
        let allowed = limiter.allow()
        webSocketRateLimiters[connId] = limiter
        guard allowed else { return }

        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = (json["action"] as? String)?.lowercased() else {
            return
        }
        // Asked again for every message: the sender may have been removed since the last one.
        let access = webSocketAccess[connId]
        guard Self.isAllowed(action, for: access, guestCanControl: isGuestAllowedControl(access)) else { return }
        if case .guest(let id) = access, let request = Self.guestRequest(from: json) {
            await handleGuestRequest(request, from: id, conn: conn)
            return
        }

        if let command = Self.parsePlayerCommand(action: action, json: json) {
            await commandHandler?(command)
            return
        }
        switch action {
        case "get-queue":
            sendJSON(to: conn, object: Self.object(type: "queue", data: queueJSON(for: access)))
        case "get-lyrics":
            sendJSON(to: conn, object: Self.object(type: "lyrics", data: latestLyricsJSON))
        case "get-currentmediaitem", "get-status":
            sendInitialState(to: conn)
        default:
            break
        }
    }

    nonisolated static func parsePlayerCommand(action: String, json: [String: Any]) -> RemoteCommand? {
        switch action {
        case "play": return .play
        case "pause": return .pause
        case "playpause": return .playPause
        case "next": return .next
        case "previous": return .previous
        case "shuffle": return .toggleShuffle
        case "repeat": return .cycleRepeat
        case "like", "toggle-like": return .toggleLike
        case "private", "toggle-private": return .togglePrivateSession
        case "seek":
            guard let time = jsonDouble(json["time"]), time.isFinite, time >= 0 else { return nil }
            return .seek(time)
        case "volume":
            guard let vol = jsonDouble(json["volume"]), vol.isFinite else { return nil }
            return .setVolume(min(max(vol, 0), 1))
        case "rate", "playback-rate":
            guard let rate = jsonDouble(json["rate"]), rate.isFinite else { return nil }
            return .setPlaybackRate(min(max(rate, 0.5), 2.0))
        case "play-queue-index":
            guard let idx = jsonInt(json["index"]), idx >= 0 else { return nil }
            return .playQueueIndex(idx)
        case "queue-move":
            guard let from = jsonInt(json["from"]), let to = jsonInt(json["to"]),
                  from >= 0, to >= 0, from != to else { return nil }
            return .moveQueueItem(from: from, to: to)
        case "queue-remove":
            guard let idx = jsonInt(json["index"]), idx >= 0 else { return nil }
            return .removeQueueItem(at: idx)
        default:
            return nil
        }
    }

    private nonisolated static func jsonDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        return nil
    }

    nonisolated static func jsonInt(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        // `Int(_:)` traps on doubles outside its range.
        if let d = value as? Double { return Int(exactly: d.rounded(.towardZero)) }
        return nil
    }

    /// Sends everyone the message meant for how they got in.
    private func broadcast(_ message: (RemotePairing.Access) -> Data?) {
        for (id, conn) in webSockets {
            guard let access = webSocketAccess[id], let data = message(access) else { continue }
            sendTextPayload(data, to: conn)
        }
    }

    private nonisolated static func object(type: String, data: Any) -> [String: Any] {
        ["status": 0, "type": type, "message": "OK", "data": data]
    }

    private nonisolated static func message(type: String, data: Any) -> Data? {
        try? JSONSerialization.data(withJSONObject: object(type: type, data: data))
    }

    private func sendTextPayload(_ data: Data, to conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        let frame = Self.encodeWebSocketFrame(opcode: 0x1, payload: data)
        conn.send(content: frame, completion: .contentProcessed { [weak self] error in
            if error != nil {
                Task { await self?.removeWebSocket(id: id) }
            }
        })
    }

    func sendJSON(to conn: NWConnection, object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        sendTextPayload(data, to: conn)
    }

    nonisolated static func encodeWebSocketFrame(opcode: UInt8, payload: Data) -> Data {
        var frame = Data()
        frame.append(0x80 | opcode)
        if payload.count < 126 {
            frame.append(UInt8(payload.count))
        } else if payload.count < 65_536 {
            frame.append(126)
            frame.append(UInt8((payload.count >> 8) & 0xFF))
            frame.append(UInt8(payload.count & 0xFF))
        } else {
            frame.append(127)
            let len = UInt64(payload.count)
            for shift in stride(from: 56, through: 0, by: -8) {
                frame.append(UInt8((len >> shift) & 0xFF))
            }
        }
        frame.append(payload)
        return frame
    }

    private static let fallbackRemoteHTML = """
    <!doctype html><html><body style="background:#0b0b0e;color:#fff;font-family:-apple-system,sans-serif;padding:24px;">
    <h2>KresMusic Web Remote</h2><p>WebRemote/index.html resource not found in bundle.</p></body></html>
    """

    private static let fallbackTVHTML = """
    <!doctype html><html><body style="background:#0b0b0e;color:#fff;font-family:-apple-system,sans-serif;padding:24px;">
    <h2>KresMusic TV Stage</h2><p>WebRemote/tv.html resource not found in bundle.</p></body></html>
    """
}
