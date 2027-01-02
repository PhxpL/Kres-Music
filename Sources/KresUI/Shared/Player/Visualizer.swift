import RushCore
import SwiftUI
#if os(macOS)
import AppKit
import Metal
import MetalKit
import QuartzCore
#endif

/// 16-byte (`SIMD4<Float>`) aligned uniforms passed to the runtime-compiled Metal visualizer shader.
struct VisualizerUniforms: Equatable, Sendable {
    /// `x`: viewport width (pt), `y`: viewport height (pt), `z`: wrapped time (s), `w`: style ordinal (`1 = bars, 2 = waves, 3 = glow`).
    var viewportAndTime: SIMD4<Float>
    /// `x`: bass, `y`: mid, `z`: treble, `w`: beat.
    var levels: SIMD4<Float>
    var primaryColor: SIMD4<Float>
    var secondaryColor: SIMD4<Float>

    static func make(
        size: CGSize,
        time: TimeInterval,
        style: VisualizerStyle,
        moment: SoundMoment,
        primaryColor: SIMD4<Float>,
        secondaryColor: SIMD4<Float>
    ) -> VisualizerUniforms {
        let wrappedTime = Float(time.truncatingRemainder(dividingBy: 10_000.0))
        return VisualizerUniforms(
            viewportAndTime: SIMD4<Float>(
                Float(max(0, size.width)),
                Float(max(0, size.height)),
                wrappedTime,
                Float(style.shaderOrdinal)
            ),
            levels: SIMD4<Float>(moment.bass, moment.mid, moment.treble, moment.beat),
            primaryColor: primaryColor,
            secondaryColor: secondaryColor
        )
    }

    static func packedBands(from bands: [Float]) -> [SIMD4<Float>] {
        let vectorCount = SoundMoment.bandCount / 4
        var packed = [SIMD4<Float>](repeating: .zero, count: vectorCount)
        for index in 0..<min(bands.count, SoundMoment.bandCount) {
            packed[index >> 2][index & 3] = bands[index]
        }
        return packed
    }
}

/// Adaptive drawable render-scale controller for the Metal visualizer.
/// Steps down (`2.0 -> 1.0 -> 0.75 -> 0.5`) after consecutive slow frames and recovers upward
/// only after sustained headroom to prevent oscillation.
struct VisualizerRenderScale: Equatable, Sendable {
    static let steps: [CGFloat] = [2.0, 1.0, 0.75, 0.5]
    static let slowFrameMultiplier: Double = 1.35
    static let fastFrameMultiplier: Double = 0.65
    static let slowFramesToStepDown = 3
    static let fastFramesToRecover = 30

    private(set) var maxScale: CGFloat
    private(set) var currentScale: CGFloat
    private var consecutiveSlowFrames = 0
    private var consecutiveFastFrames = 0

    init(backingScale: CGFloat = 2.0) {
        let capped = min(max(backingScale, 0.5), 2.0)
        self.maxScale = capped
        self.currentScale = Self.steps.first { $0 <= capped } ?? 0.5
    }

    mutating func updateBackingScale(_ backingScale: CGFloat) {
        let capped = min(max(backingScale, 0.5), 2.0)
        maxScale = capped
        if currentScale > capped {
            currentScale = Self.steps.first { $0 <= capped } ?? 0.5
            consecutiveSlowFrames = 0
            consecutiveFastFrames = 0
        }
    }

    @discardableResult
    mutating func recordFrame(duration: TimeInterval, targetInterval: TimeInterval) -> CGFloat {
        let budget = max(targetInterval, 1.0 / 144.0)
        if duration > budget * Self.slowFrameMultiplier {
            consecutiveSlowFrames += 1
            consecutiveFastFrames = 0
            if consecutiveSlowFrames >= Self.slowFramesToStepDown {
                consecutiveSlowFrames = 0
                if let index = Self.steps.firstIndex(of: currentScale), index + 1 < Self.steps.count {
                    currentScale = Self.steps[index + 1]
                } else if let lower = Self.steps.first(where: { $0 < currentScale }) {
                    currentScale = lower
                }
            }
        } else if duration < budget * Self.fastFrameMultiplier {
            consecutiveFastFrames += 1
            consecutiveSlowFrames = 0
            if consecutiveFastFrames >= Self.fastFramesToRecover {
                consecutiveFastFrames = 0
                if let index = Self.steps.firstIndex(of: currentScale), index > 0 {
                    let candidate = Self.steps[index - 1]
                    if candidate <= maxScale {
                        currentScale = candidate
                    }
                }
            }
        } else {
            consecutiveSlowFrames = 0
            consecutiveFastFrames = 0
        }
        return currentScale
    }
}

private extension VisualizerStyle {
    var shaderOrdinal: Int {
        switch self {
        case .off: 0
        case .bars: 1
        case .waves: 2
        case .glow: 3
        }
    }
}

/// The song drawn as it sounds, in its own colours. It stays behind everything else and never takes a click.
struct Visualizer: View {
    let style: VisualizerStyle
    /// False while nobody can see it, so that nothing is worked out for nobody.
    var isSeen = true

    @Environment(AppState.self) private var appState
    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    /// Stays on for a moment after the song stops, so that everything sinks instead of freezing.
    @State private var isAwake = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride || appState.isBatterySaverActive }

    var body: some View {
        if style != .off, !reduceMotion {
            let isPlaying = appState.engine.isPlaying
            let interval = RushMotion.frameInterval(reduceMotion: reduceMotion, batterySaver: appState.isBatterySaverActive)
            let targetInterval = interval ?? (1.0 / Double(max(60, DisplayRefreshMonitor.shared.maxRefreshRate)))
            let isPaused = !isSeen || !(isPlaying || isAwake) || !AppFocusObserver.shared.isAppActive
            let primaryRGBA = rgba(appState.palette.accent)
            let secondaryRGBA = rgba(appState.palette.secondaryAccent)

            TimelineView(.animation(minimumInterval: interval, paused: isPaused)) { context in
                let moment = MusicPulse.shared.moment(at: context.date)
                let time = context.date.timeIntervalSinceReferenceDate
                #if os(macOS)
                if VisualizerMetalContext.isAvailable {
                    VisualizerMetalView(
                        style: style,
                        moment: moment,
                        time: time,
                        primaryRGBA: primaryRGBA,
                        secondaryRGBA: secondaryRGBA,
                        isPaused: isPaused,
                        targetInterval: targetInterval
                    )
                } else {
                    let drawing = VisualizerDrawing(
                        moment: moment,
                        time: time,
                        colors: [appState.palette.accent, appState.palette.secondaryAccent]
                    )
                    Canvas { canvas, size in drawing.draw(style, in: &canvas, size: size) }
                }
                #else
                let drawing = VisualizerDrawing(
                    moment: moment,
                    time: time,
                    colors: [appState.palette.accent, appState.palette.secondaryAccent]
                )
                Canvas { canvas, size in drawing.draw(style, in: &canvas, size: size) }
                #endif
            }
            .task(id: isPlaying) {
                if !isPlaying { try? await Task.sleep(for: .seconds(1.5)) }
                if !Task.isCancelled { isAwake = isPlaying }
            }
            .listensToSong(isSeen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
    }

    private func rgba(_ color: Color) -> SIMD4<Float> {
        let resolved = color.resolve(in: environment)
        return SIMD4<Float>(resolved.red, resolved.green, resolved.blue, resolved.opacity)
    }
}

#if os(macOS)
enum VisualizerMetalShader {
    static let source: String = """
    #include <metal_stdlib>
    using namespace metal;

    struct VisualizerUniforms {
        float4 viewportAndTime;
        float4 levels;
        float4 primaryColor;
        float4 secondaryColor;
    };

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex VertexOut visualizerVertex(uint vid [[vertex_id]]) {
        float2 positions[3] = {
            float2(-1.0, -1.0),
            float2( 3.0, -1.0),
            float2(-1.0,  3.0)
        };
        float2 pos = positions[vid];
        VertexOut out;
        out.position = float4(pos, 0.0, 1.0);
        out.uv = float2(pos.x * 0.5 + 0.5, 0.5 - pos.y * 0.5);
        return out;
    }

    inline void compositeOver(thread float3& dstRgb, thread float& dstA, float3 srcRgb, float srcA) {
        float a = clamp(srcA, 0.0, 1.0);
        dstRgb = srcRgb * a + dstRgb * (1.0 - a);
        dstA = a + dstA * (1.0 - a);
    }

    inline float bandValue(constant float4* bands, int bandIndex) {
        int vecIndex = bandIndex >> 2;
        int lane = bandIndex & 3;
        return bands[vecIndex][lane];
    }

    inline float roundedBoxSDF(float2 p, float2 center, float2 halfSize, float radius) {
        float2 q = abs(p - center) - (halfSize - radius);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    }

    fragment float4 visualizerFragment(
        VertexOut in [[stage_in]],
        constant VisualizerUniforms& uniforms [[buffer(0)]],
        constant float4* bands [[buffer(1)]]
    ) {
        float2 size = uniforms.viewportAndTime.xy;
        if (size.x <= 1.0 || size.y <= 1.0) {
            return float4(0.0);
        }

        float time = uniforms.viewportAndTime.z;
        int style = int(round(uniforms.viewportAndTime.w));
        float2 p = in.uv * size;

        if (style == 1) {
            const int count = 96;
            float stepX = size.x / float(count);
            float barWidth = max(2.0, stepX * 0.58);
            float tallest = size.y * 0.34;
            if (p.y < size.y - tallest - barWidth - 2.0) {
                return float4(0.0);
            }

            int centerIdx = clamp(int(floor(p.x / stepX)), 0, count - 1);
            int startIdx = max(0, centerIdx - 1);
            int endIdx = min(count - 1, centerIdx + 1);

            float maxCov = 0.0;
            for (int i = startIdx; i <= endIdx; ++i) {
                int band = (i < 48) ? (47 - i) : (i - 48);
                float val = bandValue(bands, band);
                float h = max(barWidth, val * tallest);
                float cx = (float(i) + 0.5) * stepX;
                float topY = size.y - h;
                float rectH = h + barWidth;
                float2 center = float2(cx, topY + rectH * 0.5);
                float2 halfSize = float2(barWidth * 0.5, rectH * 0.5);
                float d = roundedBoxSDF(p, center, halfSize, barWidth * 0.5);
                float cov = smoothstep(0.75, -0.75, d);
                maxCov = max(maxCov, cov);
            }

            if (maxCov <= 0.0001) {
                return float4(0.0);
            }

            float gradT = clamp((p.y - (size.y - tallest)) / max(tallest, 1.0), 0.0, 1.0);
            float3 topRgb = uniforms.secondaryColor.rgb;
            float topA = uniforms.secondaryColor.a * 0.75;
            float3 botRgb = uniforms.primaryColor.rgb;
            float botA = uniforms.primaryColor.a * 0.40;
            float3 rgb = mix(topRgb, botRgb, gradT);
            float a = mix(topA, botA, gradT) * maxCov;
            return float4(rgb * a, a);
        }

        if (style == 2) {
            float3 outRgb = float3(0.0);
            float outA = 0.0;
            float strengths[3] = { uniforms.levels.x, uniforms.levels.y, uniforms.levels.z };
            for (int i = 0; i < 3; ++i) {
                float base = size.y * (0.80 + 0.05 * float(i));
                float amp = size.y * (0.015 + 0.15 * strengths[i]);
                float speed = 0.5 + 0.28 * float(i);
                float turns = 1.4 + 0.9 * float(i);
                float swing = sin(in.uv.x * turns * 2.0 * M_PI_F + time * speed) * 0.7
                            + sin(in.uv.x * turns * 4.6 * M_PI_F - time * speed * 1.4) * 0.3;
                float waveY = base - amp * swing;
                float cov = smoothstep(waveY - 1.0, waveY + 1.0, p.y);
                if (cov > 0.0001) {
                    float4 col = (i % 2 == 0) ? uniforms.primaryColor : uniforms.secondaryColor;
                    float a = (0.30 - 0.05 * float(i)) * col.a * cov;
                    compositeOver(outRgb, outA, col.rgb, a);
                }
            }
            return float4(outRgb, outA);
        }

        if (style == 3) {
            float side = max(size.x, size.y);
            float2 places[3] = {
                float2(0.18 + 0.05 * sin(time * 0.21), 0.82),
                float2(0.84, 0.28 + 0.06 * cos(time * 0.17)),
                float2(0.55 + 0.08 * cos(time * 0.13), 1.02)
            };
            float strengths[3] = {
                uniforms.levels.x + uniforms.levels.w * 0.12,
                uniforms.levels.y,
                uniforms.levels.z
            };
            float3 outRgb = float3(0.0);
            float outA = 0.0;
            for (int i = 0; i < 3; ++i) {
                float radius = max(1.0, side * (0.20 + 0.32 * strengths[i]));
                float2 center = size * places[i];
                float t = clamp(length(p - center) / radius, 0.0, 1.0);
                if (t < 1.0) {
                    float4 col = (i == 1) ? uniforms.secondaryColor : uniforms.primaryColor;
                    float a = 0.42 * (1.0 - t) * col.a;
                    compositeOver(outRgb, outA, col.rgb, a);
                }
            }
            return float4(outRgb, outA);
        }

        return float4(0.0);
    }
    """

    static func makeLibrary(device: MTLDevice) throws -> MTLLibrary {
        try device.makeLibrary(source: source, options: nil)
    }

    static func makePipelineState(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) throws -> MTLRenderPipelineState {
        let library = try makeLibrary(device: device)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "visualizerVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "visualizerFragment")
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = false
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }
}

@MainActor
private final class VisualizerMetalContext {
    static let shared: VisualizerMetalContext? = VisualizerMetalContext()

    static var isAvailable: Bool { shared != nil }

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let pipelineState: MTLRenderPipelineState

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue(),
              let pipelineState = try? VisualizerMetalShader.makePipelineState(device: device) else {
            return nil
        }
        self.device = device
        self.commandQueue = commandQueue
        self.pipelineState = pipelineState
    }
}

private struct VisualizerRenderSignature: Equatable {
    let style: VisualizerStyle
    let quantizedTime: Int64
    let moment: SoundMoment
    let primaryRGBA: SIMD4<Float>
    let secondaryRGBA: SIMD4<Float>
    let widthHalfPoints: Int
    let heightHalfPoints: Int
    let renderScale: CGFloat

    init(
        style: VisualizerStyle,
        time: TimeInterval,
        moment: SoundMoment,
        primaryRGBA: SIMD4<Float>,
        secondaryRGBA: SIMD4<Float>,
        boundsSize: CGSize,
        renderScale: CGFloat
    ) {
        self.style = style
        // `.bars` does not depend on wall-clock time; keep 0 so still frames never re-draw.
        self.quantizedTime = style == .bars ? 0 : Int64((time * 120.0).rounded())
        self.moment = moment
        self.primaryRGBA = primaryRGBA
        self.secondaryRGBA = secondaryRGBA
        self.widthHalfPoints = Int((boundsSize.width * 2.0).rounded())
        self.heightHalfPoints = Int((boundsSize.height * 2.0).rounded())
        self.renderScale = renderScale
    }
}

private final class VisualizerMTKView: MTKView {
    var currentRenderScale: CGFloat = 2.0 {
        didSet {
            guard currentRenderScale != oldValue else { return }
            syncDrawableSize(requestRedraw: true)
        }
    }

    var onBackingScaleChanged: ((CGFloat) -> Void)?
    var onLayoutSizeChanged: (() -> Void)?

    override init(frame frameRect: NSRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: device)
        configure()
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        wantsLayer = true
        layer?.isOpaque = false
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        isPaused = true
        enableSetNeedsDisplay = true
        autoResizeDrawable = false
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncDrawableSize(requestRedraw: true)
    }

    override func layout() {
        super.layout()
        syncDrawableSize(requestRedraw: true)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let backing = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        onBackingScaleChanged?(backing)
        syncDrawableSize(requestRedraw: true)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let backing = window?.backingScaleFactor {
            onBackingScaleChanged?(backing)
        }
        syncDrawableSize(requestRedraw: true)
    }

    func syncDrawableSize(requestRedraw: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let targetSize = CGSize(
            width: max(1, (bounds.width * currentRenderScale).rounded()),
            height: max(1, (bounds.height * currentRenderScale).rounded())
        )
        if drawableSize != targetSize {
            drawableSize = targetSize
            onLayoutSizeChanged?()
            if requestRedraw {
                setNeedsDisplay(bounds)
            }
        }
    }
}

private struct VisualizerMetalView: NSViewRepresentable {
    let style: VisualizerStyle
    let moment: SoundMoment
    let time: TimeInterval
    let primaryRGBA: SIMD4<Float>
    let secondaryRGBA: SIMD4<Float>
    let isPaused: Bool
    let targetInterval: TimeInterval

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> VisualizerMTKView {
        let metal = VisualizerMetalContext.shared
        let view = VisualizerMTKView(frame: .zero, device: metal?.device)
        view.delegate = context.coordinator
        context.coordinator.bind(view: view, metal: metal)
        return view
    }

    func updateNSView(_ nsView: VisualizerMTKView, context: Context) {
        context.coordinator.update(
            view: nsView,
            style: style,
            moment: moment,
            time: time,
            primaryRGBA: primaryRGBA,
            secondaryRGBA: secondaryRGBA,
            isPaused: isPaused,
            targetInterval: targetInterval
        )
    }

    @MainActor
    final class Coordinator: NSObject, MTKViewDelegate {
        private weak var view: VisualizerMTKView?
        private var metal: VisualizerMetalContext?
        private var renderScale = VisualizerRenderScale(backingScale: NSScreen.main?.backingScaleFactor ?? 2.0)

        private var style: VisualizerStyle = .off
        private var moment: SoundMoment = .silence
        private var time: TimeInterval = 0
        private var primaryRGBA: SIMD4<Float> = .zero
        private var secondaryRGBA: SIMD4<Float> = .zero
        private var targetInterval: TimeInterval = 1.0 / 60.0
        private var lastDrawnSignature: VisualizerRenderSignature?

        func bind(view: VisualizerMTKView, metal: VisualizerMetalContext?) {
            self.view = view
            self.metal = metal
            view.currentRenderScale = renderScale.currentScale
            view.onBackingScaleChanged = { [weak self, weak view] backing in
                guard let self else { return }
                self.renderScale.updateBackingScale(backing)
                view?.currentRenderScale = self.renderScale.currentScale
            }
            view.onLayoutSizeChanged = { [weak self] in
                self?.lastDrawnSignature = nil
            }
        }

        func update(
            view: VisualizerMTKView,
            style: VisualizerStyle,
            moment: SoundMoment,
            time: TimeInterval,
            primaryRGBA: SIMD4<Float>,
            secondaryRGBA: SIMD4<Float>,
            isPaused: Bool,
            targetInterval: TimeInterval
        ) {
            self.style = style
            self.moment = moment
            self.time = time
            self.primaryRGBA = primaryRGBA
            self.secondaryRGBA = secondaryRGBA
            self.targetInterval = targetInterval

            view.syncDrawableSize(requestRedraw: false)
            guard view.bounds.width > 1, view.bounds.height > 1 else { return }

            let signature = VisualizerRenderSignature(
                style: style,
                time: time,
                moment: moment,
                primaryRGBA: primaryRGBA,
                secondaryRGBA: secondaryRGBA,
                boundsSize: view.bounds.size,
                renderScale: renderScale.currentScale
            )

            // When paused or `.bars` has already drawn its still frame, emit zero redraws.
            if isPaused {
                return
            }
            guard signature != lastDrawnSignature else { return }
            view.setNeedsDisplay(view.bounds)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            lastDrawnSignature = nil
        }

        func draw(in view: MTKView) {
            guard let metal,
                  style != .off,
                  view.bounds.width > 1,
                  view.bounds.height > 1,
                  view.drawableSize.width >= 1,
                  view.drawableSize.height >= 1,
                  let drawable = view.currentDrawable,
                  let descriptor = view.currentRenderPassDescriptor,
                  let commandBuffer = metal.commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
                return
            }

            let encodeStart = CACurrentMediaTime()
            var uniforms = VisualizerUniforms.make(
                size: view.bounds.size,
                time: time,
                style: style,
                moment: moment,
                primaryColor: primaryRGBA,
                secondaryColor: secondaryRGBA
            )
            let bands = VisualizerUniforms.packedBands(from: moment.bands)

            encoder.setRenderPipelineState(metal.pipelineState)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<VisualizerUniforms>.stride, index: 0)
            bands.withUnsafeBytes { rawBuffer in
                if let baseAddress = rawBuffer.baseAddress {
                    encoder.setFragmentBytes(baseAddress, length: rawBuffer.count, index: 1)
                }
            }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()

            lastDrawnSignature = VisualizerRenderSignature(
                style: style,
                time: time,
                moment: moment,
                primaryRGBA: primaryRGBA,
                secondaryRGBA: secondaryRGBA,
                boundsSize: view.bounds.size,
                renderScale: renderScale.currentScale
            )

            let intervalBudget = targetInterval
            commandBuffer.addCompletedHandler { [weak self] completedBuffer in
                let gpuDuration = completedBuffer.gpuEndTime - completedBuffer.gpuStartTime
                let measured = gpuDuration > 0 ? gpuDuration : (CACurrentMediaTime() - encodeStart)
                Task { @MainActor [weak self] in
                    self?.handleFrameCompletion(duration: measured, targetInterval: intervalBudget)
                }
            }

            commandBuffer.present(drawable)
            commandBuffer.commit()
        }

        private func handleFrameCompletion(duration: TimeInterval, targetInterval: TimeInterval) {
            let previousScale = renderScale.currentScale
            let updatedScale = renderScale.recordFrame(duration: duration, targetInterval: targetInterval)
            if updatedScale != previousScale {
                view?.currentRenderScale = updatedScale
            }
        }
    }
}
#endif

struct VisualizerDrawing {
    let moment: SoundMoment
    let time: TimeInterval
    let colors: [Color]

    func draw(_ style: VisualizerStyle, in canvas: inout GraphicsContext, size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        switch style {
        case .off: break
        case .bars: drawBars(in: &canvas, size: size)
        case .waves: drawWaves(in: &canvas, size: size)
        case .glow: drawGlow(in: &canvas, size: size)
        }
    }

    /// The low notes in the middle and the high ones at both ends.
    private func drawBars(in canvas: inout GraphicsContext, size: CGSize) {
        let bands = moment.bands
        let count = bands.count * 2
        let step = size.width / CGFloat(count)
        let width = max(2, step * 0.58)
        let tallest = size.height * 0.34
        var path = Path()
        for index in 0..<count {
            let band = index < bands.count ? bands.count - 1 - index : index - bands.count
            let height = max(width, CGFloat(bands[band]) * tallest)
            path.addRoundedRect(
                in: CGRect(x: (CGFloat(index) + 0.5) * step - width / 2, y: size.height - height, width: width, height: height + width),
                cornerSize: CGSize(width: width / 2, height: width / 2)
            )
        }
        canvas.fill(path, with: .linearGradient(
            Gradient(colors: [colors[1].opacity(0.75), colors[0].opacity(0.4)]),
            startPoint: CGPoint(x: 0, y: size.height - tallest), endPoint: CGPoint(x: 0, y: size.height)
        ))
    }

    private func drawWaves(in canvas: inout GraphicsContext, size: CGSize) {
        let strengths = [moment.bass, moment.mid, moment.treble].map(CGFloat.init)
        for (index, strength) in strengths.enumerated() {
            let base = size.height * (0.80 + 0.05 * CGFloat(index))
            let height = size.height * (0.015 + 0.15 * strength)
            let speed = 0.5 + 0.28 * Double(index)
            let turns = 1.4 + 0.9 * Double(index)
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height))
            let points = 64
            for point in 0...points {
                let share = Double(point) / Double(points)
                let swing = sin(share * turns * 2 * .pi + time * speed) * 0.7
                    + sin(share * turns * 4.6 * .pi - time * speed * 1.4) * 0.3
                path.addLine(to: CGPoint(x: size.width * share, y: base - height * swing))
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
            canvas.fill(path, with: .color(colors[index % 2].opacity(0.30 - 0.05 * Double(index))))
        }
    }

    /// Soft light that swells with the song. It never flashes: the beat moves its size, not its strength.
    private func drawGlow(in canvas: inout GraphicsContext, size: CGSize) {
        let side = max(size.width, size.height)
        let lights: [(place: UnitPoint, strength: Float, color: Color)] = [
            (UnitPoint(x: 0.18 + 0.05 * sin(time * 0.21), y: 0.82), moment.bass + moment.beat * 0.12, colors[0]),
            (UnitPoint(x: 0.84, y: 0.28 + 0.06 * cos(time * 0.17)), moment.mid, colors[1]),
            (UnitPoint(x: 0.55 + 0.08 * cos(time * 0.13), y: 1.02), moment.treble, colors[0])
        ]
        for light in lights {
            let radius = side * (0.20 + 0.32 * CGFloat(light.strength))
            let center = CGPoint(x: size.width * light.place.x, y: size.height * light.place.y)
            canvas.fill(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .radialGradient(
                    Gradient(colors: [light.color.opacity(0.42), light.color.opacity(0)]),
                    center: center, startRadius: 0, endRadius: radius
                )
            )
        }
    }
}

private struct SongListening: ViewModifier {
    let isActive: Bool
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: isActive, initial: true) { _, isActive in
                isActive ? MusicPulse.shared.start(id) : MusicPulse.shared.stop(id)
            }
            .onDisappear { MusicPulse.shared.stop(id) }
    }
}

extension View {
    /// Keeps the song's sound within reach of `MusicPulse` while this is on screen.
    func listensToSong(_ isActive: Bool = true) -> some View { modifier(SongListening(isActive: isActive)) }
}
