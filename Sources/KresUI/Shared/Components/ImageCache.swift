import Foundation
import RushCore
import ImageIO

private final class MemoryImageStore: @unchecked Sendable {
    private let cache: NSCache<NSString, PlatformImage>

    init(countLimit: Int, totalCostLimit: Int) {
        let cache = NSCache<NSString, PlatformImage>()
        cache.countLimit = countLimit
        cache.totalCostLimit = totalCostLimit
        self.cache = cache
    }

    func image(forKey key: String) -> PlatformImage? {
        cache.object(forKey: key as NSString)
    }

    func insert(_ image: PlatformImage, forKey key: String, cost: Int) {
        cache.setObject(image, forKey: key as NSString, cost: max(1, cost))
    }

    func removeAll() {
        cache.removeAllObjects()
    }
}

actor ImageCache {
    static let shared = ImageCache()

    private nonisolated let memoryStore = MemoryImageStore(
        countLimit: 400,
        totalCostLimit: 128 * 1024 * 1024 // 128 MB decoded bitmap budget
    )

    private let urlCache: URLCache
    private let session: ProxiedSession
    private var inFlightData: [String: Task<Data?, Never>] = [:]
    private var inFlightImages: [String: Task<PlatformImage?, Never>] = [:]

    init() {
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("com.rush.artwork-urlcache", isDirectory: true)
        let urlCache = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024,
            directory: cacheDir
        )
        self.urlCache = urlCache

        self.session = ProxiedSession(configuration: {
            let config = URLSessionConfiguration.default
            config.urlCache = urlCache
            config.requestCachePolicy = .returnCacheDataElseLoad
            config.httpMaximumConnectionsPerHost = 8
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 30
            config.waitsForConnectivity = false
            return config
        })
    }

    /// Standard bucketed pixel size so slightly different view frames share cached bitmaps.
    nonisolated static func bucketPixelSize(for pointSize: CGFloat?, scale: CGFloat) -> Int {
        guard let pointSize else { return 256 }
        let rawPixels = Int((pointSize * max(scale, 1)).rounded(.up))
        if rawPixels <= 128 { return 128 }
        if rawPixels <= 256 { return 256 }
        if rawPixels <= 320 { return 320 }
        if rawPixels <= 512 { return 512 }
        if rawPixels <= 768 { return 768 }
        // The full player's cover on a Retina screen.
        return largestBucket
    }

    private nonisolated static let largestBucket = 1200

    private nonisolated static let allBuckets = [1200, 768, 512, 320, 256, 128]

    /// Synchronous thread-safe memory-cache lookup for zero-flicker SwiftUI rendering.
    nonisolated func cachedImage(for url: URL?, maxPixelSize: Int, allowAnyBucketFallback: Bool = false) -> PlatformImage? {
        guard let url else { return nil }
        let exactKey = Self.cacheKey(url: url, maxPixelSize: maxPixelSize)
        if let exact = memoryStore.image(forKey: exactKey) {
            return exact
        }
        if allowAnyBucketFallback {
            for bucket in Self.allBuckets where bucket != maxPixelSize {
                if let fallback = memoryStore.image(forKey: Self.cacheKey(url: url, maxPixelSize: bucket)) {
                    return fallback
                }
            }
        }
        return nil
    }

    func image(for url: URL?, maxPixelSize: Int = 512) async -> PlatformImage? {
        guard let url else { return nil }
        let key = Self.cacheKey(url: url, maxPixelSize: maxPixelSize)
        if let hit = memoryStore.image(forKey: key) {
            return hit
        }
        if let existingTask = inFlightImages[key] {
            return await existingTask.value
        }

        let task = Task<PlatformImage?, Never> {
            // Only a large cover is worth asking for a bigger file than the list gave.
            let candidates = maxPixelSize > 512 ? ArtworkURLHelper.largeCandidates(for: url) : [url]
            var found: Data?
            for candidate in candidates where found == nil && !Task.isCancelled {
                found = await fetchData(for: candidate)
            }
            guard let data = found else {
                return nil
            }
            if Task.isCancelled { return nil }
            guard let (decoded, cost) = await Self.downsample(data: data, maxPixelSize: maxPixelSize) else {
                return nil
            }
            memoryStore.insert(decoded, forKey: key, cost: cost)
            return decoded
        }

        inFlightImages[key] = task
        let result = await task.value
        inFlightImages.removeValue(forKey: key)
        return result
    }

    func prefetch(urls: [URL], maxPixelSize: Int = 256, maxConcurrent: Int = 4) {
        var unique: [URL] = []
        unique.reserveCapacity(urls.count)
        var seen: Set<String> = []
        for url in urls {
            let key = Self.cacheKey(url: url, maxPixelSize: maxPixelSize)
            guard seen.insert(key).inserted else { continue }
            if memoryStore.image(forKey: key) != nil || inFlightImages[key] != nil {
                continue
            }
            unique.append(url)
        }
        guard !unique.isEmpty else { return }

        let limit = max(1, maxConcurrent)
        Task(priority: .utility) {
            await withTaskGroup(of: Void.self) { group in
                var index = 0
                let initialCount = min(limit, unique.count)
                while index < initialCount {
                    let url = unique[index]
                    index += 1
                    group.addTask(priority: .utility) {
                        _ = await self.image(for: url, maxPixelSize: maxPixelSize)
                    }
                }
                while await group.next() != nil {
                    guard index < unique.count, !Task.isCancelled else { continue }
                    let url = unique[index]
                    index += 1
                    group.addTask(priority: .utility) {
                        _ = await self.image(for: url, maxPixelSize: maxPixelSize)
                    }
                }
            }
        }
    }

    private func fetchData(for url: URL) async -> Data? {
        let urlKey = Self.normalizedURLString(url)
        if let existing = inFlightData[urlKey] {
            return await existing.value
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        if let cached = urlCache.cachedResponse(for: request), !cached.data.isEmpty {
            return cached.data
        }

        let session = self.session
        let urlCache = self.urlCache
        let task = Task<Data?, Never> {
            do {
                let (data, response) = try await session.data(for: request)
                guard !data.isEmpty else { return nil }
                // A missing video preview still sends a small grey picture with its 404.
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    return nil
                }
                if response is HTTPURLResponse,
                   urlCache.cachedResponse(for: request) == nil {
                    let cachedResponse = CachedURLResponse(response: response, data: data, storagePolicy: .allowed)
                    urlCache.storeCachedResponse(cachedResponse, for: request)
                }
                return data
            } catch {
                return nil
            }
        }

        inFlightData[urlKey] = task
        let data = await task.value
        inFlightData.removeValue(forKey: urlKey)
        return data
    }

    private nonisolated static func normalizedURLString(_ url: URL) -> String {
        let raw = url.absoluteString
        guard let hash = raw.firstIndex(of: "#") else { return raw }
        return String(raw[..<hash])
    }

    private nonisolated static func cacheKey(url: URL, maxPixelSize: Int) -> String {
        "\(normalizedURLString(url))#\(maxPixelSize)"
    }

    @concurrent
    private nonisolated static func downsample(data: Data, maxPixelSize: Int) async -> (PlatformImage, Int)? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixelSize)
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        let byteCost = cgImage.bytesPerRow * cgImage.height
        return (PlatformImage.from(cgImage), byteCost)
    }
}
