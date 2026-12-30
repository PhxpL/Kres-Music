import SwiftUI

/// Rich album-artwork 3x3 MeshGradient backdrop for Immersive Now Playing.
/// Uses perceptual OKLCH palette crossfades that pause once settled for zero idle ticks,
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

    @State private var fromPalette: ArtworkPalette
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

    init(palette: ArtworkPalette, isPlaying: Bool, followsVideo: Bool = false) {
        self.palette = palette
        self.isPlaying = isPlaying
        self.followsVideo = followsVideo
        _fromPalette = State(initialValue: palette)
        _toPalette = State(initialValue: palette)
    }

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride || isBatterySaver }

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
            TimelineView(.animation(paused: !isTransitioning)) { context in
                let elapsed = context.date.timeIntervalSince(transitionStart)
                let settled = !isTransitioning || transitionTiming.isComplete(elapsed: elapsed, isForward: true)
                let progress = settled ? 1.0 : transitionTiming.progress(elapsed: elapsed, isForward: true)
                let colors = settled
                    ? toPalette.meshColors
                    : interpolatedMeshColors(from: fromPalette, to: toPalette, t: progress)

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
        .ignoresSafeArea()
        .onChange(of: palette) { _, newPalette in
            guard newPalette != toPalette else { return }
            let now = Date()
            if isTransitioning {
                let currentProgress = transitionTiming.progress(
                    elapsed: now.timeIntervalSince(transitionStart),
                    isForward: true
                )
                fromPalette = currentProgress >= 1.0
                    ? toPalette
                    : fromPalette.interpolated(to: toPalette, t: currentProgress, in: .oklch, environment: environment)
            } else {
                fromPalette = toPalette
            }
            toPalette = newPalette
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

    private func interpolatedMeshColors(from start: ArtworkPalette, to end: ArtworkPalette, t: Double) -> [Color] {
        guard !t.isNaN, t > 0 else { return start.meshColors }
        if t >= 1 { return end.meshColors }
        let count = min(start.meshColors.count, end.meshColors.count)
        guard count > 0 else { return end.meshColors }
        return (0..<count).map { index in
            Color.lerp(
                start.meshColors[index],
                end.meshColors[index],
                t: t,
                in: .oklch,
                environment: environment
            )
        }
    }
}
