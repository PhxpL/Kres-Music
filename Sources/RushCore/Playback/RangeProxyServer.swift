import Foundation
import Network

public actor RangeProxyServer {
    public static let shared = RangeProxyServer()

    private struct RegisteredStream {
        let asset: StreamAsset
        var totalLength: Int64?
        var contentType: String
    }

    private static let headerTerminator = Data("\r\n\r\n".utf8)
    private static let maxHeaderBytes = 32_768
    private static let headerTimeoutSeconds: TimeInterval = 5

    private let windowSize: Int64 = 512 * 1024

    private var listener: NWListener?
    private var port: UInt16?
    private var startTask: Task<UInt16, Error>?
    private var streams: [String: RegisteredStream] = [:]
    private var streamOrder: [String] = []
    private let chunkCache = RangeProxyChunkLRUCache()

    private var inFlightWindows: [RangeProxyChunkKey: Task<(data: Data, totalLength: Int64), Error>] = [:]

    private let listenerQueue = DispatchQueue(label: "com.rush.rangeproxy", qos: .userInitiated)
    private let connectionQueue = DispatchQueue(label: "com.rush.rangeproxy.conn", qos: .userInitiated)

    private let urlSession = ProxiedSession(configuration: {
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 6
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        return config
    })

    public func ensureStarted() async throws -> UInt16 {
        if let port, listener != nil {
            return port
        }
        if let existing = startTask {
            return try await existing.value
        }

        let queue = self.listenerQueue
        let task = Task<UInt16, Error> { [weak self] in
            guard let self else {
                throw CancellationError()
            }
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
            let newListener = try NWListener(using: params)
            let resolvedPort = try await self.awaitListenerReady(newListener, queue: queue)
            await self.installListener(newListener, port: resolvedPort)
            return resolvedPort
        }

        startTask = task
        defer { startTask = nil }
        return try await task.value
    }

    private nonisolated func awaitListenerReady(_ newListener: NWListener, queue: DispatchQueue) async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            final class Box: @unchecked Sendable {
                var resumed = false
                let lock = NSLock()
                func claim() -> Bool {
                    lock.lock()
                    defer { lock.unlock() }
                    guard !resumed else { return false }
                    resumed = true
                    return true
                }
            }
            let box = Box()
            let listenerId = ObjectIdentifier(newListener)
            newListener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    if let resolvedPort = newListener.port?.rawValue, box.claim() {
                        continuation.resume(returning: resolvedPort)
                    }
                case .failed(let error):
                    if box.claim() {
                        newListener.cancel()
                        continuation.resume(throwing: error)
                    } else {
                        Task { await self?.handleListenerTerminated(listenerId) }
                    }
                case .cancelled:
                    if box.claim() {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        Task { await self?.handleListenerTerminated(listenerId) }
                    }
                default:
                    break
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                self?.startConnection(connection)
            }
            newListener.start(queue: queue)
        }
    }

    private func installListener(_ newListener: NWListener, port: UInt16) {
        self.listener = newListener
        self.port = port
    }

    private func handleListenerTerminated(_ deadListenerId: ObjectIdentifier) {
        if let listener, ObjectIdentifier(listener) == deadListenerId {
            self.listener = nil
            self.port = nil
        }
    }

    /// Forgets registered streams and cached audio; their URLs are tied to the previous network route.
    public func reset() {
        for task in inFlightWindows.values {
            task.cancel()
        }
        inFlightWindows.removeAll()
        streams.removeAll()
        streamOrder.removeAll()
        chunkCache.removeAll()
    }

    public func proxiedURL(for asset: StreamAsset) async -> URL {
        if asset.isHLS || asset.url.isFileURL {
            return asset.url
        }
        do {
            let port = try await ensureStarted()
            let streamId = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let contentType = RangeProxyHTTP.sanitizedContentType(for: asset.mimeType)
            streams[streamId] = RegisteredStream(
                asset: asset,
                totalLength: nil,
                contentType: contentType
            )
            streamOrder.append(streamId)
            while streamOrder.count > 16 {
                let evictedId = streamOrder.removeFirst()
                streams.removeValue(forKey: evictedId)
                evictChunks(forStreamId: evictedId)
            }
            return URL(string: "http://127.0.0.1:\(port)/stream/\(streamId).m4a") ?? asset.url
        } catch {
            return asset.url
        }
    }

    private nonisolated func startConnection(_ connection: NWConnection) {
        connection.start(queue: connectionQueue)
        receiveHTTPRequest(on: connection, buffer: Data())
    }

    private nonisolated func receiveHTTPRequest(on connection: NWConnection, buffer: Data, deadline: Task<Void, Never>? = nil) {
        let headerDeadline = deadline ?? Task { [weak connection] in
            do {
                try await Task.sleep(for: .seconds(Self.headerTimeoutSeconds))
            } catch {
                return
            }
            connection?.cancel()
        }
        if dispatchBufferedRequest(buffer, deadline: headerDeadline, on: connection) {
            return
        }

        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else {
                headerDeadline.cancel()
                connection.cancel()
                return
            }
            var nextBuffer = buffer
            if let data { nextBuffer.append(data) }
            if self.dispatchBufferedRequest(nextBuffer, deadline: headerDeadline, on: connection) {
                return
            }
            if isComplete || error != nil || nextBuffer.count > Self.maxHeaderBytes {
                headerDeadline.cancel()
                connection.cancel()
                return
            }
            self.receiveHTTPRequest(on: connection, buffer: nextBuffer, deadline: headerDeadline)
        }
    }

    private nonisolated func dispatchBufferedRequest(
        _ buffer: Data,
        deadline: Task<Void, Never>,
        on connection: NWConnection
    ) -> Bool {
        guard let headerEnd = buffer.range(of: Self.headerTerminator) else { return false }
        deadline.cancel()
        let headerData = buffer[..<headerEnd.lowerBound]
        let leftover = headerEnd.upperBound < buffer.endIndex ? Data(buffer[headerEnd.upperBound...]) : Data()
        let headerString = String(data: headerData, encoding: .utf8) ?? ""
        Task {
            await self.processHTTPRequest(headerString, leftover: leftover, on: connection)
        }
        return true
    }

    private func processHTTPRequest(_ raw: String, leftover: Data, on connection: NWConnection) async {
        guard let request = RangeProxyHTTP.parseRequest(raw) else {
            connection.cancel()
            return
        }
        guard let registered = validateRequest(request, on: connection) else {
            return
        }
        await serveValidatedRequest(request, stream: registered, leftover: leftover, on: connection)
    }

    private func validateRequest(_ request: RangeProxyHTTP.ParsedRequest, on connection: NWConnection) -> RegisteredStream? {
        guard Self.isTrustedLocalRequest(host: request.hostHeader, origin: request.originHeader) else {
            sendError(status: "403 Forbidden", on: connection)
            return nil
        }
        guard request.method == "GET" || request.method == "HEAD" else {
            sendError(status: "405 Method Not Allowed", extraHeaders: ["Allow": "GET, HEAD"], on: connection)
            return nil
        }
        guard request.isValidStreamPath, let registered = streams[request.streamId] else {
            sendError(status: "404 Not Found", on: connection)
            return nil
        }
        return registered
    }

    private func serveValidatedRequest(
        _ request: RangeProxyHTTP.ParsedRequest,
        stream registered: RegisteredStream,
        leftover: Data,
        on connection: NWConnection
    ) async {
        let keepAlive = request.keepAlive
        do {
            let totalLength = try await resolveTotalLength(streamId: request.streamId, registered: registered)
            var headers = RangeProxyHTTP.baseHeaders(contentType: registered.contentType, keepAlive: keepAlive)

            if request.method == "HEAD" {
                headers["Content-Length"] = "\(totalLength)"
                let message = RangeProxyHTTP.ResponseMessage(
                    status: "200 OK",
                    headers: headers,
                    keepAlive: keepAlive,
                    leftover: leftover
                )
                sendResponse(message, on: connection)
                return
            }

            guard let byteRange = RangeProxyHTTP.resolveByteRange(header: request.rangeHeader, totalLength: totalLength) else {
                sendRangeNotSatisfiable(totalLength: totalLength, keepAlive: keepAlive, leftover: leftover, on: connection)
                return
            }

            // Fetched before the headers go out, so a refused stream still gets an honest answer.
            _ = try await fetchWindow(
                streamId: request.streamId,
                asset: registered.asset,
                windowIndex: byteRange.start / windowSize,
                triggerReadAhead: true
            )
            headers["Content-Length"] = "\(byteRange.end - byteRange.start + 1)"
            if request.rangeHeader != nil {
                headers["Content-Range"] = "bytes \(byteRange.start)-\(byteRange.end)/\(totalLength)"
            }
            let plan = RangeProxyHTTP.StreamPlan(
                status: request.rangeHeader == nil ? "200 OK" : "206 Partial Content",
                streamId: request.streamId,
                asset: registered.asset,
                start: byteRange.start,
                end: byteRange.end,
                headers: headers,
                keepAlive: keepAlive,
                leftover: leftover
            )
            await sendStream(plan, on: connection)
        } catch {
            sendError(status: "502 Bad Gateway", on: connection)
        }
    }

    private func resolveTotalLength(streamId: String, registered: RegisteredStream) async throws -> Int64 {
        if let known = registered.totalLength {
            return known
        }
        let probe = try await fetchWindow(
            streamId: streamId,
            asset: registered.asset,
            windowIndex: 0,
            triggerReadAhead: true
        )
        streams[streamId]?.totalLength = probe.totalLength
        return probe.totalLength
    }

    private func sendError(status: String, extraHeaders: [String: String] = [:], on connection: NWConnection) {
        var headers = extraHeaders
        headers["Content-Length"] = "0"
        headers["Connection"] = "close"
        sendResponse(RangeProxyHTTP.ResponseMessage(status: status, headers: headers), on: connection)
    }

    private func sendRangeNotSatisfiable(totalLength: Int64, keepAlive: Bool, leftover: Data, on connection: NWConnection) {
        let message = RangeProxyHTTP.ResponseMessage(
            status: "416 Range Not Satisfiable",
            headers: [
                "Content-Range": "bytes */\(totalLength)",
                "Content-Length": "0",
                "Connection": keepAlive ? "keep-alive" : "close"
            ],
            keepAlive: keepAlive,
            leftover: leftover
        )
        sendResponse(message, on: connection)
    }

    /// Sends exactly the bytes promised in the headers, one window at a time. AVPlayer gives up on a
    /// song when an answer is shorter than what it asked for.
    private func sendStream(_ plan: RangeProxyHTTP.StreamPlan, on connection: NWConnection) async {
        let headerData = RangeProxyHTTP.encodeResponseHeaders(status: plan.status, headers: plan.headers)
        guard await Self.sendData(headerData, isComplete: false, on: connection) else {
            connection.cancel()
            return
        }

        var cursor = plan.start
        while cursor <= plan.end {
            let windowIndex = cursor / windowSize
            let windowStart = windowIndex * windowSize
            do {
                let fetched = try await fetchWindow(
                    streamId: plan.streamId,
                    asset: plan.asset,
                    windowIndex: windowIndex,
                    triggerReadAhead: true
                )
                let offsetInWindow = Int(cursor - windowStart)
                guard offsetInWindow < fetched.data.count else { break }
                let remaining = Int(min(plan.end - cursor + 1, Int64(fetched.data.count - offsetInWindow)))
                guard remaining > 0 else { break }
                let slice = fetched.data[offsetInWindow..<(offsetInWindow + remaining)]
                cursor += Int64(remaining)
                let isLast = cursor > plan.end
                guard await Self.sendData(slice, isComplete: isLast && !plan.keepAlive, on: connection) else {
                    connection.cancel()
                    return
                }
            } catch {
                connection.cancel()
                return
            }
        }

        if plan.keepAlive && cursor > plan.end {
            receiveHTTPRequest(on: connection, buffer: plan.leftover)
        } else {
            connection.cancel()
        }
    }

    private nonisolated static func sendData(_ data: Data, isComplete: Bool, on connection: NWConnection) async -> Bool {
        await withCheckedContinuation { continuation in
            connection.send(content: data, contentContext: .defaultMessage, isComplete: isComplete, completion: .contentProcessed { error in
                continuation.resume(returning: error == nil)
            })
        }
    }

    private func fetchWindow(
        streamId: String,
        asset: StreamAsset,
        windowIndex: Int64,
        triggerReadAhead: Bool
    ) async throws -> (data: Data, totalLength: Int64) {
        let key = RangeProxyChunkKey(streamId: streamId, windowIndex: windowIndex)
        if let cachedData = chunkCache.data(for: key), let total = streams[streamId]?.totalLength {
            if triggerReadAhead {
                scheduleReadAhead(streamId: streamId, asset: asset, nextWindowIndex: windowIndex + 1, totalLength: total)
            }
            return (cachedData, total)
        }

        if let existingTask = inFlightWindows[key] {
            let result = try await existingTask.value
            if triggerReadAhead {
                scheduleReadAhead(
                    streamId: streamId,
                    asset: asset,
                    nextWindowIndex: windowIndex + 1,
                    totalLength: result.totalLength
                )
            }
            return result
        }

        let start = windowIndex * windowSize
        let bounds = RangeProxyHTTP.WindowBounds(
            start: start,
            end: start + windowSize - 1,
            knownTotal: streams[streamId]?.totalLength,
            maxUnrangedBodyBytes: RangeProxyHTTP.maxUnrangedBodyBytes
        )
        let session = self.urlSession
        let task = Task<(data: Data, totalLength: Int64), Error> {
            let request = RangeProxyHTTP.makeWindowRequest(asset: asset, start: bounds.start, end: bounds.end)
            let (data, response) = try await session.data(for: request)
            return try RangeProxyHTTP.parseWindowResponse(data: data, response: response, bounds: bounds)
        }

        inFlightWindows[key] = task
        defer { inFlightWindows.removeValue(forKey: key) }

        let result = try await task.value
        if streams[streamId] != nil {
            streams[streamId]?.totalLength = result.totalLength
            chunkCache.store(result.data, for: key)
            if triggerReadAhead {
                scheduleReadAhead(
                    streamId: streamId,
                    asset: asset,
                    nextWindowIndex: windowIndex + 1,
                    totalLength: result.totalLength
                )
            }
        }
        return result
    }

    private func scheduleReadAhead(
        streamId: String,
        asset: StreamAsset,
        nextWindowIndex: Int64,
        totalLength: Int64
    ) {
        guard streams[streamId] != nil,
              nextWindowIndex * windowSize < totalLength else {
            return
        }
        let nextKey = RangeProxyChunkKey(streamId: streamId, windowIndex: nextWindowIndex)
        guard !chunkCache.contains(nextKey), inFlightWindows[nextKey] == nil else {
            return
        }
        Task(priority: .utility) {
            _ = try? await self.fetchWindow(
                streamId: streamId,
                asset: asset,
                windowIndex: nextWindowIndex,
                triggerReadAhead: false
            )
        }
    }

    private func evictChunks(forStreamId streamId: String) {
        let inFlightToCancel = inFlightWindows.keys.filter { $0.streamId == streamId }
        for key in inFlightToCancel {
            inFlightWindows.removeValue(forKey: key)?.cancel()
        }
        chunkCache.evict(streamId: streamId)
    }

    // MARK: - Zero-Copy HTTP Response Transmission

    private nonisolated func sendResponse(_ message: RangeProxyHTTP.ResponseMessage, on connection: NWConnection) {
        let headerData = RangeProxyHTTP.encodeResponseHeaders(status: message.status, headers: message.headers)

        let completion: NWConnection.SendCompletion = .contentProcessed { [weak self] error in
            guard let self else {
                connection.cancel()
                return
            }
            if error == nil && message.keepAlive {
                self.receiveHTTPRequest(on: connection, buffer: message.leftover)
            } else {
                connection.cancel()
            }
        }

        if message.slices.isEmpty {
            connection.send(
                content: headerData,
                contentContext: .defaultMessage,
                isComplete: !message.keepAlive,
                completion: completion
            )
            return
        }

        connection.batch {
            connection.send(content: headerData, contentContext: .defaultMessage, isComplete: false, completion: .idempotent)
            let lastIndex = message.slices.count - 1
            for (index, slice) in message.slices.enumerated() {
                let isLast = index == lastIndex
                connection.send(
                    content: slice,
                    contentContext: .defaultMessage,
                    isComplete: isLast && !message.keepAlive,
                    completion: isLast ? completion : .idempotent
                )
            }
        }
    }

    nonisolated static func isTrustedLocalRequest(host: String?, origin: String?) -> Bool {
        RangeProxyHTTP.isTrustedLocalRequest(host: host, origin: origin)
    }
}
