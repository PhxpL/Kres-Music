import SwiftUI

/// Rich album-artwork 3x3 MeshGradient backdrop for Immersive Now Playing.
/// Uses smooth state transitions without high-frequency CPU polling, plus a dark contrast floor for >4.5:1 lyric legibility.
struct ArtworkMeshBackdrop: View {
    let palette: ArtworkPalette
    let isPlaying: Bool
    /// The colors are following a moving cover, so they must not trail behind it.
    var followsVideo = false
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @Environment(\.rushBatterySaver) private var isBatterySaver

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride || isBatterySaver }

    var body: some View {
        ZStack {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    SIMD2(0.0, 0.0), SIMD2(0.5, 0.0), SIMD2(1.0, 0.0),
                    SIMD2(0.0, 0.48), SIMD2(isPlaying && !reduceMotion ? 0.54 : 0.48, 0.50), SIMD2(1.0, 0.52),
                    SIMD2(0.0, 1.0), SIMD2(0.5, 1.0), SIMD2(1.0, 1.0)
                ],
                colors: palette.meshColors,
                smoothsColors: true
            )
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: followsVideo ? 0.25 : 0.65), value: palette)
            .animation(reduceMotion ? nil : .easeInOut(duration: 1.0), value: isPlaying)

            // Subtle dark contrast veil so white lyrics and Liquid Glass edges stay razor-sharp
            Color.black.opacity(0.24)
        }
        .ignoresSafeArea()
    }
}
