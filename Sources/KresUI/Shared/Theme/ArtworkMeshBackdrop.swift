import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Rich album-artwork 3x3 MeshGradient backdrop for Immersive Now Playing.
/// Uses cached perceptual OKLCH palette crossfades at 12–24 fps that pause when settled or occluded,
/// plus a dark contrast floor for >4.5:1 lyric legibility.
struct ArtworkMeshBackdrop: View {
    let palette: ArtworkPalette
    let isPlaying: Bool
    /// The colors are following a moving cover, so they must not trail behind it.
    var followsVideo = false

    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @Environment(\.rushBatterySaver) private var isBatterySaver

    @State private var fromOklch: [OklchColor]
    @State private var toOklch: [OklchColor]
    @State private var toPalette: ArtworkPalette
    @State private var transitionStart: Date = .distantPast
    @State private var transitionTiming = AsymmetricTiming(
        forwardDuration: 0.65,
        reverseDuration: 0.65,
        forwardCurve: .easeInOut,
        reverseCurve: .easeInOut
    )
    @State private var isTransitioning = false
    @State private var transitionToken = 0
    @State private var isWindowVisible = true

    init(palette: ArtworkPalette, isPlaying: Bool, followsVideo: Bool = false) {
        self.palette = palette
        self.isPlaying = isPlaying
        self.followsVideo = followsVideo
        let initialEnv = EnvironmentValues()
        let initialOklch = palette.meshColors.map { OklchColor(color: $0, in: initialEnv) }
        _fromOklch = State(initialValue: initialOklch)
        _toOklch = State(initialValue: initialOklch)
        _toPalette = State(initialValue: palette)
    }

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride || isBatterySaver }

    private var frameInterval: TimeInterval {
        reduceMotion ? (1.0 / 12.0) : (1.0 / 24.0)
    }

    private var activeTiming: AsymmetricTiming {
        let duration: TimeInterval = reduceMotion ? 0.15 : (followsVideo ? 0.25 : 0.65)
        let curve: AsymmetricTiming.Curve = reduceMotion ? .easeOut : .easeInOut
        return AsymmetricTiming(
            forwardDuration: duration,
            reverseDuration: duration,
            forwardCurve: curve,
            reverseCurve: curve
        )
    }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: frameInterval, paused: !isTransitioning || !isWindowVisible)) { context in
                let elapsed = context.date.timeIntervalSince(transitionStart)
                let settled = !isTransitioning || transitionTiming.isComplete(elapsed: elapsed, isForward: true)
                let progress = settled ? 1.0 : transitionTiming.progress(elapsed: elapsed, isForward: true)
                let colors = settled
                    ? toPalette.meshColors
                    : interpolatedMeshColors(from: fromOklch, to: toOklch, t: progress)

                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        SIMD2(0.0, 0.0), SIMD2(0.5, 0.0), SIMD2(1.0, 0.0),
                        SIMD2(0.0, 0.48), SIMD2(isPlaying && !reduceMotion ? 0.54 : 0.48, 0.50), SIMD2(1.0, 0.52),
                        SIMD2(0.0, 1.0), SIMD2(0.5, 1.0), SIMD2(1.0, 1.0)
                    ],
                    colors: colors,
                    smoothsColors: true
                )
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.0), value: isPlaying)
            }

            // Subtle dark contrast veil so white lyrics and Liquid Glass edges stay razor-sharp
            Color.black.opacity(0.24)
        }
        #if os(macOS)
        .background {
            WindowOcclusionObserver(isVisible: $isWindowVisible)
                .allowsHitTesting(false)
        }
        #endif
        .ignoresSafeArea()
        .onAppear {
            let resolved = palette.meshColors.map { OklchColor(color: $0, in: environment) }
            toOklch = resolved
            if !isTransitioning {
                fromOklch = resolved
            }
        }
        .onChange(of: palette) { _, newPalette in
            guard newPalette != toPalette else { return }
            let now = Date()
            if isTransitioning {
                let currentProgress = transitionTiming.progress(
                    elapsed: now.timeIntervalSince(transitionStart),
                    isForward: true
                )
                if currentProgress >= 1.0 {
                    fromOklch = toOklch
                } else {
                    let count = min(fromOklch.count, toOklch.count)
                    fromOklch = (0..<count).map { index in
                        OklchColor.lerp(fromOklch[index], toOklch[index], t: currentProgress, in: .oklch)
                    }
                }
            } else {
                fromOklch = toOklch
            }
            toPalette = newPalette
            toOklch = newPalette.meshColors.map { OklchColor(color: $0, in: environment) }
            transitionTiming = activeTiming
            transitionStart = now
            isTransitioning = true
            transitionToken &+= 1
        }
        .task(id: transitionToken) {
            guard isTransitioning else { return }
            let duration = transitionTiming.duration(isForward: true)
            if duration > 0 {
                try? await Task.sleep(for: .seconds(duration))
            }
            guard !Task.isCancelled else { return }
            isTransitioning = false
        }
        .onDisappear {
            isTransitioning = false
        }
    }

    private func interpolatedMeshColors(from start: [OklchColor], to end: [OklchColor], t: Double) -> [Color] {
        guard !t.isNaN, t > 0 else {
            return start.isEmpty ? toPalette.meshColors : start.map(\.swiftUIColor)
        }
        if t >= 1 { return toPalette.meshColors }
        let count = min(start.count, end.count)
        guard count > 0 else { return toPalette.meshColors }
        return (0..<count).map { index in
            OklchColor.lerp(start[index], end[index], t: t, in: .oklch).swiftUIColor
        }
    }
}

#if os(macOS)
private struct WindowOcclusionObserver: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> OcclusionTrackingNSView {
        let view = OcclusionTrackingNSView()
        let binding = _isVisible
        view.onOcclusionChange = { visible in
            Task { @MainActor in
                if binding.wrappedValue != visible {
                    binding.wrappedValue = visible
                }
            }
        }
        return view
    }

    func updateNSView(_ nsView: OcclusionTrackingNSView, context: Context) {
        let binding = _isVisible
        nsView.onOcclusionChange = { visible in
            Task { @MainActor in
                if binding.wrappedValue != visible {
                    binding.wrappedValue = visible
                }
            }
        }
    }
}

private final class OcclusionTrackingNSView: NSView {
    var onOcclusionChange: ((Bool) -> Void)?
    private weak var observedWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let observedWindow {
            NotificationCenter.default.removeObserver(
                self,
                name: NSWindow.didChangeOcclusionStateNotification,
                object: observedWindow
            )
            self.observedWindow = nil
        }
        guard let window else {
            onOcclusionChange?(true)
            return
        }
        observedWindow = window
        onOcclusionChange?(window.occlusionState.contains(.visible))
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleOcclusionStateDidChange),
            name: NSWindow.didChangeOcclusionStateNotification,
            object: window
        )
    }

    @objc private func handleOcclusionStateDidChange(_ notification: Notification) {
        let visible = window?.occlusionState.contains(.visible) ?? true
        onOcclusionChange?(visible)
    }

    isolated deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
#endif
