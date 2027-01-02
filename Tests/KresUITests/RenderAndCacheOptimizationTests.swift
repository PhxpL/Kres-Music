import CoreGraphics
import Foundation
import ImageIO
#if os(macOS)
import Metal
#endif
import Observation
import os
@testable import RushCore
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import KresUI

@Suite("Render & Cache Optimizations", .serialized)
struct RenderAndCacheOptimizationTests {

    // MARK: - R2.1 ImageCache Buckets

    @Test("ImageCache.bucketPixelSize aligns point sizes to 128 / 320 / 768 / 1200")
    func bucketPixelSizeAlignment() {
        #expect(ImageCache.bucketPixelSize(for: nil, scale: 2) == 320)
        #expect(ImageCache.bucketPixelSize(for: 44, scale: 2) == 128)
        #expect(ImageCache.bucketPixelSize(for: 64, scale: 2) == 128)
        #expect(ImageCache.bucketPixelSize(for: 65, scale: 2) == 320)
        #expect(ImageCache.bucketPixelSize(for: 160, scale: 2) == 320)
        #expect(ImageCache.bucketPixelSize(for: 161, scale: 2) == 768)
        #expect(ImageCache.bucketPixelSize(for: 384, scale: 2) == 768)
        #expect(ImageCache.bucketPixelSize(for: 385, scale: 2) == 1200)
        #expect(ImageCache.bucketPixelSize(for: 600, scale: 2) == 1200)
        #expect(ImageCache.bucketPixelSize(for: 120, scale: 1) == 128)
        #expect(ImageCache.bucketPixelSize(for: 300, scale: 1) == 320)
        #expect(ImageCache.bucketPixelSize(for: 700, scale: 1) == 768)
    }

    // MARK: - R2.1 Ref-Counted Cancellation, Negative Cache & removeAll

    @Test("ImageCache cancels in-flight download only when the last waiter cancels")
    func refCountedCancellation() async throws {
        let controller = StubController()
        let cache = makeIsolatedImageCache(controller: controller)
        let pngData = try makePNGData(width: 16, height: 16)
        let sharedURL = URL(string: "https://cache-test.invalid/refcount-shared.png")!

        let waiterA = Task { await cache.image(for: sharedURL, maxPixelSize: 320) }
        let waiterB = Task { await cache.image(for: sharedURL, maxPixelSize: 320) }

        try await waitUntil("network request started") {
            controller.startCount(for: sharedURL) == 1
        }

        // Cancel only the first waiter; the underlying download must keep running for waiterB.
        waiterA.cancel()
        try await Task.sleep(for: .milliseconds(40))
        #expect(controller.stopCount(for: sharedURL) == 0)

        // Complete the download and confirm waiterB receives the decoded image while cancelled waiterA returns nil.
        controller.complete(url: sharedURL, statusCode: 200, data: pngData)
        #expect(await waiterA.value == nil)
        let imageB = await waiterB.value
        #expect(imageB != nil)
        #expect(controller.startCount(for: sharedURL) == 1)

        // When the sole/last waiter cancels, the in-flight request is cancelled and NOT negatively cached.
        let soloURL = URL(string: "https://cache-test.invalid/refcount-solo.png")!
        let soloWaiter = Task { await cache.image(for: soloURL, maxPixelSize: 320) }
        try await waitUntil("solo request started") {
            controller.startCount(for: soloURL) == 1
        }
        soloWaiter.cancel()
        try await waitUntil("solo request stopped on last waiter cancellation") {
            controller.stopCount(for: soloURL) == 1
        }
        #expect(await soloWaiter.value == nil)

        // A subsequent fetch on soloURL must hit the network again (no negative cache pollution on cancel) and succeed.
        let retryWaiter = Task { await cache.image(for: soloURL, maxPixelSize: 320) }
        try await waitUntil("retry request started") {
            controller.startCount(for: soloURL) == 2
        }
        controller.complete(url: soloURL, statusCode: 200, data: pngData)
        #expect(await retryWaiter.value != nil)
    }

    @Test("ImageCache negative-caches 404 responses for 30s cooldown and removeAll clears memoryStore")
    func negativeCacheCooldownAndRemoveAll() async throws {
        let controller = StubController()
        let clock = TestClock(Date(timeIntervalSince1970: 1_000_000))
        let cache = makeIsolatedImageCache(controller: controller, clock: clock)
        let pngData = try makePNGData(width: 16, height: 16)
        let url404 = URL(string: "https://cache-test.invalid/missing-cover.png")!

        controller.setAutoResponse(for: url404, statusCode: 404, data: Data())
        let firstAttempt = await cache.image(for: url404, maxPixelSize: 320)
        #expect(firstAttempt == nil)
        #expect(controller.startCount(for: url404) == 1)

        // Within the 30s cooldown, ImageCache returns nil immediately without re-hitting URLProtocol.
        clock.advance(by: 15)
        let secondAttempt = await cache.image(for: url404, maxPixelSize: 320)
        #expect(secondAttempt == nil)
        #expect(controller.startCount(for: url404) == 1)

        // Past the 30s cooldown, the URL is retried and cached on 200.
        clock.advance(by: 16)
        controller.setAutoResponse(for: url404, statusCode: 200, data: pngData)
        let recovered = await cache.image(for: url404, maxPixelSize: 320)
        #expect(recovered != nil)
        #expect(controller.startCount(for: url404) == 2)
        #expect(cache.cachedImage(for: url404, maxPixelSize: 320) != nil)

        // removeAll() clears memoryStore synchronously.
        cache.removeAll()
        #expect(cache.cachedImage(for: url404, maxPixelSize: 320) == nil)
    }

    // MARK: - R2.2 Single-Pass cachedRenderImage

    @Test("ImageCache.cachedRenderImage resolves exact vs fallback bucket matches accurately")
    func cachedRenderImageExactAndFallback() async throws {
        let controller = StubController()
        let cache = makeIsolatedImageCache(controller: controller)
        let pngData = try makePNGData(width: 24, height: 24)
        let primaryURL = URL(string: "https://cache-test.invalid/render-primary.png")!
        let altURL = URL(string: "https://cache-test.invalid/render-alt.png")!

        controller.setAutoResponse(for: primaryURL, statusCode: 200, data: pngData)
        controller.setAutoResponse(for: altURL, statusCode: 200, data: pngData)

        #expect(cache.cachedRenderImage(primaryURL: primaryURL, primaryPixelSize: 320) == nil)

        _ = await cache.image(for: primaryURL, maxPixelSize: 320)
        let exactHit = try #require(cache.cachedRenderImage(primaryURL: primaryURL, primaryPixelSize: 320))
        #expect(exactHit.isExact)

        let fallbackHit = try #require(cache.cachedRenderImage(primaryURL: primaryURL, primaryPixelSize: 768))
        #expect(!fallbackHit.isExact)

        _ = await cache.image(for: altURL, maxPixelSize: 128)
        let alternateExact = try #require(
            cache.cachedRenderImage(
                primaryURL: primaryURL,
                primaryPixelSize: 768,
                alternateURL: altURL,
                alternatePixelSize: 128
            )
        )
        #expect(alternateExact.isExact)
    }

    // MARK: - R3.3 Visualizer Metal Shader, Uniforms & Render Scale

    @Test("VisualizerUniforms layout is 16-byte SIMD4-aligned and packs bands cleanly")
    func visualizerUniformsAlignmentAndPacking() {
        #expect(MemoryLayout<VisualizerUniforms>.stride == 64)
        #expect(MemoryLayout<VisualizerUniforms>.alignment == 16)
        #expect(MemoryLayout<VisualizerUniforms>.stride % MemoryLayout<SIMD4<Float>>.stride == 0)

        let bands = (0..<SoundMoment.bandCount).map { Float($0) / Float(SoundMoment.bandCount) }
        var moment = SoundMoment()
        moment.bands = bands
        moment.bass = 0.8
        moment.mid = 0.5
        moment.treble = 0.3
        moment.beat = 0.9
        let uniforms = VisualizerUniforms.make(
            size: CGSize(width: 800, height: 600),
            time: 10_042.5,
            style: .waves,
            moment: moment,
            primaryColor: SIMD4<Float>(1, 0.2, 0.3, 1),
            secondaryColor: SIMD4<Float>(0.1, 0.6, 0.9, 0.8)
        )

        #expect(uniforms.viewportAndTime.x == 800)
        #expect(uniforms.viewportAndTime.y == 600)
        #expect(abs(uniforms.viewportAndTime.z - 42.5) < 0.01)
        #expect(uniforms.viewportAndTime.w == 2)
        #expect(uniforms.levels == SIMD4<Float>(0.8, 0.5, 0.3, 0.9))

        let packed = VisualizerUniforms.packedBands(from: bands)
        #expect(packed.count == SoundMoment.bandCount / 4)
        #expect(abs(packed[0][0] - bands[0]) < 1e-6)
        #expect(abs(packed[1][2] - bands[6]) < 1e-6)
        #expect(abs(packed.last![3] - bands[SoundMoment.bandCount - 1]) < 1e-6)
    }

    @Test("Visualizer Metal shader library compiles at runtime when Metal device is available")
    func visualizerMetalShaderCompiles() throws {
        #if os(macOS)
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let library = try VisualizerMetalShader.makeLibrary(device: device)
        #expect(library.makeFunction(name: "visualizerVertex") != nil)
        #expect(library.makeFunction(name: "visualizerFragment") != nil)
        let pipeline = try VisualizerMetalShader.makePipelineState(device: device)
        #expect(pipeline.label == nil || !pipeline.label!.isEmpty)
        #endif
    }

    @Test("VisualizerRenderScale steps down on slow frames and recovers only after sustained headroom")
    func visualizerRenderScaleHysteresis() {
        var scale = VisualizerRenderScale(backingScale: 2.0)
        #expect(scale.currentScale == 2.0)

        let target = 1.0 / 60.0
        let slowFrame = target * 1.5
        let fastFrame = target * 0.4

        // Two slow frames must not trigger a premature drop.
        scale.recordFrame(duration: slowFrame, targetInterval: target)
        scale.recordFrame(duration: slowFrame, targetInterval: target)
        #expect(scale.currentScale == 2.0)

        // Third consecutive slow frame steps down to 1.0.
        scale.recordFrame(duration: slowFrame, targetInterval: target)
        #expect(scale.currentScale == 1.0)

        for _ in 0..<3 { scale.recordFrame(duration: slowFrame, targetInterval: target) }
        #expect(scale.currentScale == 0.75)

        for _ in 0..<3 { scale.recordFrame(duration: slowFrame, targetInterval: target) }
        #expect(scale.currentScale == 0.5)

        // Clamps at minimum 0.5.
        for _ in 0..<3 { scale.recordFrame(duration: slowFrame, targetInterval: target) }
        #expect(scale.currentScale == 0.5)

        // Fast frames below recovery threshold (30) keep the stepped-down scale steady.
        for _ in 0..<(VisualizerRenderScale.fastFramesToRecover - 1) {
            scale.recordFrame(duration: fastFrame, targetInterval: target)
        }
        #expect(scale.currentScale == 0.5)

        // 30th consecutive fast frame recovers one step upward.
        scale.recordFrame(duration: fastFrame, targetInterval: target)
        #expect(scale.currentScale == 0.75)
    }

    // MARK: - R3.4 TrackRowUIState Observation Isolation

    @Test("Updating playback or likes invalidates only affected TrackRowUIState instances")
    @MainActor
    func trackRowUIStateIsolation() async throws {
        let state = AppState()
        let savedTrack = state.engine.currentTrack
        let savedPlaying = state.engine.isPlaying
        let savedLiked = state.likedTrackIds
        defer {
            state.engine.currentTrack = savedTrack
            state.engine.isPlaying = savedPlaying
            state.likedTrackIds = savedLiked
            state.syncTrackRowPlaybackState(currentTrackId: savedTrack?.id, isPlaying: savedPlaying)
        }

        state.likedTrackIds = []
        state.engine.currentTrack = nil
        state.engine.isPlaying = false
        state.syncTrackRowPlaybackState(currentTrackId: nil, isPlaying: false)

        let rowA = state.trackRowState(for: "iso-a")
        let rowB = state.trackRowState(for: "iso-b")
        let rowC = state.trackRowState(for: "iso-c")

        let aChanged = OSAllocatedUnfairLock(initialState: false)
        let bChanged = OSAllocatedUnfairLock(initialState: false)
        let cChanged = OSAllocatedUnfairLock(initialState: false)
        let lookupSubscribed = OSAllocatedUnfairLock(initialState: false)

        _ = withObservationTracking {
            (rowA.isCurrent, rowA.isPlaying, rowA.isLiked)
        } onChange: {
            aChanged.withLock { $0 = true }
        }
        _ = withObservationTracking {
            (rowB.isCurrent, rowB.isPlaying, rowB.isLiked)
        } onChange: {
            bChanged.withLock { $0 = true }
        }
        _ = withObservationTracking {
            (rowC.isCurrent, rowC.isPlaying, rowC.isLiked)
        } onChange: {
            cChanged.withLock { $0 = true }
        }
        _ = withObservationTracking {
            ObjectIdentifier(state.trackRowState(for: "iso-c"))
        } onChange: {
            lookupSubscribed.withLock { $0 = true }
        }

        // Changing engine.currentTrack and engine.isPlaying updates only rowA via AppState observation.
        state.engine.currentTrack = Track(id: "iso-a", title: "A")
        state.engine.isPlaying = true
        try await waitOnMainUntil("rowA reflects engine currentTrack and isPlaying") {
            rowA.isCurrent && rowA.isPlaying
        }

        #expect(aChanged.withLock { $0 })
        #expect(!bChanged.withLock { $0 })
        #expect(!cChanged.withLock { $0 })
        #expect(!lookupSubscribed.withLock { $0 })

        // Re-arm rowA and rowC observers, then toggle likedTrackIds for rowB only.
        aChanged.withLock { $0 = false }
        cChanged.withLock { $0 = false }
        _ = withObservationTracking {
            (rowA.isCurrent, rowA.isPlaying, rowA.isLiked)
        } onChange: {
            aChanged.withLock { $0 = true }
        }

        state.likedTrackIds.insert("iso-b")
        #expect(rowB.isLiked)
        #expect(bChanged.withLock { $0 })
        #expect(!aChanged.withLock { $0 })
        #expect(!cChanged.withLock { $0 })
    }

    // MARK: - R3.2 WordSweepText Space Reconstruction

    @Test("WordSweepText.renderedString preserves trailingSpace for English and omits spaces for Thai/CJK")
    @MainActor
    func wordSweepRenderedStringSpacing() {
        let english = LyricLine(
            id: 0,
            startMs: 0,
            endMs: 3000,
            text: "Hello world now",
            syllables: [
                LyricSyllable(id: 0, text: "Hello", startMs: 0, endMs: 800, trailingSpace: true),
                LyricSyllable(id: 1, text: "world", startMs: 800, endMs: 1800, trailingSpace: true),
                LyricSyllable(id: 2, text: "now", startMs: 1800, endMs: 3000, trailingSpace: true)
            ]
        )
        #expect(WordSweepText.renderedString(for: english) == "Hello world now")

        let parsedEnglish = LRCParser.parse("[00:01.00]<00:01.00>Stay <00:01.50>with <00:02.00>me")
        #expect(parsedEnglish.count == 1)
        #expect(WordSweepText.renderedString(for: parsedEnglish[0]) == parsedEnglish[0].text)

        let thai = LyricLine(
            id: 1,
            startMs: 3000,
            endMs: 6000,
            text: "สวัสดี",
            syllables: [
                LyricSyllable(id: 0, text: "ส", startMs: 3000, endMs: 3800, trailingSpace: false),
                LyricSyllable(id: 1, text: "วัส", startMs: 3800, endMs: 4800, trailingSpace: false),
                LyricSyllable(id: 2, text: "ดี", startMs: 4800, endMs: 6000, trailingSpace: false)
            ]
        )
        #expect(WordSweepText.renderedString(for: thai) == "สวัสดี")

        let cjk = LyricLine(
            id: 2,
            startMs: 6000,
            endMs: 8000,
            text: "夜空",
            syllables: [
                LyricSyllable(id: 0, text: "夜", startMs: 6000, endMs: 7000, trailingSpace: false),
                LyricSyllable(id: 1, text: "空", startMs: 7000, endMs: 8000, trailingSpace: false)
            ]
        )
        #expect(WordSweepText.renderedString(for: cjk) == "夜空")

        let plain = LyricLine(id: 3, startMs: 8000, endMs: 9000, text: "Plain fallback")
        #expect(WordSweepText.renderedString(for: plain) == "Plain fallback")
    }
}

// MARK: - Helpers & Test Doubles

private final class TestClock: @unchecked Sendable {
    private let lock: OSAllocatedUnfairLock<Date>

    init(_ initial: Date) {
        self.lock = OSAllocatedUnfairLock(initialState: initial)
    }

    var now: Date {
        lock.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

private func makeIsolatedImageCache(
    controller: StubController,
    clock: TestClock = TestClock(Date())
) -> ImageCache {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.protocolClasses = [ImageCacheStubURLProtocol.self]
    ImageCacheStubURLProtocol.register(controller: controller)
    let session = URLSession(configuration: config)
    return ImageCache(
        session: ProxiedSession(fixed: session),
        urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0),
        now: { clock.now }
    )
}

private func makePNGData(width: Int, height: Int) throws -> Data {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = try #require(
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    )
    context.setFillColor(CGColor(red: 0.25, green: 0.55, blue: 0.85, alpha: 1.0))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let cgImage = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(
        CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    )
    CGImageDestinationAddImage(destination, cgImage, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

@MainActor
private func waitOnMainUntil(_ description: Comment, until condition: () -> Bool) async throws {
    for _ in 0..<300 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(Bool(false), description)
}

private func waitUntil(_ description: Comment, until condition: () -> Bool) async throws {
    for _ in 0..<300 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(Bool(false), description)
}

private final class StubController: @unchecked Sendable {
    private struct State {
        var starts: [String: Int] = [:]
        var stops: [String: Int] = [:]
        var pending: [String: ImageCacheStubURLProtocol] = [:]
        var autoResponses: [String: (statusCode: Int, data: Data)] = [:]
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    func setAutoResponse(for url: URL, statusCode: Int, data: Data) {
        state.withLock { $0.autoResponses[url.absoluteString] = (statusCode, data) }
    }

    func startCount(for url: URL) -> Int {
        state.withLock { $0.starts[url.absoluteString, default: 0] }
    }

    func stopCount(for url: URL) -> Int {
        state.withLock { $0.stops[url.absoluteString, default: 0] }
    }

    func recordStart(url: URL, protocolInstance: ImageCacheStubURLProtocol) -> (statusCode: Int, data: Data)? {
        state.withLock { st in
            let key = url.absoluteString
            st.starts[key, default: 0] += 1
            if let auto = st.autoResponses[key] {
                return auto
            }
            st.pending[key] = protocolInstance
            return nil
        }
    }

    func recordStop(url: URL, protocolInstance: ImageCacheStubURLProtocol) {
        state.withLock { st in
            let key = url.absoluteString
            st.stops[key, default: 0] += 1
            if st.pending[key] === protocolInstance {
                st.pending.removeValue(forKey: key)
            }
        }
    }

    func complete(url: URL, statusCode: Int, data: Data) {
        let proto = state.withLock { $0.pending.removeValue(forKey: url.absoluteString) }
        proto?.send(statusCode: statusCode, data: data)
    }
}

private final class ImageCacheStubURLProtocol: URLProtocol, @unchecked Sendable {
    private static let activeController = OSAllocatedUnfairLock<StubController?>(initialState: nil)
    private let stopped = OSAllocatedUnfairLock(initialState: false)

    static func register(controller: StubController) {
        activeController.withLock { $0 = controller }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let controller = Self.activeController.withLock({ $0 }) else { return }
        if let immediate = controller.recordStart(url: url, protocolInstance: self) {
            send(statusCode: immediate.statusCode, data: immediate.data)
        }
    }

    override func stopLoading() {
        stopped.withLock { $0 = true }
        guard let url = request.url,
              let controller = Self.activeController.withLock({ $0 }) else { return }
        controller.recordStop(url: url, protocolInstance: self)
    }

    func send(statusCode: Int, data: Data) {
        let isStopped = stopped.withLock { $0 }
        guard !isStopped,
              let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil) else {
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !data.isEmpty {
            client?.urlProtocol(self, didLoad: data)
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}
