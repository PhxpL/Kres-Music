import Darwin
import Foundation

public actor DiscordIPCClient {
    public static let shared = DiscordIPCClient()

    public static let defaultApplicationId = "1411019391843172514"
    private static let opHandshake: UInt32 = 0
    private static let opFrame: UInt32 = 1
    private static let opClose: UInt32 = 2

    private var fd: Int32 = -1
    private var lastKey: String?
    private var connectedAppId: String?

    public var isConnected: Bool {
        fd >= 0
    }

    public func checkLocalDiscordAvailable(applicationId: String = DiscordIPCClient.defaultApplicationId) -> Bool {
        if fd >= 0 { return true }
        return connect(applicationId: applicationId)
    }

    @discardableResult
    public func connect(applicationId: String = DiscordIPCClient.defaultApplicationId) -> Bool {
        if fd >= 0, connectedAppId == applicationId {
            return true
        }
        disconnect()

        for path in Self.candidateSocketPaths() {
            if let socketFD = Self.openUnixSocket(path: path) {
                let handshake = "{\"v\":1,\"client_id\":\"\(applicationId)\"}"
                let frame = Self.encodeFrame(opcode: Self.opHandshake, payload: handshake)
                if Self.writeAll(fd: socketFD, data: frame), Self.readFrame(fd: socketFD) != nil {
                    self.fd = socketFD
                    self.connectedAppId = applicationId
                    return true
                }
                Darwin.close(socketFD)
            }
        }
        return false
    }

    public func disconnect() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
        connectedAppId = nil
        lastKey = nil
    }

    public func updatePresence(
        track: Track?,
        isPlaying: Bool,
        position: TimeInterval,
        duration: TimeInterval,
        enabled: Bool,
        applicationId: String
    ) {
        guard enabled, let track, isPlaying else {
            clearPresence()
            return
        }
        let key = "\(track.id)|\(Int(duration))"
        if key == lastKey, fd >= 0 {
            return
        }
        let appId = applicationId.isEmpty ? Self.defaultApplicationId : applicationId
        guard connect(applicationId: appId) else { return }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let startMs = nowMs - Int64(max(0, position) * 1000.0)
        let remainingMs = Int64(max(0, duration - position) * 1000.0)
        let endMs = nowMs + remainingMs

        let payloadDict: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": ProcessInfo.processInfo.processIdentifier,
                "activity": Self.buildActivityDictionary(
                    track: track,
                    startMs: startMs,
                    endMs: duration > 0 ? endMs : nil
                )
            ],
            "nonce": UUID().uuidString
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: payloadDict),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return
        }
        let frame = Self.encodeFrame(opcode: Self.opFrame, payload: jsonString)
        if Self.writeAll(fd: fd, data: frame) {
            _ = Self.readFrame(fd: fd)
            lastKey = key
        } else {
            disconnect()
        }
    }

    public func clearPresence() {
        guard fd >= 0 else {
            lastKey = nil
            return
        }
        let payloadDict: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": ProcessInfo.processInfo.processIdentifier,
                "activity": NSNull()
            ],
            "nonce": UUID().uuidString
        ]
        if let jsonData = try? JSONSerialization.data(withJSONObject: payloadDict),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            let frame = Self.encodeFrame(opcode: Self.opFrame, payload: jsonString)
            _ = Self.writeAll(fd: fd, data: frame)
        }
        lastKey = nil
    }

    // MARK: - Framing & Helpers

    public static func encodeFrame(opcode: UInt32, payload: String) -> Data {
        let body = Data(payload.utf8)
        var data = Data(capacity: 8 + body.count)
        var opLE = opcode.littleEndian
        var lenLE = UInt32(body.count).littleEndian
        withUnsafeBytes(of: &opLE) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &lenLE) { data.append(contentsOf: $0) }
        data.append(body)
        return data
    }

    public static func decodeFrameHeader(_ data: Data) -> (opcode: UInt32, length: UInt32)? {
        guard data.count >= 8 else { return nil }
        let op = data.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
        let len = data.dropFirst(4).prefix(4).withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
        return (op, len)
    }

    private static func buildActivityDictionary(track: Track, startMs: Int64, endMs: Int64?) -> [String: Any] {
        var timestamps: [String: Any] = ["start": startMs]
        if let endMs { timestamps["end"] = endMs }

        var assets: [String: Any] = [
            "large_image": track.highResArtworkURL?.absoluteString
                ?? "https://raw.githubusercontent.com/kushagrasinghx/BitChord/main/app/src/main/ic_launcher-playstore.png"
        ]
        if let albumName = track.album?.name, !albumName.isEmpty {
            assets["large_text"] = albumName
        }

        return [
            "type": 2, // Listening
            "status_display_type": 1,
            "details": track.title,
            "state": track.artistDisplay,
            "timestamps": timestamps,
            "assets": assets,
            "buttons": [
                [
                    "label": "Listen on YouTube Music",
                    "url": "https://music.youtube.com/watch?v=\(track.id)"
                ]
            ]
        ]
    }

    private static func candidateSocketPaths() -> [String] {
        let roots = [
            ProcessInfo.processInfo.environment["TMPDIR"],
            "/tmp"
        ].compactMap { $0?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .map { "/\($0)" }

        var paths: [String] = []
        for root in roots {
            for i in 0...9 {
                let path = "\(root)/discord-ipc-\(i)"
                if FileManager.default.fileExists(atPath: path) {
                    paths.append(path)
                }
            }
        }
        return paths
    }

    private static func openUnixSocket(path: String) -> Int32? {
        let sock = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard sock >= 0 else { return nil }

        var timeout = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else {
            Darwin.close(sock)
            return nil
        }
        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: bytes.count + 1) { cPtr in
                for (i, b) in bytes.enumerated() {
                    cPtr[i] = CChar(bitPattern: b)
                }
                cPtr[bytes.count] = 0
            }
        }

        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(sock, $0, len)
            }
        }
        if res == 0 {
            return sock
        }
        Darwin.close(sock)
        return nil
    }

    private static func writeAll(fd: Int32, data: Data) -> Bool {
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return false }
            var offset = 0
            while offset < data.count {
                let written = Darwin.write(fd, base.advanced(by: offset), data.count - offset)
                if written <= 0 { return false }
                offset += written
            }
            return true
        }
    }

    private static func readFrame(fd: Int32) -> (UInt32, String)? {
        var header = Data(count: 8)
        let readHeader = header.withUnsafeMutableBytes { buf -> Int in
            guard let base = buf.baseAddress else { return -1 }
            return Darwin.read(fd, base, 8)
        }
        guard readHeader == 8, let (op, len) = decodeFrameHeader(header), len > 0, len < 1_048_576 else {
            return nil
        }
        var body = Data(count: Int(len))
        let readBody = body.withUnsafeMutableBytes { buf -> Int in
            guard let base = buf.baseAddress else { return -1 }
            return Darwin.read(fd, base, Int(len))
        }
        guard readBody == Int(len), let str = String(data: body, encoding: .utf8) else {
            return nil
        }
        return (op, str)
    }
}
