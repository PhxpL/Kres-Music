#if os(macOS)
import AppKit
import RushCore
import SwiftUI

@MainActor
final class MiniPlayerWindowController {
    static let shared = MiniPlayerWindowController()

    // Window frames include 12pt margin on each side so soft drop shadows render cleanly
    // inside a borderless transparent panel without macOS adding a system window bezel.
    private static let shadowInset: CGFloat = 12
    fileprivate static let cardBodySize = NSSize(width: 272, height: 272)
    fileprivate static let stripBodySize = NSSize(width: 380, height: 72)

    private static var cardPanelSize: NSSize {
        NSSize(width: cardBodySize.width + shadowInset * 2, height: cardBodySize.height + shadowInset * 2)
    }
    private static var stripPanelSize: NSSize {
        NSSize(width: stripBodySize.width + shadowInset * 2, height: stripBodySize.height + shadowInset * 2)
    }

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
            panel.level = appState.customization.miniPlayerAlwaysOnTop ? .floating : .normal
            panel.orderFrontRegardless()
            appState.isMiniPlayerVisible = true
            return
        }

        let initialSize = appState.customization.miniPlayerCompactDefault ? Self.stripPanelSize : Self.cardPanelSize
        let contentView = MiniPlayerRootView()
            .environment(appState)
            .preferredColorScheme(.dark)

        let hosting = DraggableMiniPlayerHostingView(rootView: contentView)
        // Borderless panel prevents macOS from drawing a metallic titled-window bezel around the card.
        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        newPanel.isMovableByWindowBackground = true
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.level = appState.customization.miniPlayerAlwaysOnTop ? .floating : .normal
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.contentView = hosting

        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.maxX - initialSize.width - 16,
                y: visible.minY + 16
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

    func updateAlwaysOnTop(_ alwaysOnTop: Bool) {
        panel?.level = alwaysOnTop ? .floating : .normal
    }

    func updateCompactHeight(isCompact: Bool, animated: Bool) {
        guard let panel else { return }
        let target = isCompact ? Self.stripPanelSize : Self.cardPanelSize
        var frame = panel.frame
        guard abs(frame.size.width - target.width) > 0.5 || abs(frame.size.height - target.height) > 0.5 else { return }
        // Anchor the bottom-right corner so toggling modes feels stationary.
        let right = frame.maxX
        let bottom = frame.minY
        frame.size = target
        frame.origin = NSPoint(x: right - target.width, y: bottom)
        panel.setFrame(frame, display: true, animate: animated)
    }
}

/// Enables dragging a borderless `NSPanel` from any non-interactive area of its SwiftUI content.
private final class DraggableMiniPlayerHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
}

private struct MiniPlayerDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

/// Live-tracks `AppState` theme & accessibility environment keys inside the cached `NSPanel`.
private struct MiniPlayerRootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        MiniPlayerContentView()
            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            .environment(\.rushDataSaver, appState.isDataSaverActive)
            .environment(\.rushBatterySaver, appState.isBatterySaverActive)
    }
}

private struct MiniPlayerContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var isCompactStrip = false
    @State private var showVolumePopover = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        Group {
            if isCompactStrip {
                compactStripView(engine: engine, hasTrack: hasTrack)
            } else {
                squareArtworkCard(engine: engine, hasTrack: hasTrack)
            }
        }
        .padding(12)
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
        .onChange(of: appState.customization.miniPlayerAlwaysOnTop) { _, alwaysOnTop in
            MiniPlayerWindowController.shared.updateAlwaysOnTop(alwaysOnTop)
        }
        .onAppear {
            MiniPlayerWindowController.shared.updateAlwaysOnTop(appState.customization.miniPlayerAlwaysOnTop)
            if appState.customization.miniPlayerCompactDefault && !isCompactStrip {
                isCompactStrip = true
                MiniPlayerWindowController.shared.updateCompactHeight(isCompact: true, animated: false)
            }
        }
    }

    // MARK: - Square Artwork Card (272×272)

    private func squareArtworkCard(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let size = MiniPlayerWindowController.cardBodySize
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let useArtTransition = appState.customization.artTransition && !reduceMotion
        let isPinned = appState.customization.miniPlayerAlwaysOnTop

        return ZStack {
            Color(white: 0.06)

            // Full-bleed edge-to-edge artwork with smooth crossfade on track change.
            ZStack {
                ArtworkImage(
                    url: engine.currentTrack?.highResArtworkURL ?? engine.currentTrack?.mediumArtworkURL,
                    cornerRadius: 0,
                    targetSize: 272
                )
                .id(useArtTransition ? (engine.currentTrack?.id ?? "idle") : "static")
                .transition(.opacity)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .animation(useArtTransition ? .easeInOut(duration: 0.35) : nil, value: engine.currentTrack?.id)

            // Top and deep bottom readability scrims so white text reads clearly over bright covers.
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(0.55), Color.black.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 62)

                Spacer(minLength: 0)

                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.0), location: 0.0),
                        .init(color: Color.black.opacity(0.52), location: 0.24),
                        .init(color: Color.black.opacity(0.84), location: 0.62),
                        .init(color: Color.black.opacity(0.95), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 170)
            }
            .allowsHitTesting(false)

            // Drag handle covers the artwork and empty card surface behind interactive buttons/slider.
            MiniPlayerDragHandle()
                .frame(width: size.width, height: size.height)

            // Foreground controls overlay
            VStack(spacing: 0) {
                // Balanced 5-button top bar (28×28 circular hit targets)
                HStack(spacing: 6) {
                    miniCircleButton(
                        symbol: "rectangle.compress.vertical",
                        help: "Compact Strip",
                        isActive: false
                    ) {
                        toggleCompactStrip()
                    }

                    miniCircleButton(
                        symbol: isPinned ? "pin.fill" : "pin",
                        help: isPinned ? "Unpin Mini Player" : "Keep Always on Top",
                        isActive: isPinned
                    ) {
                        togglePin()
                    }

                    Spacer(minLength: 8)

                    Menu {
                        if let track = engine.currentTrack {
                            TrackContextMenu(track: track, queue: engine.queue)
                            Divider()
                        }
                        Button("Lyrics", systemImage: "quote.bubble") {
                            MainWindow.show()
                            appState.toggleSidePanel(.lyrics)
                        }
                        Button("Queue", systemImage: "list.bullet") {
                            MainWindow.show()
                            appState.toggleSidePanel(.queue)
                        }
                        Button("Show Main Window", systemImage: "macwindow") {
                            MainWindow.show()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .frame(width: 28, height: 28)
                            .background(Color.black.opacity(0.42), in: Circle())
                            .overlay {
                                Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                            }
                            .contentShape(Circle())
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .frame(width: 28, height: 28)
                    .iconHelp("More Options")

                    miniCircleButton(
                        symbol: engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        help: "Volume",
                        isActive: showVolumePopover
                    ) {
                        showVolumePopover.toggle()
                    }
                    .popover(isPresented: $showVolumePopover, arrowEdge: .bottom) {
                        PlayerVolumePopover()
                            .environment(appState)
                    }

                    miniCircleButton(
                        symbol: "xmark",
                        help: "Close Mini Player",
                        isActive: false,
                        weight: .bold
                    ) {
                        MiniPlayerWindowController.shared.hide(appState: appState)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)

                Spacer(minLength: 0)

                // Metadata, scrubber, and transport controls
                VStack(spacing: 10) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                if engine.currentTrack?.isExplicit == true {
                                    ExplicitBadge(style: .compact)
                                }

                                if appState.isPrivateSession {
                                    Image(systemName: "eye.slash.fill")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.78))
                                        .help("Private Session Active")
                                }
                            }

                            Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "KresMusic")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.80))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        if let track = engine.currentTrack {
                            let liked = appState.isTrackLiked(track.id)
                            Button {
                                appState.toggleLike(track: track)
                                RushHaptics.alignment()
                            } label: {
                                Image(systemName: liked ? "heart.fill" : "heart")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(liked ? appState.accent : .white.opacity(0.88))
                                    .symbolEffect(.bounce, value: liked && !reduceMotion)
                                    .contentTransition(.symbolEffect(.replace))
                                    .frame(width: 28, height: 28)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(RushPressStyle(pressedScale: 0.90))
                            .iconHelp(liked ? "Unlike" : "Like")
                        }
                    }

                    // Gated on `isMiniPlayerVisible` so hidden panels stop 4Hz `engine.position` evaluation.
                    if appState.isMiniPlayerVisible {
                        MiniPlayerScrubberRow(
                            engine: engine,
                            accent: hasTrack ? appState.accent : .white.opacity(0.80),
                            reduceTransparencyOverride: appState.reduceTransparencyOverride,
                            reduceMotionOverride: appState.reduceMotionOverride
                        )
                    }

                    HStack(spacing: 14) {
                        Button {
                            engine.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(engine.isShuffleEnabled ? appState.accent : .white.opacity(0.76))
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.90))
                        .iconHelp("Shuffle")
                        .accessibilityAddTraits(engine.isShuffleEnabled ? .isSelected : [])

                        Button {
                            engine.previous()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.90))
                        .iconHelp("Previous")

                        Button {
                            engine.togglePlayPause()
                        } label: {
                            Group {
                                if engine.isLoading {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                        .contentTransition(.symbolEffect(.replace))
                                        .offset(x: engine.isPlaying ? 0 : 1)
                                }
                            }
                            .frame(width: 40, height: 40)
                            .background(hasTrack ? appState.accentFill : Color.white.opacity(0.24), in: Circle())
                            .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.92))
                        .disabled(!hasTrack)
                        .iconHelp(engine.isPlaying ? "Pause" : "Play")

                        Button {
                            engine.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.90))
                        .iconHelp("Next")

                        Button {
                            engine.cycleRepeatMode()
                        } label: {
                            Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.76) : appState.accent)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.90))
                        .iconHelp("Repeat")
                        .accessibilityValue(engine.repeatMode.spokenValue)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mini Player")
    }

    // MARK: - Compact Strip Mode (380×72 single-line bar)

    private func compactStripView(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let size = MiniPlayerWindowController.stripBodySize
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let useArtTransition = appState.customization.artTransition && !reduceMotion
        let isPinned = appState.customization.miniPlayerAlwaysOnTop

        return HStack(spacing: 11) {
            ZStack {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 10, targetSize: 48)
                    .id(useArtTransition ? (engine.currentTrack?.id ?? "idle") : "static")
                    .transition(.opacity)
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
            }
            .animation(useArtTransition ? .easeInOut(duration: 0.35) : nil, value: engine.currentTrack?.id)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if engine.currentTrack?.isExplicit == true {
                        ExplicitBadge(style: .compact)
                    }
                }

                Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "KresMusic")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                Button {
                    engine.previous()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.90))
                .iconHelp("Previous")

                Button {
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(hasTrack ? appState.onAccent : .white)
                        .contentTransition(.symbolEffect(.replace))
                        .offset(x: engine.isPlaying ? 0 : 1)
                        .frame(width: 34, height: 34)
                        .background(hasTrack ? appState.accentFill : Color.white.opacity(0.22), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.92))
                .disabled(!hasTrack)
                .iconHelp(engine.isPlaying ? "Pause" : "Play")

                Button {
                    engine.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.90))
                .iconHelp("Next")
            }
            .environment(\.layoutDirection, .leftToRight)

            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(width: 0.75, height: 28)

            HStack(spacing: 2) {
                stripIconButton(
                    symbol: isPinned ? "pin.fill" : "pin",
                    help: isPinned ? "Unpin Mini Player" : "Keep Always on Top",
                    isActive: isPinned
                ) {
                    togglePin()
                }

                stripIconButton(
                    symbol: "rectangle.expand.vertical",
                    help: "Expand Mini Player",
                    isActive: false
                ) {
                    toggleCompactStrip()
                }

                stripIconButton(
                    symbol: "xmark",
                    help: "Close Mini Player",
                    isActive: false,
                    weight: .bold
                ) {
                    MiniPlayerWindowController.shared.hide(appState: appState)
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(width: size.width, height: size.height)
        .background {
            ZStack {
                if reduceTransparency {
                    Color(white: 0.11)
                } else {
                    Color(white: 0.10).opacity(0.84)
                    if appState.followsSongColor {
                        appState.palette.subtleGlassTint.opacity(0.35)
                    }
                }
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.42), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mini Player")
    }

    private func toggleCompactStrip() {
        let nextCompact = !isCompactStrip
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
            isCompactStrip = nextCompact
        }
        MiniPlayerWindowController.shared.updateCompactHeight(isCompact: nextCompact, animated: !reduceMotion)
    }

    private func togglePin() {
        let next = !appState.customization.miniPlayerAlwaysOnTop
        appState.customization.miniPlayerAlwaysOnTop = next
        MiniPlayerWindowController.shared.updateAlwaysOnTop(next)
        RushHaptics.alignment()
    }

    private func miniCircleButton(
        symbol: String,
        help: LocalizedStringKey,
        isActive: Bool,
        weight: Font.Weight = .semibold,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: weight))
                .foregroundStyle(isActive ? appState.onAccent : .white.opacity(0.92))
                .frame(width: 28, height: 28)
                .background(
                    isActive ? appState.accentFill : Color.black.opacity(0.42),
                    in: Circle()
                )
                .overlay {
                    Circle().strokeBorder(Color.white.opacity(isActive ? 0.24 : 0.14), lineWidth: 0.5)
                }
                .contentShape(Circle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.90))
        .iconHelp(help)
    }

    private func stripIconButton(
        symbol: String,
        help: LocalizedStringKey,
        isActive: Bool,
        weight: Font.Weight = .semibold,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: weight))
                .foregroundStyle(isActive ? appState.accent : .white.opacity(0.76))
                .frame(width: 26, height: 26)
                .background(
                    isActive ? appState.accent.opacity(0.18) : Color.clear,
                    in: Circle()
                )
                .contentShape(Circle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.90))
        .iconHelp(help)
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
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.80))

            RustGlassDropletSlider(
                value: Binding(
                    get: { displayedPos },
                    set: { dragPosition = $0 }
                ),
                range: 0...dur,
                scale: 0.68,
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
                font: .system(size: 10.5, weight: .medium),
                foregroundColor: .white.opacity(0.80)
            )
        }
    }
}
#endif
