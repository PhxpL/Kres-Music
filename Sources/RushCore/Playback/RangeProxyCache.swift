import Foundation

struct RangeProxyChunkKey: Hashable, Sendable {
    let streamId: String
    let windowIndex: Int64
}

/// O(1) doubly-linked list LRU cache for stream windows, bounded by entry count and total bytes.
final class RangeProxyChunkLRUCache {
    private final class CacheEntry {
        let key: RangeProxyChunkKey
        let data: Data
        var prev: RangeProxyChunkKey?
        var next: RangeProxyChunkKey?

        init(key: RangeProxyChunkKey, data: Data) {
            self.key = key
            self.data = data
        }
    }

    private let maxCachedChunks: Int
    private let maxCachedBytes: Int
    private var entries: [RangeProxyChunkKey: CacheEntry] = [:]
    private var headKey: RangeProxyChunkKey? // MRU
    private var tailKey: RangeProxyChunkKey? // LRU
    private var totalCachedBytes: Int = 0

    init(maxCachedChunks: Int = 128, maxCachedBytes: Int = 64 * 1024 * 1024) {
        self.maxCachedChunks = maxCachedChunks
        self.maxCachedBytes = maxCachedBytes
    }

    func contains(_ key: RangeProxyChunkKey) -> Bool {
        entries[key] != nil
    }

    func data(for key: RangeProxyChunkKey) -> Data? {
        guard let entry = entries[key] else { return nil }
        touch(entry)
        return entry.data
    }

    func store(_ data: Data, for key: RangeProxyChunkKey) {
        if let existing = entries[key] {
            totalCachedBytes -= existing.data.count
            unlinkNode(existing)
            entries.removeValue(forKey: key)
        }

        let entry = CacheEntry(key: key, data: data)
        entries[key] = entry
        totalCachedBytes += data.count
        prependNode(entry)

        while entries.count > maxCachedChunks || totalCachedBytes > maxCachedBytes {
            guard let lruKey = tailKey, let lruEntry = entries[lruKey] else { break }
            unlinkNode(lruEntry)
            entries.removeValue(forKey: lruKey)
            totalCachedBytes -= lruEntry.data.count
        }
    }

    func evict(streamId: String) {
        let keysToRemove = entries.keys.filter { $0.streamId == streamId }
        for key in keysToRemove {
            guard let entry = entries[key] else { continue }
            unlinkNode(entry)
            entries.removeValue(forKey: key)
            totalCachedBytes -= entry.data.count
        }
    }

    func removeAll() {
        entries.removeAll()
        headKey = nil
        tailKey = nil
        totalCachedBytes = 0
    }

    private func touch(_ entry: CacheEntry) {
        guard headKey != entry.key else { return }
        unlinkNode(entry)
        prependNode(entry)
    }

    private func prependNode(_ entry: CacheEntry) {
        entry.prev = nil
        entry.next = headKey
        if let currentHead = headKey, let headEntry = entries[currentHead] {
            headEntry.prev = entry.key
        }
        headKey = entry.key
        if tailKey == nil {
            tailKey = entry.key
        }
    }

    private func unlinkNode(_ entry: CacheEntry) {
        if let prevKey = entry.prev, let prevEntry = entries[prevKey] {
            prevEntry.next = entry.next
        } else {
            headKey = entry.next
        }
        if let nextKey = entry.next, let nextEntry = entries[nextKey] {
            nextEntry.prev = entry.prev
        } else {
            tailKey = entry.prev
        }
        entry.prev = nil
        entry.next = nil
    }
}

/// Pure HTTP parsing, validation, and response-building helpers for `RangeProxyServer`.
enum RangeProxyHTTP {
    static let maxUnrangedBodyBytes: Int64 = 128 * 1024 * 1024

    enum ParsedRange: Sendable {
        case open(start: Int64)
        case bounded(start: Int64, end: Int64)
        case suffix(length: Int64)
        case invalid
    }

    struct ParsedRequest: Sendable {
        let method: String
        let pathOnly: String
        let httpVersion: String
        let streamId: String
        let rangeHeader: String?
        let connectionHeader: String?
        let hostHeader: String?
        let originHeader: String?

        var isValidStreamPath: Bool {
            pathOnly.hasPrefix("/stream/")
                && streamId.count == 32
                && streamId.allSatisfy(\.isHexDigit)
        }

        var keepAlive: Bool {
            if let connectionHeader {
                return connectionHeader
                    .split(separator: ",")
                    .contains { $0.trimmingCharacters(in: .whitespaces).lowercased() == "keep-alive" }
            }
            return httpVersion != "HTTP/1.0"
        }
    }

    struct ResponseMessage: Sendable {
        let status: String
        let headers: [String: String]
        let slices: [Data]
        let keepAlive: Bool
        let leftover: Data

        init(
            status: String,
            headers: [String: String],
            slices: [Data] = [],
            keepAlive: Bool = false,
            leftover: Data = Data()
        ) {
            self.status = status
            self.headers = headers
            self.slices = slices
            self.keepAlive = keepAlive
            self.leftover = leftover
        }
    }

    struct StreamPlan: Sendable {
        let status: String
        let streamId: String
        let asset: StreamAsset
        let start: Int64
        let end: Int64
        let headers: [String: String]
        let keepAlive: Bool
        let leftover: Data
    }

    struct WindowBounds: Sendable {
        let start: Int64
        let end: Int64
        let knownTotal: Int64?
        let maxUnrangedBodyBytes: Int64
    }

    static func sanitizedContentType(for mimeType: String) -> String {
        let rawMime = mimeType.components(separatedBy: ";").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/-.+"))
        let isSafeMime = !rawMime.isEmpty
            && !rawMime.contains("\r")
            && !rawMime.contains("\n")
            && rawMime.contains("/")
            && rawMime.unicodeScalars.allSatisfy { allowed.contains($0) }
        return isSafeMime ? rawMime : "audio/mp4"
    }

    static func parseRequest(_ raw: String) -> ParsedRequest? {
        let lines = raw.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        let method = String(parts[0]).uppercased()
        let rawPath = String(parts[1])
        let pathOnly = rawPath.split(separator: "?", maxSplits: 1).first.map(String.init) ?? rawPath
        let httpVersion = parts.count >= 3 ? String(parts[2]).uppercased() : "HTTP/1.1"
        let streamId: String
        if pathOnly.hasPrefix("/stream/"), pathOnly.hasSuffix(".m4a"), pathOnly.count > "/stream/.m4a".count {
            let start = pathOnly.index(pathOnly.startIndex, offsetBy: "/stream/".count)
            let end = pathOnly.index(pathOnly.endIndex, offsetBy: -".m4a".count)
            streamId = String(pathOnly[start..<end])
        } else {
            streamId = ""
        }

        guard let headers = parseRequestHeaders(lines.dropFirst()) else { return nil }
        return ParsedRequest(
            method: method,
            pathOnly: pathOnly,
            httpVersion: httpVersion,
            streamId: streamId,
            rangeHeader: headers.range,
            connectionHeader: headers.connection,
            hostHeader: headers.host,
            originHeader: headers.origin
        )
    }

    private struct RawHeaders {
        var range: String?
        var connection: String?
        var host: String?
        var origin: String?
    }

    private static func parseRequestHeaders(_ lines: ArraySlice<String>) -> RawHeaders? {
        var headers = RawHeaders()
        for line in lines {
            let lower = line.lowercased()
            if lower.hasPrefix("range:") {
                headers.range = line.dropFirst("range:".count).trimmingCharacters(in: .whitespaces)
            } else if lower.hasPrefix("connection:") {
                headers.connection = line.dropFirst("connection:".count).trimmingCharacters(in: .whitespaces).lowercased()
            } else if lower.hasPrefix("host:") {
                guard headers.host == nil else { return nil }
                headers.host = line.dropFirst("host:".count).trimmingCharacters(in: .whitespaces)
            } else if lower.hasPrefix("origin:") {
                guard headers.origin == nil else { return nil }
                headers.origin = line.dropFirst("origin:".count).trimmingCharacters(in: .whitespaces)
            }
        }
        return headers
    }

    static func resolveByteRange(header: String?, totalLength: Int64) -> (start: Int64, end: Int64)? {
        let start: Int64
        let clampedEnd: Int64
        switch parseRangeHeader(header) {
        case .open(let openStart):
            start = openStart
            clampedEnd = totalLength - 1
        case .bounded(let rangeStart, let rangeEnd):
            start = rangeStart
            clampedEnd = min(totalLength - 1, rangeEnd)
        case .suffix(let len):
            guard len > 0, totalLength > 0 else { return nil }
            start = max(0, totalLength - len)
            clampedEnd = totalLength - 1
        case .invalid:
            return nil
        }

        guard totalLength > 0, start >= 0, start < totalLength, clampedEnd >= start else {
            return nil
        }
        return (start, clampedEnd)
    }

    static func parseRangeHeader(_ header: String?) -> ParsedRange {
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

    static func baseHeaders(contentType: String, keepAlive: Bool) -> [String: String] {
        var headers: [String: String] = [
            "Content-Type": contentType,
            "Accept-Ranges": "bytes",
            "Connection": keepAlive ? "keep-alive" : "close"
        ]
        if keepAlive {
            headers["Keep-Alive"] = "timeout=30, max=200"
        }
        return headers
    }

    static func encodeResponseHeaders(status: String, headers: [String: String]) -> Data {
        var headerText = ""
        headerText.reserveCapacity(256)
        headerText += "HTTP/1.1 \(status)\r\n"
        for (key, value) in headers {
            headerText += "\(key): \(value)\r\n"
        }
        headerText += "\r\n"
        return Data(headerText.utf8)
    }

    static func makeWindowRequest(asset: StreamAsset, start: Int64, end: Int64) -> URLRequest {
        var request = URLRequest(url: asset.url)
        request.httpMethod = "GET"
        request.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        for (key, value) in asset.mediaHeaders where key.caseInsensitiveCompare("Range") != .orderedSame {
            request.setValue(value, forHTTPHeaderField: key)
        }
        return request
    }

    static func parseWindowResponse(
        data: Data,
        response: URLResponse,
        bounds: WindowBounds
    ) throws -> (data: Data, totalLength: Int64) {
        guard let http = response as? HTTPURLResponse, (200...206).contains(http.statusCode) else {
            throw InnerTubeError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1, "Range fetch failed")
        }

        if let parsedTotal = contentRangeTotal(from: http) {
            return (data, parsedTotal)
        }

        guard http.statusCode == 200 else {
            return (data, bounds.knownTotal ?? Int64(data.count))
        }

        guard Int64(data.count) <= bounds.maxUnrangedBodyBytes else {
            throw InnerTubeError.httpError(413, "Unranged stream response exceeded safety limit")
        }
        let totalLength = http.value(forHTTPHeaderField: "Content-Length").flatMap(Int64.init) ?? Int64(data.count)
        guard totalLength >= 0, totalLength <= bounds.maxUnrangedBodyBytes else {
            throw InnerTubeError.httpError(413, "Unranged stream response exceeded safety limit")
        }
        // Upstream ignored Range and returned full body: slice strictly to requested window bounds
        let sliceStart = Int(min(bounds.start, Int64(data.count)))
        let sliceEnd = Int(min(bounds.end + 1, Int64(data.count)))
        let windowData = sliceStart < sliceEnd ? Data(data[sliceStart..<sliceEnd]) : Data()
        return (windowData, totalLength)
    }

    private static func contentRangeTotal(from response: HTTPURLResponse) -> Int64? {
        guard let contentRange = response.value(forHTTPHeaderField: "Content-Range"),
              let slashIndex = contentRange.lastIndex(of: "/") else {
            return nil
        }
        let raw = contentRange[contentRange.index(after: slashIndex)...].trimmingCharacters(in: .whitespaces)
        guard let total = Int64(raw), total > 0 else { return nil }
        return total
    }

    static func isTrustedLocalRequest(host: String?, origin: String?) -> Bool {
        if let origin, !origin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        guard let host = host?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !host.isEmpty else {
            return true
        }
        guard let hostName = RemoteHTTPCodec.parseHostName(from: host) else {
            return false
        }
        return hostName == "127.0.0.1" || hostName == "localhost" || hostName == "::1"
    }
}
