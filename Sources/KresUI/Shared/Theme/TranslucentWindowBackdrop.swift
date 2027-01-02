import SwiftUI

/// Configures the host window material and renders a tiny GPU-stretched `32x32` ambient mesh
/// backdrop that shifts smoothly with the currently playing track's artwork palette.
struct SongReactiveTranslucentBackdrop: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let hasTrack = appState.engine.currentTrack != nil
        let effectiveMode = appState.effectiveWindowMaterialMode(reduceTransparency: reduceTransparency)
        let darkVeilOpacity = WindowMaterialMode.darkVeilOpacity(for: appState.backdropTransparency)
        let colorWashOpacity = WindowMaterialMode.ambientWashOpacity(
            for: appState.backdropTransparency,
            hasTrack: hasTrack,
            reactiveEnabled: appState.songReactiveBackdropEnabled
        )

        ZStack {
            WindowBackdrop(
                isTranslucent: effectiveMode.requiresNonOpaqueWindow,
                showsFullWindowBlur: effectiveMode.usesFullWindowBlur
            )

            if effectiveMode.usesFullWindowBlur {
                // Soft dark readability veil so text stays legible over bright wallpapers.
                Color.black.opacity(darkVeilOpacity)
                    .ignoresSafeArea()

                if colorWashOpacity > 0 {
                    TinyAmbientMeshView(palette: appState.palette)
                        .opacity(colorWashOpacity)
                        .transition(.opacity)
                }
            } else if effectiveMode == .solid {
                // Solid opaque base for zero behind-window blending.
                RushTheme.baseBackground
                    .ignoresSafeArea()

                if appState.songReactiveBackdropEnabled && hasTrack {
                    TinyAmbientMeshView(palette: appState.palette)
                        .opacity(0.68)
                        .transition(.opacity)
                }
            } else {
                // Chrome Glass: chrome regions mount their own scoped blur; keep root clear
                // while RootSplitView paints an opaque surface strictly behind the scrolling feed.
                Color.clear
                    .ignoresSafeArea()
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.9), value: appState.palette)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.35), value: hasTrack)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.2), value: appState.backdropTransparency)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.25), value: effectiveMode)
        .animation(reduceMotion ? .linear(duration: 0.1) : .easeOut(duration: 0.25), value: appState.songReactiveBackdropEnabled)
    }
}

/// Opaque background placed behind the scrolling content area in `Solid` and `Chrome Glass` modes
/// so macOS WindowServer skips desktop blur re-compositing on every scroll frame.
struct OpaqueContentBackdrop: View {
    let palette: ArtworkPalette
    let showsSongTint: Bool
    var reduceMotion: Bool = false

    var body: some View {
        ZStack {
            RushTheme.baseBackground

            if showsSongTint {
                TinyAmbientMeshView(palette: palette)
                    .opacity(0.72)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.9), value: palette)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.35), value: showsSongTint)
    }
}
