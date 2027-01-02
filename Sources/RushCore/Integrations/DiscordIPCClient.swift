import Darwin
import Foundation
import os

public actor DiscordIPCClient {
    public static let shared = DiscordIPCClient()

    /// Shared Discord Application ID from `DiscordAppConfig`. Empty until KresMusic registers one.
    public static var defaultApplicationId: String { DiscordAppConfig.bundledDefaultApplicationId }
    private static let opHandshake: UInt32 = 0
    private static let opFrame: UInt32 = 1

    /// Serializes blocking POSIX AF_UNIX socket I/O off Swift's cooperative concurrency pool.
    private final class SocketBridge: @unchecked Sendable {
        private let ioQueue = DispatchQueue(label: "com.rush.discord.ipc", qos: .utility)
        private let connectedFlag = OSAllocatedUnfairLock(initialState: false)
        private var fd: Int32 = -1
        private var connectedAppId: String?

        var isConnected: Bool {
            connectedFlag.withLock { $0 }
        }

        deinit {
            if fd >= 0 {
                Darwin.close(fd)
                fd = -1
            }
        }

        func connect(applicationId: String) async -> Bool {
            await withCheckedContinuation { continuation in
                ioQueue.async {
                    let ok = self.connectSync(applicationId: applicationId)
                    continuation.resume(returning: ok)
                }
            }
        }

        func disconnect() async {
            await withCheckedContinuation { continuation in
                ioQueue.async {
                    self.disconnectSync()
                    continuation.resume()
                }
            }
        }

        func sendFrame(applicationId: String, payloadData: Data) async -> Bool {
            await withCheckedContinuation { continuation in
                ioQueue.async {
                    guard self.connectSync(applicationId: applicationId) else {
                        continuation.resume(returning: false)
                        return
                    }
                    let frame = DiscordIPCClient.encodeFrame(opcode: DiscordIPCClient.opFrame, body: payloadData)
                    if DiscordIPCClient.writeAll(fd: self.fd, data: frame) {
                        _ = DiscordIPCClient.readFrame(fd: self.fd)
                        continuation.resume(returning: true)
                    } else {
                        self.disconnectSync()
                        continuation.resume(returning: false)
                    }
                }
            }
        }

        func sendClearFrame(payloadData: Data) async {
            await withCheckedContinuation { continuation in
                ioQueue.async {
                    guard self.fd >= 0 else {
                        continuation.resume()
                        return
                    }
                    let frame = DiscordIPCClient.encodeFrame(opcode: DiscordIPCClient.opFrame, body: payloadData)
                    if !DiscordIPCClient.writeAll(fd: self.fd, data: frame) {
                        self.disconnectSync()
                    }
                    continuation.resume()
                }
            }
        }

        private func connectSync(applicationId: String) -> Bool {
            if fd >= 0, connectedAppId == applicationId {
                return true
            }
            disconnectSync()
            guard !applicationId.isEmpty else { return false }

            guard let handshakeData = try? JSONSerialization.data(withJSONObject: [
                "v": 1,
                "client_id": applicationId
            ]) else {
                return false
            }
            let frame = DiscordIPCClient.encodeFrame(opcode: DiscordIPCClient.opHandshake, body: handshakeData)

            for path in DiscordIPCClient.candidateSocketPaths() {
                if let socketFD = DiscordIPCClient.openUnixSocket(path: path) {
                    if DiscordIPCClient.writeAll(fd: socketFD, data: frame),
                       DiscordIPCClient.readFrame(fd: socketFD) != nil {
                        self.fd = socketFD
                        self.connectedAppId = applicationId
                        self.connectedFlag.withLock { $0 = true }
                        return true
                    }
                    Darwin.close(socketFD)
                }
            }
            return false
        }

        private func disconnectSync() {
            if fd >= 0 {
                Darwin.close(fd)
                fd = -1
            }
            connectedAppId = nil
            connectedFlag.withLock { $0 = false }
        }
    }

    private let socketBridge = SocketBridge()
    private var lastKey: String?
    private var lastExpectedStartMs: Int64 = 0

    public var isConnected: Bool {
        socketBridge.isConnected
    }

    public func checkLocalDiscordAvailable(applicationId: String = DiscordIPCClient.defaultApplicationId) async -> Bool {
        guard let resolved = DiscordAppConfig.resolvedApplicationId(userOverride: applicationId) else {
            return false
        }
        if socketBridge.isConnected { return true }
        return await connect(applicationId: resolved)
    }

    @discardableResult
    public func connect(applicationId: String = DiscordIPCClient.defaultApplicationId) async -> Bool {
        guard let resolved = DiscordAppConfig.resolvedApplicationId(userOverride: applicationId) else {
            return false
        }
        return await socketBridge.connect(applicationId: resolved)
    }

    public func disconnect() async {
        await socketBridge.disconnect()
        lastKey = nil
        lastExpectedStartMs = 0
    }

    public func updatePresence(
        track: Track?,
        isPlaying: Bool,
        position: TimeInterval,
        duration: TimeInterval,
        enabled: Bool,
        applicationId: String,
        statusDisplay: DiscordStatusDisplay = .artist,
        showWhenPaused: Bool = true
    ) async {
        guard enabled, let track, (isPlaying || showWhenPaused) else {
            await clearPresence()
            return
        }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let startMs = nowMs - Int64(max(0, position) * 1000.0)
        let key = "\(track.id)|\(Int(duration))|\(isPlaying ? 1 : 0)|\(statusDisplay.rawValue)"
        if key == lastKey, socketBridge.isConnected {
            if !isPlaying || abs(startMs - lastExpectedStartMs) <= 3000 {
                return
            }
        }
        guard let appId = DiscordAppConfig.resolvedApplicationId(userOverride: applicationId) else {
            await clearPresence()
            return
        }

        let remainingMs = Int64(max(0, duration - position) * 1000.0)
        let endMs = nowMs + remainingMs

        let payloadDict: [String: Any] = [
            "cmd": "SET_ACTIVITY",
            "args": [
                "pid": ProcessInfo.processInfo.processIdentifier,
                "activity": Self.buildActivityDictionary(
                    track: track,
                    isPlaying: isPlaying,
                    startMs: startMs,
                    endMs: duration > 0 ? endMs : nil,
                    statusDisplay: statusDisplay
                )
            ],
            "nonce": UUID().uuidString
        ]

        guard let jsonData = try? JSONSerialization.data(withJSONObject: payloadDict) else {
            return
        }
        if await socketBridge.sendFrame(applicationId: appId, payloadData: jsonData) {
            lastKey = key
            lastExpectedStartMs = startMs
        } else {
            lastKey = nil
            lastExpectedStartMs = 0
        }
    }

    public func clearPresence() async {
        guard socketBridge.isConnected else {
            lastKey = nil
            lastExpectedStartMs = 0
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
        if let jsonData = try? JSONSerialization.data(withJSONObject: payloadDict) {
            await socketBridge.sendClearFrame(payloadData: jsonData)
        }
        lastKey = nil
        lastExpectedStartMs = 0
    }

    // MARK: - Framing & Helpers

    public nonisolated static func encodeFrame(opcode: UInt32, payload: String) -> Data {
        encodeFrame(opcode: opcode, body: Data(payload.utf8))
    }

    private nonisolated static func encodeFrame(opcode: UInt32, body: Data) -> Data {
        var data = Data(capacity: 8 + body.count)
        var opLE = opcode.littleEndian
        var lenLE = UInt32(body.count).littleEndian
        withUnsafeBytes(of: &opLE) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &lenLE) { data.append(contentsOf: $0) }
        data.append(body)
        return data
    }

    public nonisolated static func decodeFrameHeader(_ data: Data) -> (opcode: UInt32, length: UInt32)? {
        guard data.count >= 8 else { return nil }
        return data.withUnsafeBytes { raw in
            guard raw.count >= 8 else { return nil }
            let op = raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self).littleEndian
            let len = raw.loadUnaligned(fromByteOffset: 4, as: UInt32.self).littleEndian
            return (op, len)
        }
    }

    public nonisolated static func buildActivityDictionary(
        track: Track,
        isPlaying: Bool = true,
        startMs: Int64,
        endMs: Int64?,
        statusDisplay: DiscordStatusDisplay = .artist
    ) -> [String: Any] {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let encodedId = track.id.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        let trackURL = (track.isLocalFile || track.isSubsonicTrack || encodedId.isEmpty)
            ? nil
            : "https://music.youtube.com/watch?v=\(encodedId)"
        let safeArtwork = track.highResArtworkURL.flatMap { url -> String? in
            url.scheme?.lowercased() == "https" ? url.absoluteString : nil
        }
        let safeLargeImage = track.isSubsonicTrack
            ? DiscordAppConfig.appIconURL
            : (safeArtwork ?? DiscordAppConfig.appIconURL)

        var assets: [String: Any] = [
            "large_image": safeLargeImage,
            "small_image": DiscordAppConfig.appIconURL,
            "small_text": isPlaying ? "KresMusic" : "Paused on KresMusic"
        ]
        if let albumName = track.album?.name,
           !albumName.isEmpty,
           albumName.caseInsensitiveCompare(track.title) != .orderedSame {
            assets["large_text"] = albumName
        }
        if let trackURL {
            assets["large_url"] = trackURL
        }

        var activity: [String: Any] = [
            "type": 2, // Listening
            "status_display_type": statusDisplay.rawValue,
            "details": track.title,
            "state": isPlaying ? "by \(track.artistDisplay)" : "Paused · \(track.artistDisplay)",
            "assets": assets
        ]
        if isPlaying {
            var timestamps: [String: Any] = ["start": startMs]
            if let endMs { timestamps["end"] = endMs }
            activity["timestamps"] = timestamps
        }
        if let trackURL {
            activity["details_url"] = trackURL
            activity["buttons"] = [
                [
                    "label": "Listen on YouTube Music",
                    "url": trackURL
                ],
                [
                    "label": "Get KresMusic",
                    "url": DiscordAppConfig.downloadURL
                ]
            ]
        } else {
            activity["buttons"] = [
                [
                    "label": "Get KresMusic",
                    "url": DiscordAppConfig.downloadURL
                ]
            ]
        }
        return activity
    }

    private nonisolated static func candidateSocketPaths() -> [String] {
        var seenRoots = Set<String>()
        var roots: [String] = []
        for raw in [ProcessInfo.processInfo.environment["TMPDIR"], "/tmp"].compactMap({ $0 }) {
            let normalized = "/" + raw.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if seenRoots.insert(normalized).inserted {
                roots.append(normalized)
            }
        }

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

    private nonisolated static func openUnixSocket(path: String) -> Int32? {
        var st = stat()
        guard lstat(path, &st) == 0,
              (st.st_mode & S_IFMT) == S_IFSOCK,
              st.st_uid == getuid() else {
            return nil
        }

        let sock = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard sock >= 0 else { return nil }

        // Prevent SIGPIPE from terminating the app if Discord closes or restarts mid-write.
        var noSigPipe: Int32 = 1
        setsockopt(sock, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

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

    private nonisolated static func writeAll(fd: Int32, data: Data) -> Bool {
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return false }
            var offset = 0
            while offset < data.count {
                let written = Darwin.write(fd, base.advanced(by: offset), data.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                if written == 0 { return false }
                offset += written
            }
            return true
        }
    }

    private nonisolated static func readExact(fd: Int32, count: Int) -> Data? {
        guard count > 0 else { return Data() }
        var buffer = Data(count: count)
        let ok = buffer.withUnsafeMutableBytes { rawBuf -> Bool in
            guard let base = rawBuf.baseAddress else { return false }
            var offset = 0
            while offset < count {
                let n = Darwin.read(fd, base.advanced(by: offset), count - offset)
                if n < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                if n == 0 { return false }
                offset += n
            }
            return true
        }
        return ok ? buffer : nil
    }

    private nonisolated static func readFrame(fd: Int32) -> (UInt32, String)? {
        guard let header = readExact(fd: fd, count: 8),
              let (op, len) = decodeFrameHeader(header),
              len > 0,
              len < 1_048_576,
              let body = readExact(fd: fd, count: Int(len)),
              let str = String(data: body, encoding: .utf8) else {
            return nil
        }
        return (op, str)
    }
}
