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

public struct RemoteABLoopSnapshot: Codable, Sendable, Equatable {
    public var startSeconds: Double?
    public var endSeconds: Double?
    public var isActive: Bool
    public var completedLoops: Int

    public init(startSeconds: Double?, endSeconds: Double?, isActive: Bool, completedLoops: Int) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.isActive = isActive
        self.completedLoops = completedLoops
    }
}

public struct RemoteOutputDeviceSnapshot: Codable, Sendable, Equatable {
    public var name: String
    public var transportLabel: String
    public var symbol: String

    public init(name: String, transportLabel: String, symbol: String) {
        self.name = name
        self.transportLabel = transportLabel
        self.symbol = symbol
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
    public var abLoop: RemoteABLoopSnapshot?
    public var outputDevice: RemoteOutputDeviceSnapshot?

    public init(
        trackId: String?, title: String, artist: String, album: String?, artworkURL: String?,
        isPlaying: Bool, position: Double, duration: Double, volume: Double, playbackRate: Double,
        isShuffle: Bool, repeatMode: String, isPrivateSession: Bool, isLiked: Bool,
        abLoop: RemoteABLoopSnapshot? = nil, outputDevice: RemoteOutputDeviceSnapshot? = nil
    ) {
        self.trackId = trackId; self.title = title; self.artist = artist; self.album = album
        self.artworkURL = artworkURL; self.isPlaying = isPlaying; self.position = position
        self.duration = duration; self.volume = volume; self.playbackRate = playbackRate
        self.isShuffle = isShuffle; self.repeatMode = repeatMode
        self.isPrivateSession = isPrivateSession; self.isLiked = isLiked
        self.abLoop = abLoop; self.outputDevice = outputDevice
    }
}

public enum RemoteCommand: Sendable {
    case play, pause, playPause, next, previous
    case seek(Double), setVolume(Double), setPlaybackRate(Double)
    case toggleShuffle, cycleRepeat, toggleLike, togglePrivateSession
    case playQueueIndex(Int), moveQueueItem(from: Int, to: Int), removeQueueItem(at: Int)
    case setABLoopStart, setABLoopEnd, toggleABLoop, clearABLoop
    case getQueue, getLyrics, getState
}

/// Sliding 1-second window limiting WebSocket messages per connection.
struct RemoteWebSocketRateLimiter: Sendable {
    static let maxMessagesPerSecond = 30
    private var windowStart: Date = .distantPast
    private var count: Int = 0

    mutating func allow(at now: Date = .now) -> Bool {
        if now.timeIntervalSince(windowStart) >= 1.0 {
            windowStart = now
            count = 1
            return true
        }
        guard count < Self.maxMessagesPerSecond else { return false }
        count += 1
        return true
    }
}

struct RemoteStateEnvelope: Encodable {
    let status = 0
    let type = "playbackStateUpdate"
    let message = "OK"
    let data: RemotePlaybackSnapshot
}

struct RemoteGuestSong: Encodable {
    let title: String
    let artist: String
    let artworkURL: String?
    let isPlaying: Bool
    let position: Double
    let duration: Double
}

/// What guests may know: not the volume, the likes or whether the session is private.
struct RemoteGuestStateEnvelope: Encodable {
    let status = 0
    let type = "playbackStateUpdate"
    let message = "OK"
    let data: RemoteGuestSong

    init(_ snapshot: RemotePlaybackSnapshot) {
        let safeArt = snapshot.artworkURL.flatMap { raw -> String? in
            guard let url = URL(string: raw),
                  let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
            let secretParams: Set<String> = ["u", "t", "s", "p"]
            let hasSubsonicAuth = (components.queryItems ?? []).contains { secretParams.contains($0.name.lowercased()) }
            return hasSubsonicAuth ? nil : raw
        }
        data = RemoteGuestSong(
            title: snapshot.title, artist: snapshot.artist, artworkURL: safeArt,
            isPlaying: snapshot.isPlaying, position: snapshot.position, duration: snapshot.duration
        )
    }
}

struct RemoteHTTPRequest: Sendable {
    let method: String
    let rawPath: String
    let headers: [String: String]
}

enum RemoteHTTPRoute: Sendable {
    case tvStage, partyQR, webRemote, pair, partyJoin, partyMe, state, notFound
}

enum RemoteHTTPCodec {
    static let headerTerminator = Data("\r\n\r\n".utf8)
    static let maxHeaderBytes = 32_768
    static let contentSecurityPolicy = [
        "default-src 'self'", "script-src 'self' 'unsafe-inline'", "style-src 'self' 'unsafe-inline'",
        "img-src 'self' https: http: data:", "connect-src 'self' ws: wss:",
        "base-uri 'none'", "frame-ancestors 'none'", "object-src 'none'"
    ].joined(separator: "; ")

    static let fallbackRemoteHTML = "<!doctype html><html><body style=\"background:#0b0b0e;color:#fff;"
        + "font-family:-apple-system,sans-serif;padding:24px;\"><h2>KresMusic Web Remote</h2>"
        + "<p>WebRemote/index.html resource not found in bundle.</p></body></html>"

    static let fallbackTVHTML = "<!doctype html><html><body style=\"background:#0b0b0e;color:#fff;"
        + "font-family:-apple-system,sans-serif;padding:24px;\"><h2>KresMusic TV Stage</h2>"
        + "<p>WebRemote/tv.html resource not found in bundle.</p></body></html>"

    private static let uniqueHeaders: Set<String> = [
        "host", "origin", "x-kresmusic-token", "x-kresmusic-pair", "x-kresmusic-party", "x-kresmusic-tv-token"
    ]

    static func parseRequest(_ headerText: String) -> RemoteHTTPRequest? {
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            // Reject duplicate Host, Origin, or auth headers to block smuggling/origin bypasses.
            if uniqueHeaders.contains(key), headers[key] != nil { return nil }
            headers[key] = value
        }
        return RemoteHTTPRequest(method: String(parts[0]), rawPath: String(parts[1]), headers: headers)
    }

    static func classifyRoute(for request: RemoteHTTPRequest) -> RemoteHTTPRoute {
        let path = request.rawPath
        if path == "/tv" || path == "/tv/" || path.hasPrefix("/tv?") { return .tvStage }
        if path == "/api/party/qr.png" || path.hasPrefix("/api/party/qr.png?") { return .partyQR }
        if path == "/" || path.hasPrefix("/?") || path == "/index.html" { return .webRemote }
        if path == "/api/pair", request.method == "POST" { return .pair }
        if path == "/api/party/join", request.method == "POST" { return .partyJoin }
        if path == "/api/party/me" { return .partyMe }
        if path == "/api/state" || path.hasPrefix("/api/state?") { return .state }
        return .notFound
    }

    static func isValidPath(_ rawPath: String) -> Bool {
        rawPath.hasPrefix("/")
            && !rawPath.hasPrefix("//")
            && rawPath.count <= 2_048
            && !rawPath.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
    }

    static func extractTokens(header: String, queryName: String, headers: [String: String], rawPath: String) -> [String] {
        let query = URLComponents(string: "http://localhost\(rawPath)")?
            .queryItems?.first(where: { $0.name == queryName })?.value
        return [headers[header], query].compactMap { $0 }.filter { !$0.isEmpty }
    }

    static func parseHostName(from host: String) -> Substring? {
        if host.hasPrefix("[") {
            guard let closeIdx = host.firstIndex(of: "]") else { return nil }
            let after = host[host.index(after: closeIdx)...]
            guard after.isEmpty || isValidPortSuffix(after) else { return nil }
            return host[host.index(after: host.startIndex)..<closeIdx]
        }
        if let colonIdx = host.firstIndex(of: ":") {
            guard isValidPortSuffix(host[colonIdx...]) else { return nil }
            return host[..<colonIdx]
        }
        return host[...]
    }

    private static func isValidPortSuffix(_ suffix: Substring) -> Bool {
        guard suffix.hasPrefix(":") else { return false }
        let digits = suffix.dropFirst()
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), let port = UInt16(digits), port > 0 else { return false }
        return true
    }

    /// Blocks other websites from driving the player through the user's browser: `Host` must be
    /// present and an address or local name (anti DNS rebinding), and `Origin`, when sent, must be this server.
    static func isTrustedRequest(host: String?, origin: String?) -> Bool {
        guard let host = host?.trimmingCharacters(in: .whitespaces).lowercased(), !host.isEmpty,
              let name = parseHostName(from: host) else { return false }
        let isLocalName = name == "localhost" || name.hasSuffix(".localhost") || name.hasSuffix(".local")
        guard isLocalName || IPv4Address(String(name)) != nil || IPv6Address(String(name)) != nil else { return false }
        guard let origin else { return true }
        guard let components = URLComponents(string: origin.trimmingCharacters(in: .whitespaces).lowercased()),
              let scheme = components.scheme, scheme == "http" || scheme == "https",
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.path.isEmpty || components.path == "/",
              let originHost = components.host else { return false }
        let originAuthority = components.port.map { "\(originHost):\($0)" } ?? originHost
        return originAuthority == host
    }

    /// Authorizes `/ws/tv` and `/api/party/qr.png` via loopback OR valid `?tv=`/`X-KresMusic-TV-Token` (constant-time).
    static func isAuthorizedTVToken(_ offered: String?, expected: String?, isLoopback: Bool) -> Bool {
        if isLoopback { return true }
        guard let offered, !offered.isEmpty, let expected, !expected.isEmpty else { return false }
        return RemotePairing.constantTimeEqual(offered, expected)
    }

    static func buildResponse(status: String, contentType: String, body: Data) -> Data {
        let header = [
            "HTTP/1.1 \(status)", "Content-Type: \(contentType)", "Content-Length: \(body.count)",
            "Content-Security-Policy: \(contentSecurityPolicy)", "Permissions-Policy: camera=(), geolocation=()",
            "Cache-Control: no-store", "Referrer-Policy: no-referrer",
            "X-Content-Type-Options: nosniff", "X-Frame-Options: DENY", "Connection: close", "", ""
        ].joined(separator: "\r\n")
        var payload = Data(header.utf8)
        payload.append(body)
        return payload
    }

    static func readRequest(
        conn: NWConnection,
        buffer: Data = Data(),
        headerDeadline: Task<Void, Never>,
        onHeader: @escaping @Sendable (String, Data) -> Void
    ) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { data, _, isComplete, error in
            var acc = buffer
            if let data { acc.append(data) }
            if let headerEnd = acc.range(of: headerTerminator) {
                headerDeadline.cancel()
                let leftover = headerEnd.upperBound < acc.endIndex ? Data(acc[headerEnd.upperBound...]) : Data()
                if let headerText = String(data: acc[..<headerEnd.lowerBound], encoding: .utf8) {
                    onHeader(headerText, leftover)
                    return
                }
                conn.cancel()
                return
            }
            if isComplete || error != nil || acc.count > maxHeaderBytes {
                headerDeadline.cancel()
                conn.cancel()
                return
            }
            readRequest(conn: conn, buffer: acc, headerDeadline: headerDeadline, onHeader: onHeader)
        }
    }
}

enum RemoteWebSocketCodec {
    static let maxPayloadBytes = 1_048_576
    private static let guid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    enum Frame: Sendable, Equatable {
        case close, ping(Data), text(String), ignored
    }

    enum DecodeResult: Sendable, Equatable {
        case needMore, invalid, frame(Frame)
    }

    enum StreamEvent: Sendable {
        case closed, ping(Data), text(String)
    }

    private enum LengthDecode: Equatable {
        case needMore, invalid, decoded(length: Int, headerOffset: Int)
    }

    static func handshakeResponse(for key: String) -> Data {
        let accept = Data(Insecure.SHA1.hash(data: Data((key + guid).utf8))).base64EncodedString()
        let lines = [
            "HTTP/1.1 101 Switching Protocols", "Upgrade: websocket", "Connection: Upgrade",
            "Sec-WebSocket-Accept: \(accept)", "", ""
        ]
        return Data(lines.joined(separator: "\r\n").utf8)
    }

    static func encodeFrame(opcode: UInt8, payload: Data) -> Data {
        var frame = Data([0x80 | opcode])
        if payload.count < 126 {
            frame.append(UInt8(payload.count))
        } else if payload.count < 65_536 {
            frame.append(contentsOf: [126, UInt8((payload.count >> 8) & 0xFF), UInt8(payload.count & 0xFF)])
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

    static func readFrames(
        conn: NWConnection,
        buffer: Data,
        onEvent: @escaping @Sendable (StreamEvent) -> Void
    ) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
            if error != nil {
                onEvent(.closed)
                return
            }
            var acc = buffer
            if let data { acc.append(data) }
            if acc.count > maxPayloadBytes + 16 || drainFrames(from: &acc, onEvent: onEvent) || isComplete {
                onEvent(.closed)
                return
            }
            readFrames(conn: conn, buffer: acc, onEvent: onEvent)
        }
    }

    private static func drainFrames(from buffer: inout Data, onEvent: (StreamEvent) -> Void) -> Bool {
        while true {
            switch decodeNextFrame(from: &buffer) {
            case .needMore: return false
            case .invalid, .frame(.close): return true
            case .frame(.ping(let payload)): onEvent(.ping(payload))
            case .frame(.text(let text)): onEvent(.text(text))
            case .frame(.ignored): break
            }
        }
    }

    static func decodeNextFrame(from buffer: inout Data) -> DecodeResult {
        guard buffer.count >= 2 else { return .needMore }
        let start = buffer.startIndex
        let opcode = buffer[start] & 0x0F
        let headerByte = buffer[start + 1]
        // RFC 6455 §5.1: clients MUST mask all frames sent to the server.
        guard (headerByte & 0x80) != 0 else { return .invalid }

        let lengthResult = decodePayloadLength(from: buffer, indicator: headerByte & 0x7F)
        guard case .decoded(let payloadLen, let offset) = lengthResult else {
            return lengthResult == .needMore ? .needMore : .invalid
        }
        if (opcode & 0x08) != 0 && payloadLen > 125 { return .invalid }

        let frameSize = offset + 4 + payloadLen
        guard buffer.count >= frameSize else { return .needMore }
        let payload = unmaskPayload(from: buffer, maskOffset: offset, length: payloadLen)
        buffer.removeFirst(frameSize)
        if buffer.isEmpty { buffer = Data() }
        return .frame(classifyFrame(opcode: opcode, payload: payload))
    }

    private static func decodePayloadLength(from buffer: Data, indicator: UInt8) -> LengthDecode {
        let start = buffer.startIndex
        if indicator < 126 { return .decoded(length: Int(indicator), headerOffset: 2) }
        if indicator == 126 {
            guard buffer.count >= 4 else { return .needMore }
            return .decoded(length: Int(buffer[start + 2]) << 8 | Int(buffer[start + 3]), headerOffset: 4)
        }
        guard buffer.count >= 10 else { return .needMore }
        var len64: UInt64 = 0
        for index in 0..<8 { len64 = (len64 << 8) | UInt64(buffer[start + 2 + index]) }
        guard len64 <= UInt64(maxPayloadBytes) else { return .invalid }
        return .decoded(length: Int(len64), headerOffset: 10)
    }

    private static func unmaskPayload(from buffer: Data, maskOffset: Int, length: Int) -> Data {
        let maskStart = buffer.startIndex + maskOffset
        var payload = Data(buffer[(maskStart + 4)..<(maskStart + 4 + length)])
        for index in 0..<payload.count { payload[index] ^= buffer[maskStart + (index % 4)] }
        return payload
    }

    private static func classifyFrame(opcode: UInt8, payload: Data) -> Frame {
        if opcode == 0x8 { return .close }
        if opcode == 0x9 { return .ping(payload) }
        if opcode == 0x1, let text = String(data: payload, encoding: .utf8) { return .text(text) }
        return .ignored
    }
}

enum RemoteCommandParser {
    private static let simpleCommands: [String: RemoteCommand] = [
        "play": .play, "pause": .pause, "playpause": .playPause, "next": .next, "previous": .previous,
        "shuffle": .toggleShuffle, "repeat": .cycleRepeat, "like": .toggleLike, "toggle-like": .toggleLike,
        "private": .togglePrivateSession, "toggle-private": .togglePrivateSession,
        "ab-loop-set-a": .setABLoopStart, "ab-loop-set-b": .setABLoopEnd,
        "ab-loop-toggle": .toggleABLoop, "ab-loop-clear": .clearABLoop
    ]

    static func parsePlayerCommand(action: String, json: [String: Any]) -> RemoteCommand? {
        if let simple = simpleCommands[action] { return simple }
        if let queueCommand = parseQueueCommand(action: action, json: json) { return queueCommand }
        switch action {
        case "seek":
            guard let time = jsonDouble(json["time"]), time.isFinite, time >= 0 else { return nil }
            return .seek(time)
        case "volume":
            guard let vol = jsonDouble(json["volume"]), vol.isFinite else { return nil }
            return .setVolume(min(max(vol, 0), 1))
        case "rate", "playback-rate":
            guard let rate = jsonDouble(json["rate"]), rate.isFinite else { return nil }
            return .setPlaybackRate(min(max(rate, 0.5), 2.0))
        default:
            return nil
        }
    }

    private static func parseQueueCommand(action: String, json: [String: Any]) -> RemoteCommand? {
        switch action {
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

    static func jsonDouble(_ value: Any?) -> Double? {
        if let doubleValue = value as? Double { return doubleValue }
        if let intValue = value as? Int { return Double(intValue) }
        return nil
    }

    static func jsonInt(_ value: Any?) -> Int? {
        if let intValue = value as? Int { return intValue }
        // `Int(_:)` traps on doubles outside its range.
        if let doubleValue = value as? Double { return Int(exactly: doubleValue.rounded(.towardZero)) }
        return nil
    }

    static func messageObject(type: String, data: Any) -> [String: Any] {
        ["status": 0, "type": type, "message": "OK", "data": data]
    }

    static func messageData(type: String, data: Any) -> Data? {
        try? JSONSerialization.data(withJSONObject: messageObject(type: type, data: data))
    }
}

enum RemoteNetworkInfo {
    static func address(of conn: NWConnection) -> String {
        guard case .hostPort(let host, _) = conn.endpoint else { return "unknown" }
        return "\(host)"
    }

    static func isThisMac(_ conn: NWConnection) -> Bool {
        ["127.0.0.1", "::1", "::ffff:127.0.0.1", "localhost"].contains(address(of: conn))
    }

    static func localLANIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            guard let (name, ip) = ipv4InterfaceAddress(from: ptr.pointee) else { continue }
            address = ip
            if name == "en0" { break }
        }
        return address
    }

    private static func ipv4InterfaceAddress(from interface: ifaddrs) -> (name: String, ip: String)? {
        guard let ifaAddr = interface.ifa_addr, ifaAddr.pointee.sa_family == UInt8(AF_INET) else { return nil }
        let name = String(cString: interface.ifa_name)
        guard name == "en0" || name == "en1" else { return nil }
        var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        getnameinfo(ifaAddr, socklen_t(ifaAddr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
        let ip = String(bytes: hostname.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, encoding: .utf8) ?? ""
        return !ip.isEmpty && !ip.hasPrefix("127.") ? (name, ip) : nil
    }
}
