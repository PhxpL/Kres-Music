#if os(macOS)
import AppKit
import RushCore
import SwiftUI

@MainActor
final class MiniPlayerWindowController {
    static let shared = MiniPlayerWindowController()

    private var panel: NSPanel?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func toggle(appState: AppState) {
        if let panel, panel.isVisible {
            panel.orderOut(nil)
            appState.isMiniPlayerVisible = false
        } else {
            show(appState: appState)
        }
    }

    func show(appState: AppState) {
        if let panel {
            panel.orderFrontRegardless()
            appState.isMiniPlayerVisible = true
            return
        }

        let contentView = MiniPlayerRootView()
            .environment(appState)
            .preferredColorScheme(.dark)

        let hosting = NSHostingView(rootView: contentView)
        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 356, height: 132),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newPanel.titleVisibility = .hidden
        newPanel.titlebarAppearsTransparent = true
        newPanel.isMovableByWindowBackground = true
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.level = appState.customization.miniPlayerAlwaysOnTop ? .floating : .normal
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.standardWindowButton(.closeButton)?.isHidden = true
        newPanel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        newPanel.standardWindowButton(.zoomButton)?.isHidden = true
        newPanel.contentView = hosting

        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.maxX - 356 - 24,
                y: visible.minY + 24
            )
            newPanel.setFrameOrigin(origin)
        }

        newPanel.orderFrontRegardless()
        self.panel = newPanel
        appState.isMiniPlayerVisible = true
    }

    func hide(appState: AppState) {
        panel?.orderOut(nil)
        appState.isMiniPlayerVisible = false
    }

    func updateCompactHeight(isCompact: Bool, animated: Bool) {
        guard let panel else { return }
        let targetHeight: CGFloat = isCompact ? 92 : 132
        var frame = panel.frame
        guard abs(frame.size.height - targetHeight) > 0.5 else { return }
        frame.size.height = targetHeight
        panel.setFrame(frame, display: true, animate: animated)
    }
}

/// Live-tracks `AppState` theme & accessibility environment keys inside the cached `NSPanel`.
private struct MiniPlayerRootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        MiniPlayerContentView()
            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
    }
}

private struct MiniPlayerContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    @State private var isHovering = false
    @State private var isCompactStrip = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        VStack(spacing: 10) {
            HStack(spacing: 12) {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 12, targetSize: 56)
                    .frame(width: 56, height: 56)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                    .shadow(color: .black.opacity(0.32), radius: 6, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        if engine.currentTrack?.isExplicit == true {
                            ExplicitBadge(style: .compact)
                        }

                        if appState.isPrivateSession {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                                .iconHelp("Private Session Active")
                        }
                    }

                    Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "KresMusic")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.70))
                        .lineLimit(1)

                    // Compact transport controls (monochrome + single prominent play/pause per Apple HIG Liquid Glass)
                    HStack(spacing: 6) {
                        HStack(spacing: 6) {
                            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Previous") {
                                engine.previous()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Circle())
                            }

                            RustGlassInnerButton(
                                kind: .prominent(hasTrack ? appState.accentFill : Color.white.opacity(0.22)),
                                shape: .circle,
                                help: engine.isPlaying ? "Pause" : "Play"
                            ) {
                                engine.togglePlayPause()
                            } label: {
                                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Circle())
                            }

                            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Next") {
                                engine.next()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Circle())
                            }
                        }
                        .environment(\.layoutDirection, .leftToRight)

                        if let track = engine.currentTrack {
                            let liked = appState.isTrackLiked(track.id)
                            RustGlassInnerButton(
                                kind: liked ? .filled : .subtle,
                                shape: .circle,
                                help: liked ? "Unlike" : "Like"
                            ) {
                                appState.toggleLike(track: track)
                                RushHaptics.alignment()
                            } label: {
                                Image(systemName: liked ? "heart.fill" : "heart")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(liked ? appState.accent : .white.opacity(0.76))
                                    .frame(width: 26, height: 26)
                                    .contentShape(Circle())
                            }
                        }

                        Spacer(minLength: 4)

                        // VoiceOver has no pointer to bring these buttons out with.
                        if isHovering || isVoiceOverOn {
                            RustGlassInnerButton(kind: .subtle, shape: .circle, help: isCompactStrip ? "Show Scrubber" : "Compact Strip") {
                                let nextCompact = !isCompactStrip
                                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                                    isCompactStrip = nextCompact
                                }
                                MiniPlayerWindowController.shared.updateCompactHeight(isCompact: nextCompact, animated: !reduceMotion)
                            } label: {
                                Image(systemName: isCompactStrip ? "chevron.down" : "chevron.up")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Circle())
                            }

                            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Show Main Window") {
                                MainWindow.show()
                            } label: {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Circle())
                            }

                            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Close Mini Player") {
                                MiniPlayerWindowController.shared.hide(appState: appState)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Circle())
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }

            // Droplet scrubber (collapsible into compact strip, isolated from parent body on 4Hz position ticks)
            // Also gated on `appState.isMiniPlayerVisible` so hidden panels stop 4Hz `engine.position` evaluation
            // while preserving `@State private var isCompactStrip` across hide/show.
            if !isCompactStrip && appState.isMiniPlayerVisible {
                MiniPlayerScrubberRow(
                    engine: engine,
                    accent: hasTrack ? appState.accent : .white.opacity(0.7),
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 344)
        .rustGlassMaterial(
            hasTrack ? .regular : .clear,
            in: shape,
            tint: hasTrack ? appState.palette.subtleGlassTint : nil,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .trackpadSwipeSkip(
            enabled: hasTrack && appState.customization.miniPlayerSwipeToSkip,
            reduceMotion: reduceMotion,
            onNext: { engine.next() },
            onPrevious: { engine.previous() }
        )
        .scrollWheelVolume(
            volume: Binding(
                get: { engine.volume },
                set: { if appState.customization.miniPlayerScrollVolume { engine.volume = $0 } }
            )
        )
        .onAppear {
            if appState.customization.miniPlayerCompactDefault && !isCompactStrip {
                isCompactStrip = true
                MiniPlayerWindowController.shared.updateCompactHeight(isCompact: true, animated: false)
            }
        }
        .padding(6)
        .onHover { hovering in
            withAnimation(reduceMotion ? .easeOut(duration: 0.14) : .snappy(duration: 0.22)) {
                isHovering = hovering
            }
        }
    }
}

private struct MiniPlayerScrubberRow: View {
    let engine: DualDeckAudioEngine
    let accent: Color
    let reduceTransparencyOverride: Bool
    let reduceMotionOverride: Bool

    @State private var isDraggingSeek = false
    @State private var dragPosition: TimeInterval = 0

    var body: some View {
        let dur = max(1.0, engine.duration)
        let displayedPos = isDraggingSeek ? dragPosition : engine.position
        HStack(spacing: 8) {
            Text(formatTimeDuration(displayedPos))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.68))

            RustGlassDropletSlider(
                value: Binding(
                    get: { displayedPos },
                    set: { dragPosition = $0 }
                ),
                range: 0...dur,
                scale: 0.72,
                accent: accent,
                reduceTransparencyOverride: reduceTransparencyOverride,
                reduceMotionOverride: reduceMotionOverride,
                onEditingChanged: { editing in
                    if editing {
                        dragPosition = engine.position
                        isDraggingSeek = true
                    } else {
                        engine.seek(to: dragPosition)
                        isDraggingSeek = false
                    }
                }
            )
            .accessibilityLabel("Playback Position")

            PlayerRemainingTimeButton(
                position: displayedPos,
                duration: engine.duration,
                playbackRate: Double(engine.playbackRate),
                font: .system(size: 10, weight: .medium),
                foregroundColor: .white.opacity(0.68)
            )
        }
    }
}
#endif
