import Foundation

/// Offline cache specifically for user-owned Subsonic / OpenSubsonic / Navidrome tracks.
/// Never used for YouTube streams. Uses `/rest/download` and strictly validates HTTP status
/// and `Content-Type` so legacy Subsonic XML/JSON error payloads cannot poison the cache.
public actor SubsonicOfflineCache {
    public static let shared = SubsonicOfflineCache()
    public static let defaultMaxBytes: Int64 = 2 * 1024 * 1024 * 1024 // 2 GB

    public typealias Loader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public enum CacheError: LocalizedError, Sendable {
        case invalidURL
        case httpStatus(Int)
        case unexpectedContentType(String)
        case emptyPayload
        case payloadTooLarge(Int64)

        public var errorDescription: String? {
            switch self {
            case .invalidURL:
                return String(localized: "Invalid download URL.")
            case .httpStatus(let code):
                return String(localized: "Server returned HTTP \(code).")
            case .unexpectedContentType(let type):
                return String(localized: "Server returned non-audio content (\(type)).")
            case .emptyPayload:
                return String(localized: "Downloaded file was empty.")
            case .payloadTooLarge(let bytes):
                return String(localized: "Downloaded file exceeds cache limit (\(bytes) bytes).")
            }
        }
    }

    private let directory: URL
    private let maxBytes: Int64
    private let loader: Loader

    public init(
        directory: URL? = nil,
        maxBytes: Int64 = defaultMaxBytes,
        loader: Loader? = nil
    ) {
        self.directory = directory ?? AppFolder.url.appendingPathComponent("subsonic-offline", isDirectory: true)
        self.maxBytes = maxBytes
        self.loader = loader ?? { try await ProxiedSession.shared.data(for: $0) }
    }

    public func fileURL(for trackId: String) -> URL {
        let safe = Self.safeFilename(for: trackId)
        return directory.appendingPathComponent(safe)
    }

    public func cachedFileURL(for trackId: String) -> URL? {
        let url = fileURL(for: trackId)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        // Touch modification date for LRU ordering.
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return url
    }

    @discardableResult
    public func download(
        config: SubsonicServerConfig,
        songId: String,
        trackId: String? = nil
    ) async throws -> URL {
        let resolvedTrackId = trackId ?? SubsonicFiles.trackId(serverId: config.id, songId: songId)
        let url = try SubsonicClient.buildEndpointURL(
            config: config,
            endpoint: "download",
            extraQuery: [URLQueryItem(name: "id", value: songId)]
        )
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        let (data, response) = try await loader(request)

        guard let http = response as? HTTPURLResponse else {
            throw CacheError.invalidURL
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CacheError.httpStatus(http.statusCode)
        }
        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if contentType.contains("xml")
            || contentType.contains("json")
            || contentType.contains("text/html")
            || contentType.contains("text/plain") {
            throw CacheError.unexpectedContentType(contentType)
        }
        guard !data.isEmpty else {
            throw CacheError.emptyPayload
        }
        guard Int64(data.count) <= maxBytes else {
            throw CacheError.payloadTooLarge(Int64(data.count))
        }

        let fm = FileManager.default
        try fm.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: directory.path)
        var dirURL = directory
        var dirValues = URLResourceValues()
        dirValues.isExcludedFromBackup = true
        try? dirURL.setResourceValues(dirValues)

        let destination = fileURL(for: resolvedTrackId)
        try data.write(to: destination, options: .atomic)
        try? fm.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: destination.path)
        var fileURLToMark = destination
        var fileValues = URLResourceValues()
        fileValues.isExcludedFromBackup = true
        try? fileURLToMark.setResourceValues(fileValues)
        evictIfNeeded()
        return destination
    }

    public func remove(trackId: String) {
        try? FileManager.default.removeItem(at: fileURL(for: trackId))
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    public func totalCachedBytes() -> Int64 {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        return urls.reduce(Int64(0)) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
    }

    private func evictIfNeeded() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        struct Entry { let url: URL; let size: Int64; let modified: Date }
        var entries: [Entry] = urls.map { url in
            let vals = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return Entry(
                url: url,
                size: Int64(vals?.fileSize ?? 0),
                modified: vals?.contentModificationDate ?? .distantPast
            )
        }
        var total = entries.reduce(Int64(0)) { $0 + $1.size }
        guard total > maxBytes else { return }

        entries.sort { $0.modified < $1.modified }
        for entry in entries where total > maxBytes {
            try? fm.removeItem(at: entry.url)
            total -= entry.size
        }
    }

    public static func safeFilename(for trackId: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = trackId.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return String(cleaned) + ".audio"
    }
}
