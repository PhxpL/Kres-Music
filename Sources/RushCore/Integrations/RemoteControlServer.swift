import Foundation
import Network

/// Zero-dependency Apple `Network.framework` HTTP + WebSocket server.
/// - Serves the bundled `bilalgursen/liquid-glass` Web Remote over HTTP (`GET /`).
/// - Upgrades `/ws` (or `/` with Upgrade: websocket) to RFC 6455 WebSocket with Cider-compatible JSON actions.
/// - Defaults to `127.0.0.1` (off by default); opt-in LAN mode binds `0.0.0.0` and lets in only paired phones and the PIN.
public actor RemoteControlServer {
    public static let shared = RemoteControlServer()

    static let maxConcurrentConnections = 64
    private static let httpHeaderTimeoutSeconds: TimeInterval = 5
    public nonisolated static let contentSecurityPolicy = RemoteHTTPCodec.contentSecurityPolicy

    typealias WebSocketRateLimiter = RemoteWebSocketRateLimiter

    private struct QueueSnapshot {
        var tracks: [Track] = []
        var currentIndex = 0
        var owners: [String: PartyGuest] = [:]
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
    private var latestQueue = QueueSnapshot()
    private var latestLyricsJSON: [String: Any] = [:]
    private var commandHandler: (@Sendable (RemoteCommand) async -> Void)?
    private var webRemoteHTML: Data?
    private var tvStageHTML: Data?
    var tvPartyInfo: (joinLink: String?, guestCount: Int, qrPNG: Data?) = (nil, 0, nil)
    /// Separate rotatable token for remote LAN Smart TV browsers (`/ws/tv`, `/api/party/qr.png`).
    var tvToken: String = RemoteControlServer.generateTVToken()

    public static func generateToken() -> String { (0..<6).map { _ in String(Int.random(in: 0...9)) }.joined() }
    public static func generateTVToken() -> String { RemotePairing.randomText(bytes: 16) }
    public func currentTVToken() -> String { tvToken }

    /// Rotates the TV browser token and disconnects any remote LAN TV WebSockets authenticated with the old token.
    @discardableResult
    public func rotateTVToken() -> String {
        tvToken = Self.generateTVToken()
        let toClose = webSocketAccess.compactMap { id, access -> ObjectIdentifier? in
            if case .tvStage = access, tvWebSocketIsLoopback[id] != true { return id }
            return nil
        }
        toClose.forEach(removeWebSocket)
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
        let needsRestart = self.config.listens != config.listens
            || self.config.opensLAN != config.opensLAN
            || self.config.port != config.port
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

    public func offerPairingCode() -> String { pairing.offerCode() }
    public func withdrawPairingCode() { pairing.withdrawCode() }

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

    // MARK: - Broadcast State

    public func broadcastState(_ snapshot: RemotePlaybackSnapshot) {
        latestSnapshot = snapshot
        guard !webSockets.isEmpty else { return }
        let full = try? jsonEncoder.encode(RemoteStateEnvelope(data: snapshot))
        let reduced = try? jsonEncoder.encode(RemoteGuestStateEnvelope(snapshot))
        broadcast { access in
            switch access {
            case .guest, .tvStage: reduced
            case .phone, .pin, .thisMac: full
            }
        }
    }

    public func updateQueue(_ tracks: [Track], currentIndex: Int, owners: [String: PartyGuest] = [:]) {
        latestQueue = QueueSnapshot(tracks: tracks, currentIndex: currentIndex, owners: owners)
        guard !webSockets.isEmpty else { return }
        let full = RemoteCommandParser.messageData(type: "queue", data: queueJSON(for: nil))
        let tv = RemoteCommandParser.messageData(type: "queue", data: queueJSON(for: .tvStage))
        broadcast { access in
            switch access {
            case .guest: RemoteCommandParser.messageData(type: "queue", data: queueJSON(for: access))
            case .tvStage: tv
            case .phone, .pin, .thisMac: full
            }
        }
    }

    private func tvPartyInfoObject() -> [String: Any] {
        RemoteCommandParser.messageObject(
            type: "tv-party-info",
            data: ["joinLink": tvPartyInfo.joinLink ?? "", "guestCount": tvPartyInfo.guestCount, "hasQR": tvPartyInfo.qrPNG != nil]
        )
    }

    public func updatePartyTVInfo(joinLink: String?, guestCount: Int, qrPNG: Data?) {
        tvPartyInfo = (joinLink, guestCount, qrPNG)
        let payload = try? JSONSerialization.data(withJSONObject: tvPartyInfoObject())
        broadcast { if case .tvStage = $0 { payload } else { nil } }
    }

    public func broadcastPartyCheer(cheer: String, name: String, place: Double) {
        let payload = RemoteCommandParser.messageData(type: "party-cheer", data: ["cheer": cheer, "name": name, "place": place])
        broadcast { if case .tvStage = $0 { payload } else { nil } }
    }

    public func broadcastPartyTVKaraokeState(
        keyShift: Int, reducesVocals: Bool, scoreEnabled: Bool, twoSingers: Bool, singerLabel: String
    ) {
        let data: [String: Any] = [
            "keyShift": keyShift, "reducesVocals": reducesVocals, "scoreEnabled": scoreEnabled,
            "twoSingers": twoSingers, "singerLabel": singerLabel
        ]
        let payload = RemoteCommandParser.messageData(type: "tv-karaoke-state", data: data)
        broadcast { if case .tvStage = $0 { payload } else { nil } }
    }

    private func queueJSON(for access: RemotePairing.Access?) -> [[String: Any]] {
        let viewer: UUID? = if case .guest(let id) = access { id } else { nil }
        let forTV: Bool = if case .tvStage = access { true } else { false }
        return Self.queuePayload(
            latestQueue.tracks, currentIndex: latestQueue.currentIndex, owners: latestQueue.owners, viewer: viewer, forTV: forTV
        )
    }

    public func updateLyrics(_ doc: LyricDocument?) {
        defer {
            let message = RemoteCommandParser.messageData(type: "lyrics", data: latestLyricsJSON)
            broadcast { _ in message }
        }
        guard let doc else {
            latestLyricsJSON = ["lines": [], "source": "None"]
            return
        }
        latestLyricsJSON = [
            "source": doc.source.rawValue,
            "isSynced": doc.isSynced,
            "lines": doc.lines.map { line -> [String: Any] in
                var item: [String: Any] = [
                    "time": Double(line.startMs) / 1000.0,
                    "text": line.text
                ]
                if let bg = line.displayBackgroundText {
                    item["background"] = bg
                }
                if line.isBackgroundOnly {
                    item["backgroundOnly"] = true
                }
                return item
            }
        ]
    }

    public func localLANIPAddress() -> String? { RemoteNetworkInfo.localLANIPAddress() }

    // MARK: - Listener Lifecycle

    private func start() {
        guard closing == nil else { startsWhenClosed = true; return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let port = NWEndpoint.Port(rawValue: config.port) ?? 26369
        if !config.opensLAN { params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: port) }
        do {
            let newListener = config.opensLAN ? try NWListener(using: params, on: port) : try NWListener(using: params)
            newListener.newConnectionHandler = { [weak self] conn in Task { await self?.handleConnection(conn) } }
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
        webSockets.values.forEach { $0.cancel() }
        allConnections.values.forEach { $0.cancel() }
        webSockets.removeAll(); webSocketAccess.removeAll(); webSocketRateLimiters.removeAll()
        tvWebSocketIsLoopback.removeAll(); allConnections.removeAll()
    }

    // MARK: - Connection Handling (HTTP + RFC 6455 WebSocket Upgrade)

    private func handleConnection(_ conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        guard allConnections.count < Self.maxConcurrentConnections else { conn.cancel(); return }
        allConnections[id] = conn
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed: Task { await self?.clearConnectionState(id: id) }
            default: break
            }
        }
        conn.start(queue: queue)
        let deadline = Task { [weak conn] in
            do { try await Task.sleep(for: .seconds(Self.httpHeaderTimeoutSeconds)) } catch { return }
            conn?.cancel()
        }
        RemoteHTTPCodec.readRequest(conn: conn, headerDeadline: deadline) { [weak self] headerText, leftover in
            guard let self else { conn.cancel(); return }
            Task { await self.dispatchHTTP(headerText: headerText, leftover: leftover, conn: conn) }
        }
    }

    private func clearConnectionState(id: ObjectIdentifier) {
        allConnections.removeValue(forKey: id)
        webSockets.removeValue(forKey: id)
        webSocketAccess.removeValue(forKey: id)
        webSocketRateLimiters.removeValue(forKey: id)
        tvWebSocketIsLoopback.removeValue(forKey: id)
    }

    private func dispatchHTTP(headerText: String, leftover: Data, conn: NWConnection) {
        guard let request = RemoteHTTPCodec.parseRequest(headerText) else { conn.cancel(); return }
        guard RemoteHTTPCodec.isValidPath(request.rawPath) else {
            sendJSONError(conn, status: "400 Bad Request", message: "Invalid request path")
            return
        }
        guard Self.isTrustedRequest(host: request.headers["host"], origin: request.headers["origin"]) else {
            sendJSONError(conn, status: "403 Forbidden", message: "Untrusted host or origin")
            return
        }
        if request.headers["upgrade"]?.lowercased() == "websocket", let wsKey = request.headers["sec-websocket-key"] {
            handleWebSocketUpgrade(request: request, wsKey: wsKey, leftover: leftover, conn: conn)
            return
        }
        routeHTTP(request: request, conn: conn)
    }

    private func handleWebSocketUpgrade(request: RemoteHTTPRequest, wsKey: String, leftover: Data, conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        if request.rawPath == "/ws/tv" || request.rawPath.hasPrefix("/ws/tv?") {
            guard config.isParty, isAuthorizedForTV(rawPath: request.rawPath, headers: request.headers, conn: conn) else {
                sendUnauthorized(conn); return
            }
            webSocketAccess[id] = .tvStage
            tvWebSocketIsLoopback[id] = RemoteNetworkInfo.isThisMac(conn)
        } else {
            guard let access = access(rawPath: request.rawPath, headers: request.headers, conn: conn) else {
                sendUnauthorized(conn); return
            }
            webSocketAccess[id] = access
        }
        completeWebSocketHandshake(conn: conn, wsKey: wsKey, initialBuffer: leftover)
    }

    private func routeHTTP(request: RemoteHTTPRequest, conn: NWConnection) {
        switch RemoteHTTPCodec.classifyRoute(for: request) {
        case .tvStage:
            sendHTTP(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8",
                     body: tvStageHTML ?? Data(RemoteHTTPCodec.fallbackTVHTML.utf8))
        case .partyQR:
            guard config.isParty, let png = tvPartyInfo.qrPNG else { sendNotFound(conn); return }
            guard isAuthorizedForTV(rawPath: request.rawPath, headers: request.headers, conn: conn) else {
                sendUnauthorized(conn); return
            }
            sendHTTP(conn: conn, status: "200 OK", contentType: "image/png", body: png)
        case .webRemote:
            sendHTTP(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8",
                     body: webRemoteHTML ?? Data(RemoteHTTPCodec.fallbackRemoteHTML.utf8))
        case .pair: pair(headers: request.headers, conn: conn)
        case .partyJoin: joinParty(headers: request.headers, conn: conn)
        case .partyMe: confirmGuest(access(rawPath: request.rawPath, headers: request.headers, conn: conn), conn: conn)
        case .state: serveState(rawPath: request.rawPath, headers: request.headers, conn: conn)
        case .notFound: sendNotFound(conn)
        }
    }

    private func serveState(rawPath: String, headers: [String: String], conn: NWConnection) {
        // Everything about the player, so only for those who control it.
        switch access(rawPath: rawPath, headers: headers, conn: conn) {
        case .phone, .pin, .thisMac: break
        case .guest, .tvStage, nil: sendUnauthorized(conn); return
        }
        sendHTTP(conn: conn, status: "200 OK", contentType: "application/json",
                 body: (try? jsonEncoder.encode(latestSnapshot)) ?? Data("{}".utf8))
    }

    // MARK: - Auth & Helpers

    public nonisolated static func isTrustedRequest(host: String?, origin: String?) -> Bool {
        RemoteHTTPCodec.isTrustedRequest(host: host, origin: origin)
    }

    public nonisolated static func isAuthorizedTVToken(_ offered: String?, expected: String?, isLoopback: Bool) -> Bool {
        RemoteHTTPCodec.isAuthorizedTVToken(offered, expected: expected, isLoopback: isLoopback)
    }

    private func isAuthorizedForTV(rawPath: String, headers: [String: String], conn: NWConnection) -> Bool {
        if RemoteNetworkInfo.isThisMac(conn) { return true }
        let host = Self.address(of: conn)
        guard !guesses.isLocked(host) else { return false }

        let offeredTV = RemoteHTTPCodec.extractTokens(header: "x-kresmusic-tv-token", queryName: "tv", headers: headers, rawPath: rawPath)
        if offeredTV.contains(where: { Self.isAuthorizedTVToken($0, expected: tvToken, isLoopback: false) }) {
            guesses.recordSuccess(from: host)
            return true
        }
        let offeredPair = RemoteHTTPCodec.extractTokens(header: "x-kresmusic-token", queryName: "token", headers: headers, rawPath: rawPath)
        if config.acceptsPhones, offeredPair.contains(where: isPairOrPinToken) {
            guesses.recordSuccess(from: host)
            return true
        }
        let allOffered = offeredTV + offeredPair
        if !allOffered.isEmpty { guesses.recordFailure(from: host, offered: allOffered) }
        return false
    }

    private func isPairOrPinToken(_ token: String) -> Bool {
        guard let acc = pairing.access(with: token) else { return false }
        if case .phone = acc { return true }
        if case .pin = acc { return true }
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
        sendHTTP(conn: conn, status: "200 OK", contentType: "application/json",
                 body: (try? JSONSerialization.data(withJSONObject: ["key": key])) ?? Data("{}".utf8))
    }

    private func access(rawPath: String, headers: [String: String], conn: NWConnection) -> RemotePairing.Access? {
        let host = Self.address(of: conn)
        let offered = RemoteHTTPCodec.extractTokens(header: "x-kresmusic-token", queryName: "token", headers: headers, rawPath: rawPath)
        if !guesses.isLocked(host) {
            for candidate in offered {
                guard let resolved = access(withKey: candidate) else { continue }
                if case .guest = resolved {
                    // Being a guest must not help to guess the PIN, which opens far more.
                    let others = offered.filter { $0 != candidate }
                    if !others.isEmpty { guesses.recordFailure(from: host, offered: others) }
                } else {
                    guesses.recordSuccess(from: host)
                }
                return resolved
            }
        }
        if RemoteNetworkInfo.isThisMac(conn) { return config.acceptsThisMac ? .thisMac : nil }
        if !guesses.isLocked(host) { guesses.recordFailure(from: host, offered: offered) }
        return nil
    }

    private func access(withKey key: String) -> RemotePairing.Access? {
        if config.isParty, let guest = party?.guests.guest(withKey: key) { return .guest(guest.id) }
        return config.acceptsPhones ? pairing.access(with: key) : nil
    }

    static func address(of conn: NWConnection) -> String { RemoteNetworkInfo.address(of: conn) }
    func sendUnauthorized(_ conn: NWConnection) { sendJSONError(conn, status: "401 Unauthorized", message: "Not paired") }
    private func sendNotFound(_ conn: NWConnection) {
        sendHTTP(conn: conn, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
    }
    private func sendJSONError(_ conn: NWConnection, status: String, message: String) {
        sendHTTP(conn: conn, status: status, contentType: "application/json", body: Data("{\"error\":\"\(message)\"}".utf8))
    }

    func sendHTTP(conn: NWConnection, status: String, contentType: String, body: Data) {
        let payload = RemoteHTTPCodec.buildResponse(status: status, contentType: contentType, body: body)
        conn.send(content: payload, completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: - WebSocket I/O

    private func completeWebSocketHandshake(conn: NWConnection, wsKey: String, initialBuffer: Data) {
        let id = ObjectIdentifier(conn)
        webSockets[id] = conn
        conn.send(content: RemoteWebSocketCodec.handshakeResponse(for: wsKey), completion: .contentProcessed { [weak self] err in
            guard let self else { return }
            if err != nil { Task { await self.removeWebSocket(id: id) }; return }
            Task { await self.startWebSocketLoop(conn: conn, id: id, initialBuffer: initialBuffer) }
        })
    }

    private func startWebSocketLoop(conn: NWConnection, id: ObjectIdentifier, initialBuffer: Data) {
        sendInitialState(to: conn)
        RemoteWebSocketCodec.readFrames(conn: conn, buffer: initialBuffer) { [weak self] event in
            guard let self else { conn.cancel(); return }
            switch event {
            case .closed: Task { await self.removeWebSocket(id: id) }
            case .ping(let payload):
                conn.send(content: Self.encodeWebSocketFrame(opcode: 0xA, payload: payload), completion: .idempotent)
            case .text(let text): Task { await self.handleWebSocketText(text, conn: conn) }
            }
        }
    }

    private func sendInitialState(to conn: NWConnection) {
        guard let access = webSocketAccess[ObjectIdentifier(conn)] else { return }
        if case .guest(let id) = access {
            let allowed = party?.guests.canControl(id) ?? false
            sendJSON(to: conn, object: ["status": 0, "type": "party-remote-access", "data": ["allowed": allowed]])
        }
        if case .tvStage = access { sendJSON(to: conn, object: tvPartyInfoObject()) }
        if let snap = latestSnapshot {
            let state = switch access {
            case .guest, .tvStage: try? jsonEncoder.encode(RemoteGuestStateEnvelope(snap))
            case .phone, .pin, .thisMac: try? jsonEncoder.encode(RemoteStateEnvelope(data: snap))
            }
            if let state { sendTextPayload(state, to: conn) }
        }
        sendJSON(to: conn, object: RemoteCommandParser.messageObject(type: "queue", data: queueJSON(for: access)))
        sendJSON(to: conn, object: RemoteCommandParser.messageObject(type: "lyrics", data: latestLyricsJSON))
    }

    func detachWebSocketForDrain(id: ObjectIdentifier) -> NWConnection? {
        let conn = webSockets.removeValue(forKey: id)
        clearConnectionState(id: id)
        return conn
    }

    private func removeWebSocket(id: ObjectIdentifier) {
        webSockets[id]?.cancel()
        clearConnectionState(id: id)
    }

    private func handleWebSocketText(_ text: String, conn: NWConnection) async {
        let connId = ObjectIdentifier(conn)
        var limiter = webSocketRateLimiters[connId] ?? WebSocketRateLimiter()
        let allowed = limiter.allow()
        webSocketRateLimiters[connId] = limiter
        guard allowed, let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = (json["action"] as? String)?.lowercased() else { return }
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
        case "get-queue": sendJSON(to: conn, object: RemoteCommandParser.messageObject(type: "queue", data: queueJSON(for: access)))
        case "get-lyrics": sendJSON(to: conn, object: RemoteCommandParser.messageObject(type: "lyrics", data: latestLyricsJSON))
        case "get-currentmediaitem", "get-status": sendInitialState(to: conn)
        default: break
        }
    }

    nonisolated static func parsePlayerCommand(action: String, json: [String: Any]) -> RemoteCommand? {
        RemoteCommandParser.parsePlayerCommand(action: action, json: json)
    }

    nonisolated static func jsonInt(_ value: Any?) -> Int? { RemoteCommandParser.jsonInt(value) }
    nonisolated static func encodeWebSocketFrame(opcode: UInt8, payload: Data) -> Data {
        RemoteWebSocketCodec.encodeFrame(opcode: opcode, payload: payload)
    }

    /// Sends everyone the message meant for how they got in.
    private func broadcast(_ message: (RemotePairing.Access) -> Data?) {
        for (id, conn) in webSockets {
            guard let access = webSocketAccess[id], let data = message(access) else { continue }
            sendTextPayload(data, to: conn)
        }
    }

    private func sendTextPayload(_ data: Data, to conn: NWConnection) {
        let id = ObjectIdentifier(conn)
        conn.send(content: Self.encodeWebSocketFrame(opcode: 0x1, payload: data), completion: .contentProcessed { [weak self] err in
            if err != nil { Task { await self?.removeWebSocket(id: id) } }
        })
    }

    func sendJSON(to conn: NWConnection, object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        sendTextPayload(data, to: conn)
    }
}
