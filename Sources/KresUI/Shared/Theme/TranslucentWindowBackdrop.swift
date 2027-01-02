import SwiftUI

/// Semi-transparent main window backdrop that stays translucent while smoothly
/// shifting its ambient color wash to match the currently playing song's artwork palette.
struct SongReactiveTranslucentBackdrop: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let hasTrack = appState.engine.currentTrack != nil
        let useTranslucent = appState.translucentWindowEnabled && !reduceTransparency && AppFeature.seeThroughWindow.isAvailable()
        // Higher backdropTransparency => more see-through (lighter veil); lower => deeper tint
        let seeThrough = min(max(appState.backdropTransparency, 0.15), 0.85)
        let darkVeilOpacity = 0.72 - (seeThrough * 0.48) // 0.65 down to ~0.31
        let colorWashStrength = appState.songReactiveBackdropEnabled && hasTrack
            ? (0.34 - (seeThrough * 0.14)) // ~0.22 to ~0.32 — rich color, still semi-transparent
            : 0.0

        ZStack {
            WindowBackdrop(isTranslucent: useTranslucent)

            if useTranslucent {
                // Soft dark readability veil so text stays legible over bright wallpapers
                Color.black.opacity(darkVeilOpacity)
                    .ignoresSafeArea()

                // Song-reactive semi-transparent ambient color wash
                if appState.songReactiveBackdropEnabled && hasTrack {
                    ZStack {
                        LinearGradient(
                            colors: [
                                appState.palette.accent.opacity(colorWashStrength * 1.05),
                                appState.palette.secondaryAccent.opacity(colorWashStrength * 0.80),
                                (appState.palette.meshColors.last ?? appState.palette.accent).opacity(colorWashStrength * 0.65)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        RadialGradient(
                            colors: [
                                appState.palette.accent.opacity(colorWashStrength * 0.90),
                                Color.clear
                            ],
                            center: .topLeading,
                            startRadius: 20,
                            endRadius: 680
                        )

                        RadialGradient(
                            colors: [
                                appState.palette.secondaryAccent.opacity(colorWashStrength * 0.75),
                                Color.clear
                            ],
                            center: .bottomTrailing,
                            startRadius: 20,
                            endRadius: 640
                        )
                    }
                    .drawingGroup()
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            } else {
                // Solid fallback when Reduce Transparency or Translucent Backdrop is disabled
                RushTheme.baseBackground
                    .ignoresSafeArea()

                if appState.songReactiveBackdropEnabled && hasTrack {
                    LinearGradient(
                        colors: [
                            appState.palette.accent.opacity(0.18),
                            appState.palette.secondaryAccent.opacity(0.10),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .ignoresSafeArea()
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.9), value: appState.palette)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.35), value: hasTrack)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.2), value: appState.backdropTransparency)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.25), value: appState.translucentWindowEnabled)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.25), value: appState.songReactiveBackdropEnabled)
    }
}
