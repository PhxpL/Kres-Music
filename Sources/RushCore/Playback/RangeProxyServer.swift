import Foundation
import Network

public actor RangeProxyServer {
    public static let shared = RangeProxyServer()

    private struct RegisteredStream {
        let asset: StreamAsset
        var totalLength: Int64?
        var contentType: String
    }

    private struct ChunkKey: Hashable, Sendable {
        let streamId: String
        let windowIndex: Int64
    }

    private final class CacheEntry {
        let key: ChunkKey
        let data: Data
        var prev: ChunkKey?
        var next: ChunkKey?

        init(key: ChunkKey, data: Data) {
            self.key = key
            self.data = data
        }
    }

    private static let headerTerminator = Data("\r\n\r\n".utf8)
    private static let maxHeaderBytes = 32_768

    private let windowSize: Int64 = 512 * 1024
    private let maxCachedChunks = 128
    private let maxCachedBytes = 64 * 1024 * 1024 // 64 MB LRU cache

    private var listener: NWListener?
    private var port: UInt16?
    private var startTask: Task<UInt16, Error>?
    private var streams: [String: RegisteredStream] = [:]
    private var streamOrder: [String] = []

    private var chunkCache: [ChunkKey: CacheEntry] = [:]
    private var headKey: ChunkKey? // MRU
    private var tailKey: ChunkKey? // LRU
    private var totalCachedBytes: Int = 0

    private var inFlightWindows: [ChunkKey: Task<(data: Data, totalLength: Int64), Error>] = [:]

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
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
            let newListener = try NWListener(using: params)
            let resolvedPort: UInt16 = try await withCheckedThrowingContinuation { continuation in
                final class Box: @unchecked Sendable {
                    var resumed = false
                    let lock = NSLock()
                }
                let box = Box()
                let listenerId = ObjectIdentifier(newListener)
                newListener.stateUpdateHandler = { [weak self] state in
                    box.lock.lock()
                    let alreadyResumed = box.resumed
                    switch state {
                    case .ready:
                        if !alreadyResumed, let p = newListener.port?.rawValue {
                            box.resumed = true
                            box.lock.unlock()
                            continuation.resume(returning: p)
                            return
                        }
                        box.lock.unlock()
                    case .failed(let error):
                        if !alreadyResumed {
                            box.resumed = true
                            box.lock.unlock()
                            newListener.cancel()
                            continuation.resume(throwing: error)
                        } else {
                            box.lock.unlock()
                            Task { await self?.handleListenerTerminated(listenerId) }
                        }
                    case .cancelled:
                        if !alreadyResumed {
                            box.resumed = true
                            box.lock.unlock()
                            continuation.resume(throwing: CancellationError())
                        } else {
                            box.lock.unlock()
                            Task { await self?.handleListenerTerminated(listenerId) }
                        }
                    default:
                        box.lock.unlock()
                    }
                }
                newListener.newConnectionHandler = { [weak self] connection in
                    self?.startConnection(connection)
                }
                newListener.start(queue: queue)
            }
            guard let self else {
                newListener.cancel()
                throw CancellationError()
            }
            await self.installListener(newListener, port: resolvedPort)
            return resolvedPort
        }

        startTask = task
        do {
            let resolvedPort = try await task.value
            startTask = nil
            return resolvedPort
        } catch {
            startTask = nil
            throw error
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
        headKey = nil
        tailKey = nil
        totalCachedBytes = 0
    }

    public func proxiedURL(for asset: StreamAsset) async -> URL {
        if asset.isHLS {
            return asset.url
        }
        do {
            let port = try await ensureStarted()
            let streamId = UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let rawMime = asset.mimeType.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespacesAndNewlines)
            let contentType = (rawMime.flatMap { $0.isEmpty ? nil : $0 }) ?? "audio/mp4"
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

    private nonisolated func receiveHTTPRequest(on connection: NWConnection, buffer: Data) {
        if let headerEnd = buffer.range(of: Self.headerTerminator) {
            let headerData = buffer[..<headerEnd.lowerBound]
            let leftover = headerEnd.upperBound < buffer.endIndex ? Data(buffer[headerEnd.upperBound...]) : Data()
            let headerString = String(data: headerData, encoding: .utf8) ?? ""
            Task {
                await self.processHTTPRequest(headerString, leftover: leftover, on: connection)
            }
            return
        }

        connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var nextBuffer = buffer
            if let data { nextBuffer.append(data) }
            if let headerEnd = nextBuffer.range(of: Self.headerTerminator) {
                let headerData = nextBuffer[..<headerEnd.lowerBound]
                let leftover = headerEnd.upperBound < nextBuffer.endIndex ? Data(nextBuffer[headerEnd.upperBound...]) : Data()
                let headerString = String(data: headerData, encoding: .utf8) ?? ""
                Task {
                    await self.processHTTPRequest(headerString, leftover: leftover, on: connection)
                }
                return
            }
            if isComplete || error != nil || nextBuffer.count > Self.maxHeaderBytes {
                connection.cancel()
                return
            }
            self.receiveHTTPRequest(on: connection, buffer: nextBuffer)
        }
    }

    private enum ParsedRange: Sendable {
        case open(start: Int64)
        case bounded(start: Int64, end: Int64)
        case suffix(length: Int64)
        case invalid
    }

    private func processHTTPRequest(_ raw: String, leftover: Data, on connection: NWConnection) async {
        let lines = raw.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            connection.cancel()
            return
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            connection.cancel()
            return
        }
        let method = String(parts[0]).uppercased()
        let rawPath = String(parts[1])
        let pathOnly = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawPath
        let httpVersion = parts.count >= 3 ? String(parts[2]).uppercased() : "HTTP/1.1"
        let streamId = pathOnly
            .replacingOccurrences(of: "/stream/", with: "")
            .replacingOccurrences(of: ".m4a", with: "")

        var rangeHeader: String?
        var connectionHeader: String?
        for line in lines.dropFirst() {
            let lower = line.lowercased()
            if lower.hasPrefix("range:") {
                rangeHeader = line.dropFirst("range:".count).trimmingCharacters(in: .whitespaces)
            } else if lower.hasPrefix("connection:") {
                connectionHeader = line.dropFirst("connection:".count).trimmingCharacters(in: .whitespaces).lowercased()
            }
        }

        let keepAlive: Bool
        if let connectionHeader {
            keepAlive = connectionHeader.contains("keep-alive")
        } else {
            keepAlive = httpVersion != "HTTP/1.0"
        }

        guard let registered = streams[streamId] else {
            sendResponse(
                status: "404 Not Found",
                headers: ["Content-Length": "0", "Connection": "close"],
                slices: [],
                keepAlive: false,
                leftover: Data(),
                on: connection
            )
            return
        }

        do {
            let totalLength: Int64
            if let known = registered.totalLength {
                totalLength = known
            } else {
                let probe = try await fetchWindow(
                    streamId: streamId,
                    asset: registered.asset,
                    windowIndex: 0,
                    triggerReadAhead: true
                )
                totalLength = probe.totalLength
                streams[streamId]?.totalLength = totalLength
            }

            var headers: [String: String] = [
                "Content-Type": registered.contentType,
                "Accept-Ranges": "bytes",
                "Connection": keepAlive ? "keep-alive" : "close"
            ]
            if keepAlive {
                headers["Keep-Alive"] = "timeout=30, max=200"
            }

            if method == "HEAD" {
                headers["Content-Length"] = "\(totalLength)"
                sendResponse(
                    status: "200 OK",
                    headers: headers,
                    slices: [],
                    keepAlive: keepAlive,
                    leftover: leftover,
                    on: connection
                )
                return
            }

            // Full non-range GET: stream full content sequentially in bounded windows instead of truncating at 512 KB
            if rangeHeader == nil {
                guard totalLength > 0 else {
                    headers["Content-Length"] = "0"
                    sendResponse(
                        status: "200 OK",
                        headers: headers,
                        slices: [],
                        keepAlive: keepAlive,
                        leftover: leftover,
                        on: connection
                    )
                    return
                }
                headers["Content-Length"] = "\(totalLength)"
                await sendFullStream(
                    streamId: streamId,
                    asset: registered.asset,
                    totalLength: totalLength,
                    headers: headers,
                    keepAlive: keepAlive,
                    leftover: leftover,
                    on: connection
                )
                return
            }

            let parsedRange = Self.parseRangeHeader(rangeHeader)
            let start: Int64
            let clampedEnd: Int64
            switch parsedRange {
            case .open(let s):
                start = s
                clampedEnd = min(totalLength - 1, start + windowSize - 1)
            case .bounded(let s, let e):
                start = s
                clampedEnd = min(totalLength - 1, e)
            case .suffix(let len):
                guard len > 0, totalLength > 0 else {
                    sendRangeNotSatisfiable(totalLength: totalLength, keepAlive: keepAlive, leftover: leftover, on: connection)
                    return
                }
                start = max(0, totalLength - len)
                clampedEnd = totalLength - 1
            case .invalid:
                sendRangeNotSatisfiable(totalLength: totalLength, keepAlive: keepAlive, leftover: leftover, on: connection)
                return
            }

            if totalLength <= 0 || start < 0 || start >= totalLength || clampedEnd < start {
                sendRangeNotSatisfiable(totalLength: totalLength, keepAlive: keepAlive, leftover: leftover, on: connection)
                return
            }

            let slices = try await readSlices(streamId: streamId, asset: registered.asset, start: start, end: clampedEnd)
            let totalBytes = slices.reduce(0) { $0 + $1.count }
            guard totalBytes > 0 else {
                sendRangeNotSatisfiable(totalLength: totalLength, keepAlive: keepAlive, leftover: leftover, on: connection)
                return
            }
            let actualEnd = start + Int64(totalBytes) - 1
            headers["Content-Length"] = "\(totalBytes)"
            headers["Content-Range"] = "bytes \(start)-\(actualEnd)/\(totalLength)"
            sendResponse(
                status: "206 Partial Content",
                headers: headers,
                slices: slices,
                keepAlive: keepAlive,
                leftover: leftover,
                on: connection
            )
        } catch {
            sendResponse(
                status: "502 Bad Gateway",
                headers: ["Content-Length": "0", "Connection": "close"],
                slices: [],
                keepAlive: false,
                leftover: Data(),
                on: connection
            )
        }
    }

    private func sendRangeNotSatisfiable(totalLength: Int64, keepAlive: Bool, leftover: Data, on connection: NWConnection) {
        sendResponse(
            status: "416 Range Not Satisfiable",
            headers: [
                "Content-Range": "bytes */\(totalLength)",
                "Content-Length": "0",
                "Connection": keepAlive ? "keep-alive" : "close"
            ],
            slices: [],
            keepAlive: keepAlive,
            leftover: leftover,
            on: connection
        )
    }

    private func sendFullStream(
        streamId: String,
        asset: StreamAsset,
        totalLength: Int64,
        headers: [String: String],
        keepAlive: Bool,
        leftover: Data,
        on connection: NWConnection
    ) async {
        let headerData = Self.encodeResponseHeaders(status: "200 OK", headers: headers)
        guard await Self.sendData(headerData, isComplete: false, on: connection) else {
            connection.cancel()
            return
        }

        var cursor: Int64 = 0
        while cursor < totalLength {
            let windowIndex = cursor / windowSize
            let windowStart = windowIndex * windowSize
            do {
                let fetched = try await fetchWindow(
                    streamId: streamId,
                    asset: asset,
                    windowIndex: windowIndex,
                    triggerReadAhead: true
                )
                let offsetInWindow = Int(cursor - windowStart)
                guard offsetInWindow < fetched.data.count else { break }
                let remaining = Int(min(totalLength - cursor, Int64(fetched.data.count - offsetInWindow)))
                guard remaining > 0 else { break }
                let slice = fetched.data[offsetInWindow..<(offsetInWindow + remaining)]
                cursor += Int64(remaining)
                let isLast = cursor >= totalLength
                guard await Self.sendData(slice, isComplete: isLast && !keepAlive, on: connection) else {
                    connection.cancel()
                    return
                }
            } catch {
                connection.cancel()
                return
            }
        }

        if keepAlive && cursor >= totalLength {
            receiveHTTPRequest(on: connection, buffer: leftover)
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

    private func readSlices(streamId: String, asset: StreamAsset, start: Int64, end: Int64) async throws -> [Data] {
        var slices: [Data] = []
        var cursor = start
        // Cap single HTTP response at 2 MB so AVFoundation streams smoothly without stalling
        let cappedEnd = min(end, start + 2 * 1024 * 1024 - 1)
        var lastWindowIndex: Int64 = -1
        var knownTotal: Int64?

        while cursor <= cappedEnd {
            let windowIndex = cursor / windowSize
            let windowStart = windowIndex * windowSize
            let fetched = try await fetchWindow(
                streamId: streamId,
                asset: asset,
                windowIndex: windowIndex,
                triggerReadAhead: false
            )
            lastWindowIndex = windowIndex
            knownTotal = fetched.totalLength
            let offsetInWindow = Int(cursor - windowStart)
            guard offsetInWindow < fetched.data.count else { break }
            let remainingWanted = Int(cappedEnd - cursor) + 1
            let sliceCount = min(remainingWanted, fetched.data.count - offsetInWindow)
            // Zero-copy slice into cached window Data
            slices.append(fetched.data[offsetInWindow..<(offsetInWindow + sliceCount)])
            cursor += Int64(sliceCount)
            if fetched.data.count < Int(windowSize) { break }
        }

        if lastWindowIndex >= 0, let knownTotal {
            scheduleReadAhead(
                streamId: streamId,
                asset: asset,
                nextWindowIndex: lastWindowIndex + 1,
                totalLength: knownTotal
            )
        }
        return slices
    }

    private func fetchWindow(
        streamId: String,
        asset: StreamAsset,
        windowIndex: Int64,
        triggerReadAhead: Bool
    ) async throws -> (data: Data, totalLength: Int64) {
        let key = ChunkKey(streamId: streamId, windowIndex: windowIndex)
        if let entry = chunkCache[key], let total = streams[streamId]?.totalLength {
            touchChunk(key)
            if triggerReadAhead {
                scheduleReadAhead(streamId: streamId, asset: asset, nextWindowIndex: windowIndex + 1, totalLength: total)
            }
            return (entry.data, total)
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
        let end = start + windowSize - 1
        let session = self.urlSession
        let knownTotal = streams[streamId]?.totalLength

        let task = Task<(data: Data, totalLength: Int64), Error> {
            var req = URLRequest(url: asset.url)
            req.httpMethod = "GET"
            req.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
            for (k, v) in asset.mediaHeaders {
                req.setValue(v, forHTTPHeaderField: k)
            }

            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...206).contains(http.statusCode) else {
                throw InnerTubeError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1, "Range fetch failed")
            }

            var totalLength: Int64 = knownTotal ?? Int64(data.count)
            var windowData = data
            if let contentRange = http.value(forHTTPHeaderField: "Content-Range"),
               let slashIdx = contentRange.lastIndex(of: "/"),
               let parsedTotal = Int64(contentRange[contentRange.index(after: slashIdx)...]) {
                totalLength = parsedTotal
            } else if http.statusCode == 200 {
                if let cl = http.value(forHTTPHeaderField: "Content-Length"),
                   let parsedCL = Int64(cl) {
                    totalLength = parsedCL
                } else {
                    totalLength = Int64(data.count)
                }
                // Upstream ignored Range and returned full body: slice strictly to requested window bounds
                let sliceStart = Int(min(start, Int64(data.count)))
                let sliceEnd = Int(min(end + 1, Int64(data.count)))
                if sliceStart < sliceEnd {
                    windowData = Data(data[sliceStart..<sliceEnd])
                } else {
                    windowData = Data()
                }
            }
            return (windowData, totalLength)
        }

        inFlightWindows[key] = task
        do {
            let result = try await task.value
            inFlightWindows.removeValue(forKey: key)
            if streams[streamId] != nil {
                streams[streamId]?.totalLength = result.totalLength
                storeChunk(result.data, for: key)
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
        } catch {
            inFlightWindows.removeValue(forKey: key)
            throw error
        }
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
        let nextKey = ChunkKey(streamId: streamId, windowIndex: nextWindowIndex)
        guard chunkCache[nextKey] == nil, inFlightWindows[nextKey] == nil else {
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

    // MARK: - O(1) LRU Cache

    private func touchChunk(_ key: ChunkKey) {
        guard let entry = chunkCache[key], headKey != key else { return }
        unlinkNode(entry)
        prependNode(entry)
    }

    private func storeChunk(_ data: Data, for key: ChunkKey) {
        if let existing = chunkCache[key] {
            totalCachedBytes -= existing.data.count
            unlinkNode(existing)
            chunkCache.removeValue(forKey: key)
        }

        let entry = CacheEntry(key: key, data: data)
        chunkCache[key] = entry
        totalCachedBytes += data.count
        prependNode(entry)

        while chunkCache.count > maxCachedChunks || totalCachedBytes > maxCachedBytes {
            guard let lruKey = tailKey, let lruEntry = chunkCache[lruKey] else { break }
            unlinkNode(lruEntry)
            chunkCache.removeValue(forKey: lruKey)
            totalCachedBytes -= lruEntry.data.count
        }
    }

    private func evictChunks(forStreamId streamId: String) {
        let inFlightToCancel = inFlightWindows.keys.filter { $0.streamId == streamId }
        for key in inFlightToCancel {
            inFlightWindows.removeValue(forKey: key)?.cancel()
        }
        let keysToRemove = chunkCache.keys.filter { $0.streamId == streamId }
        for key in keysToRemove {
            if let entry = chunkCache[key] {
                unlinkNode(entry)
                chunkCache.removeValue(forKey: key)
                totalCachedBytes -= entry.data.count
            }
        }
    }

    private func prependNode(_ entry: CacheEntry) {
        entry.prev = nil
        entry.next = headKey
        if let currentHead = headKey, let headEntry = chunkCache[currentHead] {
            headEntry.prev = entry.key
        }
        headKey = entry.key
        if tailKey == nil {
            tailKey = entry.key
        }
    }

    private func unlinkNode(_ entry: CacheEntry) {
        if let prevKey = entry.prev, let prevEntry = chunkCache[prevKey] {
            prevEntry.next = entry.next
        } else {
            headKey = entry.next
        }
        if let nextKey = entry.next, let nextEntry = chunkCache[nextKey] {
            nextEntry.prev = entry.prev
        } else {
            tailKey = entry.prev
        }
        entry.prev = nil
        entry.next = nil
    }

    // MARK: - Zero-Copy HTTP Response Transmission

    private nonisolated static func encodeResponseHeaders(status: String, headers: [String: String]) -> Data {
        var headerText = ""
        headerText.reserveCapacity(256)
        headerText += "HTTP/1.1 \(status)\r\n"
        for (k, v) in headers {
            headerText += "\(k): \(v)\r\n"
        }
        headerText += "\r\n"
        return Data(headerText.utf8)
    }

    private nonisolated func sendResponse(
        status: String,
        headers: [String: String],
        slices: [Data],
        keepAlive: Bool,
        leftover: Data,
        on connection: NWConnection
    ) {
        let headerData = Self.encodeResponseHeaders(status: status, headers: headers)

        let completion: NWConnection.SendCompletion = .contentProcessed { [weak self] error in
            guard let self else {
                connection.cancel()
                return
            }
            if error == nil && keepAlive {
                self.receiveHTTPRequest(on: connection, buffer: leftover)
            } else {
                connection.cancel()
            }
        }

        if slices.isEmpty {
            connection.send(content: headerData, contentContext: .defaultMessage, isComplete: !keepAlive, completion: completion)
            return
        }

        connection.batch {
            connection.send(content: headerData, contentContext: .defaultMessage, isComplete: false, completion: .idempotent)
            let lastIndex = slices.count - 1
            for (index, slice) in slices.enumerated() {
                let isLast = index == lastIndex
                connection.send(
                    content: slice,
                    contentContext: .defaultMessage,
                    isComplete: isLast && !keepAlive,
                    completion: isLast ? completion : .idempotent
                )
            }
        }
    }

    private static func parseRangeHeader(_ header: String?) -> ParsedRange {
        guard let header else { return .open(start: 0) }
        let trimmed = header.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("bytes=") else {
            return .invalid
        }
        let spec = trimmed.dropFirst("bytes=".count)
            .split(separator: ",", maxSplits: 1)
            .first?
            .trimmingCharacters(in: .whitespaces) ?? ""
        let parts = spec.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return .invalid }

        let startStr = parts[0].trimmingCharacters(in: .whitespaces)
        let endStr = parts[1].trimmingCharacters(in: .whitespaces)

        if startStr.isEmpty {
            guard let suffixLen = Int64(endStr), suffixLen > 0 else { return .invalid }
            return .suffix(length: suffixLen)
        }
        guard let start = Int64(startStr), start >= 0 else { return .invalid }
        if endStr.isEmpty {
            return .open(start: start)
        }
        guard let end = Int64(endStr), end >= start else { return .invalid }
        return .bounded(start: start, end: end)
    }
}
