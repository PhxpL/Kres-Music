import Dispatch
import Foundation
import RushCore
import ImageIO
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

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

    static let negativeCacheTTL: TimeInterval = 30
    private static let negativeCacheLimit = 512

    private struct InFlightImage {
        let taskID: UInt64
        let task: Task<PlatformImage?, Never>
        var waiters: Set<UInt64>
    }

    private struct InFlightData {
        let taskID: UInt64
        let task: Task<Data?, Never>
        var waiters: Set<UInt64>
    }

    private nonisolated let memoryStore = MemoryImageStore(
        countLimit: 400,
        totalCostLimit: 128 * 1024 * 1024 // 128 MB decoded bitmap budget
    )

    private let urlCache: URLCache
    private let session: ProxiedSession
    private let now: @Sendable () -> Date

    private var inFlightData: [String: InFlightData] = [:]
    private var inFlightImages: [String: InFlightImage] = [:]
    private var prefetchTasks: [String: Task<Void, Never>] = [:]
    private var prefetchBatchIDs: [String: UInt64] = [:]
    private var negativeCache: [String: Date] = [:]
    private var negativeCacheOrder: [String] = []
    private var nextTaskID: UInt64 = 0
    private var nextWaiterID: UInt64 = 0

    #if os(macOS)
    private let memoryPressureSource: DispatchSourceMemoryPressure
    private nonisolated(unsafe) var appDidHideObserver: NSObjectProtocol?
    #endif
    #if canImport(UIKit)
    private nonisolated(unsafe) var memoryWarningObserver: NSObjectProtocol?
    #endif

    init(
        session: ProxiedSession? = nil,
        urlCache: URLCache? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        let resolvedCache: URLCache
        if let urlCache {
            resolvedCache = urlCache
        } else if session != nil {
            resolvedCache = URLCache(memoryCapacity: 0, diskCapacity: 0)
        } else {
            let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("com.rush.artwork-urlcache", isDirectory: true)
            resolvedCache = URLCache(
                memoryCapacity: 32 * 1024 * 1024,
                diskCapacity: 256 * 1024 * 1024,
                directory: cacheDir
            )
        }
        self.urlCache = resolvedCache
        self.now = now

        if let session {
            self.session = session
        } else {
            self.session = ProxiedSession(configuration: {
                let config = URLSessionConfiguration.default
                config.urlCache = resolvedCache
                config.requestCachePolicy = .returnCacheDataElseLoad
                config.httpMaximumConnectionsPerHost = 8
                config.timeoutIntervalForRequest = 15
                config.timeoutIntervalForResource = 30
                config.waitsForConnectivity = false
                return config
            })
        }

        let store = self.memoryStore
        #if os(macOS)
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        source.setEventHandler {
            store.removeAll()
        }
        source.resume()
        self.memoryPressureSource = source
        self.appDidHideObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didHideNotification,
            object: nil,
            queue: nil
        ) { _ in
            store.removeAll()
        }
        #endif
        #if canImport(UIKit)
        self.memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { _ in
            store.removeAll()
        }
        #endif
    }

    deinit {
        #if os(macOS)
        memoryPressureSource.cancel()
        if let appDidHideObserver {
            NotificationCenter.default.removeObserver(appDidHideObserver)
        }
        #endif
        #if canImport(UIKit)
        if let memoryWarningObserver {
            NotificationCenter.default.removeObserver(memoryWarningObserver)
        }
        #endif
    }

    nonisolated func removeAll() {
        memoryStore.removeAll()
    }

    /// Standard bucketed pixel size so slightly different view frames share cached bitmaps.
    nonisolated static func bucketPixelSize(for pointSize: CGFloat?, scale: CGFloat) -> Int {
        guard let pointSize else { return 320 }
        let rawPixels = Int((pointSize * max(scale, 1)).rounded(.up))
        if rawPixels <= 128 { return 128 }
        if rawPixels <= 320 { return 320 }
        if rawPixels <= 768 { return 768 }
        // The full player's cover on a Retina screen.
        return largestBucket
    }

    private nonisolated static let largestBucket = 1200

    private nonisolated static let allBuckets = [1200, 768, 320, 128]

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

    /// Single-pass memory-cache lookup for SwiftUI rendering across exact and fallback buckets.
    nonisolated func cachedRenderImage(
        primaryURL: URL?,
        primaryPixelSize: Int,
        alternateURL: URL? = nil,
        alternatePixelSize: Int? = nil
    ) -> (image: PlatformImage, isExact: Bool)? {
        if let alternateURL, let alternatePixelSize {
            let altKey = Self.cacheKey(url: alternateURL, maxPixelSize: alternatePixelSize)
            if let hit = memoryStore.image(forKey: altKey) {
                return (hit, true)
            }
        }
        if let primaryURL {
            let primaryKey = Self.cacheKey(url: primaryURL, maxPixelSize: primaryPixelSize)
            if let hit = memoryStore.image(forKey: primaryKey) {
                return (hit, true)
            }
        }
        guard let fallbackURL = alternateURL ?? primaryURL else { return nil }
        let fallbackNormalized = Self.normalizedURLString(fallbackURL)
        let primaryNormalized = primaryURL.map(Self.normalizedURLString)
        let altNormalized = alternateURL.map(Self.normalizedURLString)
        for bucket in Self.allBuckets {
            if let alternatePixelSize, bucket == alternatePixelSize, fallbackNormalized == altNormalized {
                continue
            }
            if bucket == primaryPixelSize, fallbackNormalized == primaryNormalized {
                continue
            }
            if let fallback = memoryStore.image(forKey: "\(fallbackNormalized)#\(bucket)") {
                return (fallback, false)
            }
        }
        return nil
    }

    func image(for url: URL?, maxPixelSize: Int = 320) async -> PlatformImage? {
        if Task.isCancelled { return nil }
        guard let url else { return nil }
        let key = Self.cacheKey(url: url, maxPixelSize: maxPixelSize)
        if let hit = memoryStore.image(forKey: key) {
            return hit
        }

        let waiterID = allocateWaiterID()
        let taskID: UInt64
        let task: Task<PlatformImage?, Never>

        if var existing = inFlightImages[key] {
            taskID = existing.taskID
            task = existing.task
            existing.waiters.insert(waiterID)
            inFlightImages[key] = existing
        } else {
            taskID = allocateTaskID()
            task = Task<PlatformImage?, Never> {
                // Only a large cover is worth asking for a bigger file than the list gave.
                let candidates = maxPixelSize > 512 ? ArtworkURLHelper.largeCandidates(for: url) : [url]
                var found: Data?
                for candidate in candidates where found == nil && !Task.isCancelled {
                    found = await fetchData(for: candidate)
                }
                guard let data = found, !Task.isCancelled else {
                    return nil
                }
                guard let (decoded, cost) = await Self.downsample(data: data, maxPixelSize: maxPixelSize),
                      !Task.isCancelled else {
                    return nil
                }
                memoryStore.insert(decoded, forKey: key, cost: cost)
                return decoded
            }
            inFlightImages[key] = InFlightImage(taskID: taskID, task: task, waiters: [waiterID])
        }

        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { await self.cancelImageWaiter(key: key, taskID: taskID, waiterID: waiterID) }
        }
        finishImageWaiter(key: key, taskID: taskID, waiterID: waiterID)
        return Task.isCancelled ? nil : result
    }

    func prefetch(urls: [URL], maxPixelSize: Int = 320, maxConcurrent: Int = 2, key: String? = nil) {
        if let key {
            prefetchBatchIDs.removeValue(forKey: key)
            prefetchTasks.removeValue(forKey: key)?.cancel()
        }

        var unique: [URL] = []
        unique.reserveCapacity(urls.count)
        var seen: Set<String> = []
        for url in urls {
            let cacheKey = Self.cacheKey(url: url, maxPixelSize: maxPixelSize)
            guard seen.insert(cacheKey).inserted else { continue }
            if memoryStore.image(forKey: cacheKey) != nil || inFlightImages[cacheKey] != nil {
                continue
            }
            unique.append(url)
        }
        guard !unique.isEmpty else { return }

        let limit = min(max(1, maxConcurrent), 2)
        let batchID = allocateTaskID()
        let storageKey = key ?? "__prefetch_\(batchID)"
        let batchTask = Task(priority: .utility) {
            await withTaskGroup(of: Void.self) { group in
                var index = 0
                let initialCount = min(limit, unique.count)
                while index < initialCount && !Task.isCancelled {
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
            self.finishPrefetch(storageKey: storageKey, batchID: batchID)
        }
        prefetchTasks[storageKey] = batchTask
        prefetchBatchIDs[storageKey] = batchID
    }

    func cancelPrefetch(key: String) {
        prefetchBatchIDs.removeValue(forKey: key)
        prefetchTasks.removeValue(forKey: key)?.cancel()
    }

    func cancelAllPrefetches() {
        let tasks = prefetchTasks.values
        prefetchTasks.removeAll()
        prefetchBatchIDs.removeAll()
        for task in tasks {
            task.cancel()
        }
    }

    private func finishPrefetch(storageKey: String, batchID: UInt64) {
        guard prefetchBatchIDs[storageKey] == batchID else { return }
        prefetchBatchIDs.removeValue(forKey: storageKey)
        prefetchTasks.removeValue(forKey: storageKey)
    }

    private func fetchData(for url: URL) async -> Data? {
        if Task.isCancelled { return nil }
        let urlKey = Self.normalizedURLString(url)
        if isNegativelyCached(urlKey) {
            return nil
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad

        let waiterID = allocateWaiterID()
        let taskID: UInt64
        let task: Task<Data?, Never>

        if var existing = inFlightData[urlKey] {
            taskID = existing.taskID
            task = existing.task
            existing.waiters.insert(waiterID)
            inFlightData[urlKey] = existing
        } else {
            if let cached = urlCache.cachedResponse(for: request), !cached.data.isEmpty {
                return cached.data
            }

            taskID = allocateTaskID()
            let session = self.session
            let urlCache = self.urlCache
            task = Task<Data?, Never> {
                do {
                    let (data, response) = try await session.data(for: request)
                    if Task.isCancelled {
                        return nil
                    }
                    // A missing video preview still sends a small grey picture with its 404.
                    if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                        self.recordNegativeCache(urlKey)
                        return nil
                    }
                    guard !data.isEmpty else {
                        self.recordNegativeCache(urlKey)
                        return nil
                    }
                    if response is HTTPURLResponse,
                       urlCache.cachedResponse(for: request) == nil {
                        let cachedResponse = CachedURLResponse(response: response, data: data, storagePolicy: .allowed)
                        urlCache.storeCachedResponse(cachedResponse, for: request)
                    }
                    return data
                } catch is CancellationError {
                    return nil
                } catch let urlError as URLError where urlError.code == .cancelled {
                    return nil
                } catch {
                    return nil
                }
            }
            inFlightData[urlKey] = InFlightData(taskID: taskID, task: task, waiters: [waiterID])
        }

        let data = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { await self.cancelDataWaiter(urlKey: urlKey, taskID: taskID, waiterID: waiterID) }
        }
        finishDataWaiter(urlKey: urlKey, taskID: taskID, waiterID: waiterID)
        return Task.isCancelled ? nil : data
    }

    private func allocateTaskID() -> UInt64 {
        nextTaskID &+= 1
        return nextTaskID
    }

    private func allocateWaiterID() -> UInt64 {
        nextWaiterID &+= 1
        return nextWaiterID
    }

    private func cancelImageWaiter(key: String, taskID: UInt64, waiterID: UInt64) {
        guard var entry = inFlightImages[key], entry.taskID == taskID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightImages.removeValue(forKey: key)
            entry.task.cancel()
        } else {
            inFlightImages[key] = entry
        }
    }

    private func finishImageWaiter(key: String, taskID: UInt64, waiterID: UInt64) {
        guard var entry = inFlightImages[key], entry.taskID == taskID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightImages.removeValue(forKey: key)
        } else {
            inFlightImages[key] = entry
        }
    }

    private func cancelDataWaiter(urlKey: String, taskID: UInt64, waiterID: UInt64) {
        guard var entry = inFlightData[urlKey], entry.taskID == taskID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightData.removeValue(forKey: urlKey)
            entry.task.cancel()
        } else {
            inFlightData[urlKey] = entry
        }
    }

    private func finishDataWaiter(urlKey: String, taskID: UInt64, waiterID: UInt64) {
        guard var entry = inFlightData[urlKey], entry.taskID == taskID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightData.removeValue(forKey: urlKey)
        } else {
            inFlightData[urlKey] = entry
        }
    }

    private func isNegativelyCached(_ urlKey: String) -> Bool {
        guard let failedAt = negativeCache[urlKey] else { return false }
        if now().timeIntervalSince(failedAt) < Self.negativeCacheTTL {
            return true
        }
        negativeCache.removeValue(forKey: urlKey)
        negativeCacheOrder.removeAll { $0 == urlKey }
        return false
    }

    private func recordNegativeCache(_ urlKey: String) {
        let timestamp = now()
        if negativeCache[urlKey] != nil {
            negativeCacheOrder.removeAll { $0 == urlKey }
        }
        negativeCache[urlKey] = timestamp
        negativeCacheOrder.append(urlKey)

        if negativeCache.count > Self.negativeCacheLimit {
            let cutoff = timestamp.addingTimeInterval(-Self.negativeCacheTTL)
            var retained: [String] = []
            retained.reserveCapacity(negativeCacheOrder.count)
            for key in negativeCacheOrder {
                if let recordedAt = negativeCache[key], recordedAt > cutoff {
                    retained.append(key)
                } else {
                    negativeCache.removeValue(forKey: key)
                }
            }
            negativeCacheOrder = retained
            while negativeCache.count > Self.negativeCacheLimit, !negativeCacheOrder.isEmpty {
                let oldest = negativeCacheOrder.removeFirst()
                negativeCache.removeValue(forKey: oldest)
            }
        }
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
