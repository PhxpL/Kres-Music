import CryptoKit
import Foundation
import Network

public struct RemoteControlConfig: Sendable, Equatable {
    public var isEnabled: Bool
    public var allowLAN: Bool
    public var port: UInt16

    public init(isEnabled: Bool, allowLAN: Bool, port: UInt16 = 26369) {
        self.isEnabled = isEnabled
        self.allowLAN = allowLAN
        self.port = port
    }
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

    private struct StateEnvelope: Encodable {
        let status = 0
        let type = "playbackStateUpdate"
        let message = "OK"
        let data: RemotePlaybackSnapshot
    }

    private let queue = DispatchQueue(label: "com.kresmusic.remote-server", qos: .userInitiated)
    private let jsonEncoder = JSONEncoder()
    private var listener: NWListener?
    private var config = RemoteControlConfig(isEnabled: false, allowLAN: false, port: 26369)
    private var pairing = RemotePairing(pin: RemoteControlServer.generateToken())
    private var guesses = GuessLimiter()
    private var onPhonesChanged: (@Sendable ([PairedPhone]) async -> Void)?
    private var webSockets: [ObjectIdentifier: NWConnection] = [:]
    /// How each connection got in. The Mac itself needs no key and has no entry.
    private var webSocketAccess: [ObjectIdentifier: RemotePairing.Access] = [:]
    private var latestSnapshot: RemotePlaybackSnapshot?
    private var latestQueueJSON: [[String: Any]] = []
    private var latestLyricsJSON: [String: Any] = [:]
    private var commandHandler: (@Sendable (RemoteCommand) async -> Void)?
    private var webRemoteHTML: Data?

    public static func generateToken() -> String {
        let digits = (0..<6).map { _ in String(Int.random(in: 0...9)) }.joined()
        return digits
    }

    public func configure(
        config: RemoteControlConfig,
        webRemoteHTML: Data?,
        onCommand: @escaping @Sendable (RemoteCommand) async -> Void
    ) {
        self.webRemoteHTML = webRemoteHTML
        self.commandHandler = onCommand
        let needsRestart = (self.config.isEnabled != config.isEnabled)
            || (self.config.allowLAN != config.allowLAN)
            || (self.config.port != config.port)
        self.config = config

        if !config.isEnabled {
            stop()
        } else if needsRestart || listener == nil {
            stop()
            start()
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
        guard let data = try? jsonEncoder.encode(StateEnvelope(data: snapshot)) else { return }
        broadcastTextPayload(data)
    }

    public func updateQueue(_ tracks: [Track], currentIndex: Int) {
        latestQueueJSON = tracks.enumerated().map { idx, t in
            [
                "index": idx,
                "id": t.id,
                "title": t.title,
                "artist": t.artistDisplay,
                "artworkURL": t.mediumArtworkURL?.absoluteString ?? "",
                "duration": t.durationSeconds ?? 0,
                "isCurrent": idx == currentIndex
            ]
        }
        broadcastJSON(type: "queue", data: latestQueueJSON)
    }

    public func updateLyrics(_ doc: LyricDocument?) {
        defer { broadcastJSON(type: "lyrics", data: latestLyricsJSON) }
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
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        if !config.allowLAN {
            params.requiredLocalEndpoint = NWEndpoint.hostPort(
                host: .ipv4(.loopback),
                port: NWEndpoint.Port(rawValue: config.port) ?? 26369
            )
        }

        do {
            let newListener: NWListener
            if config.allowLAN {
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

    public func stop() {
        listener?.cancel()
        listener = nil
        for (_, conn) in webSockets {
            conn.cancel()
        }
        webSockets.removeAll()
        webSocketAccess.removeAll()
    }

    // MARK: - Connection Handling (HTTP + RFC 6455 WebSocket Upgrade)

    private func handleConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        readHTTPRequest(conn: conn, buffer: Data())
    }

    private nonisolated func readHTTPRequest(conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self else {
                conn.cancel()
                return
            }
            var acc = buffer
            if let data { acc.append(data) }
            if let headerEnd = acc.range(of: Self.headerTerminator) {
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
                conn.cancel()
                return
            }
            self.readHTTPRequest(conn: conn, buffer: acc)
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
            let access = access(rawPath: rawPath, headers: headers, conn: conn)
            guard access != nil || Self.isThisMac(conn) else {
                sendUnauthorized(conn)
                return
            }
            webSocketAccess[ObjectIdentifier(conn)] = access
            completeWebSocketHandshake(conn: conn, wsKey: wsKey, initialBuffer: leftover)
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

        if rawPath.hasPrefix("/api/state") {
            guard access(rawPath: rawPath, headers: headers, conn: conn) != nil || Self.isThisMac(conn) else {
                sendUnauthorized(conn)
                return
            }
            let data = (try? jsonEncoder.encode(latestSnapshot)) ?? Data("{}".utf8)
            sendHTTP(conn: conn, status: "200 OK", contentType: "application/json", body: data)
            return
        }

        sendHTTP(conn: conn, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }

    /// Blocks other websites from driving the player through the user's browser: the `Origin`,
    /// when sent, must be this server, and `Host` must be an address or local name (anti DNS rebinding).
    public nonisolated static func isTrustedRequest(host: String?, origin: String?) -> Bool {
        let host = host?.lowercased()
        if let host {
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
        }
        guard let origin else { return true }
        guard let host, let components = URLComponents(string: origin.lowercased()), let originHost = components.host else {
            return false
        }
        let originAuthority = components.port.map { "\(originHost):\($0)" } ?? originHost
        return originAuthority == host
    }

    /// Swaps the code from the QR picture, or the PIN, for a key that belongs to this phone.
    private func pair(headers: [String: String], conn: NWConnection) {
        let host = Self.address(of: conn)
        let secret = headers["x-kresmusic-pair"] ?? ""
        let name = RemotePairing.deviceName(userAgent: headers["user-agent"] ?? "")
        guard config.allowLAN, !secret.isEmpty, !guesses.isLocked(host),
              let key = pairing.redeem(secret, name: name) else {
            guesses.recordFailure(from: host, offered: [secret])
            sendUnauthorized(conn)
            return
        }
        guesses.recordSuccess(from: host)
        reportPhones()
        sendHTTP(conn: conn, status: "200 OK", contentType: "application/json", body: Data("{\"key\":\"\(key)\"}".utf8))
    }

    private func access(rawPath: String, headers: [String: String], conn: NWConnection) -> RemotePairing.Access? {
        let host = Self.address(of: conn)
        guard config.allowLAN, !guesses.isLocked(host) else { return nil }
        let queryToken = URLComponents(string: "http://localhost\(rawPath)")?
            .queryItems?.first(where: { $0.name == "token" })?.value
        let offered = [headers["x-kresmusic-token"], queryToken].compactMap { $0 }.filter { !$0.isEmpty }
        if let access = offered.lazy.compactMap({ self.pairing.access(with: $0) }).first {
            guesses.recordSuccess(from: host)
            return access
        }
        if !Self.isThisMac(conn) { guesses.recordFailure(from: host, offered: offered) }
        return nil
    }

    private static func address(of conn: NWConnection) -> String {
        guard case .hostPort(let host, _) = conn.endpoint else { return "unknown" }
        return "\(host)"
    }

    /// Without LAN control the server listens on this Mac only, so everyone who gets here is local.
    private static func isThisMac(_ conn: NWConnection) -> Bool {
        ["127.0.0.1", "::1", "::ffff:127.0.0.1", "localhost"].contains(address(of: conn))
    }

    private func sendUnauthorized(_ conn: NWConnection) {
        sendHTTP(conn: conn, status: "401 Unauthorized", contentType: "application/json", body: Data("{\"error\":\"Not paired\"}".utf8))
    }

    private func sendHTTP(conn: NWConnection, status: String, contentType: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\n\r\n"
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
        if let snap = latestSnapshot,
           let data = try? jsonEncoder.encode(StateEnvelope(data: snap)) {
            sendTextPayload(data, to: conn)
        }
        sendJSON(to: conn, object: ["status": 0, "type": "queue", "message": "OK", "data": latestQueueJSON])
        sendJSON(to: conn, object: ["status": 0, "type": "lyrics", "message": "OK", "data": latestLyricsJSON])
    }

    private func removeWebSocket(id: ObjectIdentifier) {
        webSockets[id]?.cancel()
        webSockets.removeValue(forKey: id)
        webSocketAccess.removeValue(forKey: id)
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
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = (json["action"] as? String)?.lowercased() else {
            return
        }

        switch action {
        case "play":
            await commandHandler?(.play)
        case "pause":
            await commandHandler?(.pause)
        case "playpause":
            await commandHandler?(.playPause)
        case "next":
            await commandHandler?(.next)
        case "previous":
            await commandHandler?(.previous)
        case "seek":
            if let time = Self.jsonDouble(json["time"]), time.isFinite {
                await commandHandler?(.seek(time))
            }
        case "volume":
            if let vol = Self.jsonDouble(json["volume"]), vol.isFinite {
                await commandHandler?(.setVolume(vol))
            }
        case "shuffle":
            await commandHandler?(.toggleShuffle)
        case "repeat":
            await commandHandler?(.cycleRepeat)
        case "like", "toggle-like":
            await commandHandler?(.toggleLike)
        case "private", "toggle-private":
            await commandHandler?(.togglePrivateSession)
        case "rate", "playback-rate":
            if let rate = Self.jsonDouble(json["rate"]), rate.isFinite {
                await commandHandler?(.setPlaybackRate(rate))
            }
        case "play-queue-index":
            if let idx = Self.jsonInt(json["index"]) {
                await commandHandler?(.playQueueIndex(idx))
            }
        case "get-queue":
            sendJSON(to: conn, object: ["status": 0, "type": "queue", "message": "OK", "data": latestQueueJSON])
        case "get-lyrics":
            sendJSON(to: conn, object: ["status": 0, "type": "lyrics", "message": "OK", "data": latestLyricsJSON])
        case "get-currentmediaitem", "get-status":
            sendInitialState(to: conn)
        default:
            break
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

    private func broadcastTextPayload(_ data: Data) {
        let frame = Self.encodeWebSocketFrame(opcode: 0x1, payload: data)
        for (id, conn) in webSockets {
            conn.send(content: frame, completion: .contentProcessed { [weak self] error in
                if error != nil {
                    Task { await self?.removeWebSocket(id: id) }
                }
            })
        }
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

    private func broadcastJSON(type: String, data payload: Any) {
        guard !webSockets.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: ["status": 0, "type": type, "message": "OK", "data": payload]) else { return }
        broadcastTextPayload(data)
    }

    private func sendJSON(to conn: NWConnection, object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        sendTextPayload(data, to: conn)
    }

    private nonisolated static func encodeWebSocketFrame(opcode: UInt8, payload: Data) -> Data {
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
}
