import AppKit
import SwiftUI

/// Configures the host `NSWindow` for true macOS semi-transparent behind-window vibrancy.
struct TranslucentWindowConfigurator: NSViewRepresentable {
    let isTranslucent: Bool

    func makeNSView(context: Context) -> NSView {
        let view = ConfiguratorView()
        view.isTranslucent = isTranslucent
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? ConfiguratorView else { return }
        view.isTranslucent = isTranslucent
        view.applyWindowStyle()
    }

    private final class ConfiguratorView: NSView {
        var isTranslucent: Bool = true
        private var lastAppliedTranslucent: Bool?
        private var doubleClickMonitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            lastAppliedTranslucent = nil
            applyWindowStyle()
            installTitlebarDoubleClickMonitor()
        }

        isolated deinit {
            if let monitor = doubleClickMonitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        private func installTitlebarDoubleClickMonitor() {
            guard doubleClickMonitor == nil else { return }
            doubleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                guard let self,
                      event.clickCount == 2,
                      let window = self.window,
                      event.window === window,
                      !window.styleMask.contains(.fullScreen),
                      event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else {
                    return event
                }

                let topBandHeight: CGFloat = 52
                let yFromTop = window.frame.height - event.locationInWindow.y
                guard yFromTop >= 0 && yFromTop <= topBandHeight else {
                    return event
                }

                // Skip interactive toolbar/window buttons so double-clicking a button never zooms the window.
                if let hitView = window.contentView?.superview?.hitTest(event.locationInWindow),
                   hitView is NSButton || hitView is NSSegmentedControl || hitView is NSTextField || hitView is NSSlider {
                    return event
                }

                window.zoom(nil)
                return nil
            }
        }

        func applyWindowStyle() {
            guard let window else { return }
            guard lastAppliedTranslucent != isTranslucent else { return }
            lastAppliedTranslucent = isTranslucent
            if isTranslucent {
                window.isOpaque = false
                window.backgroundColor = .clear
            } else {
                window.isOpaque = true
                window.backgroundColor = NSColor(RushTheme.baseBackground)
            }
        }
    }
}

/// Real GPU-accelerated macOS behind-window vibrancy (`NSVisualEffectView`).
struct NativeBehindWindowBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != blendingMode {
            nsView.blendingMode = blendingMode
        }
        if nsView.state != .active {
            nsView.state = .active
        }
    }
}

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
        let useTranslucent = appState.translucentWindowEnabled && !reduceTransparency
        // Higher backdropTransparency => more see-through (lighter veil); lower => deeper tint
        let seeThrough = min(max(appState.backdropTransparency, 0.15), 0.85)
        let darkVeilOpacity = 0.72 - (seeThrough * 0.48) // 0.65 down to ~0.31
        let colorWashStrength = appState.songReactiveBackdropEnabled && hasTrack
            ? (0.34 - (seeThrough * 0.14)) // ~0.22 to ~0.32 — rich color, still semi-transparent
            : 0.0

        ZStack {
            TranslucentWindowConfigurator(isTranslucent: useTranslucent)
                .frame(width: 0, height: 0)

            if useTranslucent {
                NativeBehindWindowBlur(material: .hudWindow, blendingMode: .behindWindow)
                    .ignoresSafeArea()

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
