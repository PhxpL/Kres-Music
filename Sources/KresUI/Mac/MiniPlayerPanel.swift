#if os(macOS)
import AppKit
import RushCore
import SwiftUI

@MainActor
final class MiniPlayerWindowController {
    static let shared = MiniPlayerWindowController()

    private static let cardSize = NSSize(width: 284, height: 284)
    private static let stripSize = NSSize(width: 356, height: 98)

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

        let initialSize = appState.customization.miniPlayerCompactDefault ? Self.stripSize : Self.cardSize
        let contentView = MiniPlayerRootView()
            .environment(appState)
            .preferredColorScheme(.dark)

        let hosting = NSHostingView(rootView: contentView)
        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: initialSize),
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
                x: visible.maxX - initialSize.width - 24,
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

    func updateAlwaysOnTop(_ alwaysOnTop: Bool) {
        panel?.level = alwaysOnTop ? .floating : .normal
    }

    func updateCompactHeight(isCompact: Bool, animated: Bool) {
        guard let panel else { return }
        let target = isCompact ? Self.stripSize : Self.cardSize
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
        .padding(6)
    }

    // MARK: - Square Artwork Card (272×272)

    private func squareArtworkCard(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let useArtTransition = appState.customization.artTransition && !reduceMotion
        let isPinned = appState.customization.miniPlayerAlwaysOnTop

        return ZStack {
            // Base fill + full-bleed artwork with optional crossfade transition
            RushTheme.baseBackground
            ZStack {
                ArtworkImage(
                    url: engine.currentTrack?.highResArtworkURL ?? engine.currentTrack?.mediumArtworkURL,
                    cornerRadius: 0,
                    targetSize: 272
                )
                .id(useArtTransition ? (engine.currentTrack?.id ?? "idle") : "static")
                .transition(.opacity)
            }
            .frame(width: 272, height: 272)
            .clipped()
            .animation(useArtTransition ? .easeInOut(duration: 0.35) : nil, value: engine.currentTrack?.id)

            // Top & bottom readability scrims
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(0.46), Color.black.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 64)

                Spacer(minLength: 0)

                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.0), location: 0.0),
                        .init(color: Color.black.opacity(0.54), location: 0.28),
                        .init(color: Color.black.opacity(0.84), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 152)
            }
            .allowsHitTesting(false)

            // Foreground controls overlay
            VStack(spacing: 0) {
                // Top bar
                HStack(spacing: 5) {
                    // Top-left capsule: Collapse strip | Pin Always On Top
                    HStack(spacing: 1) {
                        miniChromeButton(
                            symbol: "rectangle.compress.vertical",
                            help: "Compact Strip",
                            isActive: false
                        ) {
                            toggleCompactStrip()
                        }

                        Rectangle()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 0.75, height: 12)

                        miniChromeButton(
                            symbol: isPinned ? "pin.fill" : "pin",
                            help: isPinned ? "Unpin Mini Player" : "Keep Always on Top",
                            isActive: isPinned
                        ) {
                            let next = !appState.customization.miniPlayerAlwaysOnTop
                            appState.customization.miniPlayerAlwaysOnTop = next
                            MiniPlayerWindowController.shared.updateAlwaysOnTop(next)
                            RushHaptics.alignment()
                        }
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.28), in: Capsule())
                    .rustGlassMaterial(.clear, in: Capsule(), tint: nil, interactive: false, reduceTransparency: reduceTransparency, castsShadow: false)

                    Spacer(minLength: 4)

                    // Top-right grouped capsule: Lyrics | Queue | AirPlay | Volume
                    HStack(spacing: 1) {
                        miniChromeButton(
                            symbol: "quote.bubble",
                            help: "Lyrics",
                            isActive: appState.sidePanel == .lyrics
                        ) {
                            MainWindow.show()
                            appState.toggleSidePanel(.lyrics)
                        }

                        miniChromeButton(
                            symbol: "list.bullet",
                            help: "Queue",
                            isActive: appState.sidePanel == .queue
                        ) {
                            MainWindow.show()
                            appState.toggleSidePanel(.queue)
                        }

                        AirPlayRoutePickerView(
                            activeTint: appState.accent,
                            buttonTint: .white.opacity(0.88)
                        )
                        .frame(width: 22, height: 22)
                        .iconHelp("AirPlay Audio Output")

                        miniChromeButton(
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
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.28), in: Capsule())
                    .rustGlassMaterial(.clear, in: Capsule(), tint: nil, interactive: false, reduceTransparency: reduceTransparency, castsShadow: false)

                    // Close button
                    miniChromeButton(
                        symbol: "xmark",
                        help: "Close Mini Player",
                        isActive: false,
                        weight: .bold
                    ) {
                        MiniPlayerWindowController.shared.hide(appState: appState)
                    }
                    .frame(width: 26, height: 26)
                    .background(Color.black.opacity(0.28), in: Circle())
                    .rustGlassMaterial(.clear, in: Circle(), tint: nil, interactive: false, reduceTransparency: reduceTransparency, castsShadow: false)
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)

                Spacer(minLength: 0)

                // Bottom scrim overlay: metadata + actions, scrubber, transport
                VStack(spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                if engine.currentTrack?.isExplicit == true {
                                    ExplicitBadge(style: .compact)
                                }

                                if appState.isPrivateSession {
                                    Image(systemName: "eye.slash.fill")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.76))
                                        .help("Private Session Active")
                                }
                            }

                            Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "KresMusic")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.78))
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
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(liked ? appState.accent : .white.opacity(0.86))
                                    .symbolEffect(.bounce, value: liked && !reduceMotion)
                                    .contentTransition(.symbolEffect(.replace))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(RushPressStyle(pressedScale: 0.92))
                            .iconHelp(liked ? "Unlike" : "Like")

                            Menu {
                                TrackContextMenu(track: track, queue: engine.queue)
                                Divider()
                                Button("Show Main Window", systemImage: "macwindow") {
                                    MainWindow.show()
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.86))
                                    .frame(width: 24, height: 24)
                                    .contentShape(Circle())
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .frame(width: 24, height: 24)
                            .iconHelp("More Options")
                        }
                    }

                    MiniPlayerScrubberRow(
                        engine: engine,
                        accent: hasTrack ? appState.accent : .white.opacity(0.75),
                        reduceTransparencyOverride: appState.reduceTransparencyOverride,
                        reduceMotionOverride: appState.reduceMotionOverride
                    )

                    // Shuffle | Prev | Play/Pause | Next | Repeat
                    HStack(spacing: 12) {
                        Button {
                            engine.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(engine.isShuffleEnabled ? appState.accent : .white.opacity(0.78))
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.92))
                        .iconHelp("Shuffle")
                        .accessibilityAddTraits(engine.isShuffleEnabled ? .isSelected : [])

                        Button {
                            engine.previous()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.92))
                        .iconHelp("Previous")

                        Button {
                            engine.togglePlayPause()
                        } label: {
                            Group {
                                if engine.isLoading {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                        .contentTransition(.symbolEffect(.replace))
                                        .offset(x: engine.isPlaying ? 0 : 1)
                                }
                            }
                            .frame(width: 36, height: 36)
                            .background(hasTrack ? appState.accentFill : Color.white.opacity(0.24), in: Circle())
                            .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.93))
                        .disabled(!hasTrack)
                        .iconHelp(engine.isPlaying ? "Pause" : "Play")

                        Button {
                            engine.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.92))
                        .iconHelp("Next")

                        Button {
                            engine.cycleRepeatMode()
                        } label: {
                            Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.78) : appState.accent)
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.92))
                        .iconHelp("Repeat")
                        .accessibilityValue(engine.repeatMode.spokenValue)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .frame(width: 272, height: 272)
        .clipShape(shape)
        .rushHairlineBorder(shape, color: RushTheme.strongHairline)
        .shadow(color: .black.opacity(0.36), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mini Player")
    }

    // MARK: - Compact Strip Mode (344×86)

    private func compactStripView(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let useArtTransition = appState.customization.artTransition && !reduceMotion
        let isPinned = appState.customization.miniPlayerAlwaysOnTop

        return HStack(spacing: 12) {
            ZStack {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 12, targetSize: 56)
                    .id(useArtTransition ? (engine.currentTrack?.id ?? "idle") : "static")
                    .transition(.opacity)
            }
            .frame(width: 56, height: 56)
            .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
            .shadow(color: .black.opacity(0.32), radius: 6, y: 3)
            .animation(useArtTransition ? .easeInOut(duration: 0.35) : nil, value: engine.currentTrack?.id)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if engine.currentTrack?.isExplicit == true {
                        ExplicitBadge(style: .compact)
                    }
                }

                Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "KresMusic")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)

                HStack(spacing: 5) {
                    HStack(spacing: 4) {
                        RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Previous") {
                            engine.previous()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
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
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }

                        RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Next") {
                            engine.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)

                    Spacer(minLength: 4)

                    RustGlassInnerButton(
                        kind: isPinned ? .filled : .subtle,
                        shape: .circle,
                        help: isPinned ? "Unpin Mini Player" : "Keep Always on Top"
                    ) {
                        let next = !appState.customization.miniPlayerAlwaysOnTop
                        appState.customization.miniPlayerAlwaysOnTop = next
                        MiniPlayerWindowController.shared.updateAlwaysOnTop(next)
                        RushHaptics.alignment()
                    } label: {
                        Image(systemName: isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isPinned ? appState.accent : .white.opacity(0.82))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Expand Mini Player") {
                        toggleCompactStrip()
                    } label: {
                        Image(systemName: "rectangle.expand.vertical")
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
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 344, height: 86)
        .rustGlassMaterial(
            hasTrack ? .regular : .clear,
            in: shape,
            tint: hasTrack ? appState.palette.subtleGlassTint : nil,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
    }

    private func toggleCompactStrip() {
        let nextCompact = !isCompactStrip
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
            isCompactStrip = nextCompact
        }
        MiniPlayerWindowController.shared.updateCompactHeight(isCompact: nextCompact, animated: !reduceMotion)
    }

    private func miniChromeButton(
        symbol: String,
        help: LocalizedStringKey,
        isActive: Bool,
        weight: Font.Weight = .semibold,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: weight))
                .foregroundStyle(isActive ? appState.accent : .white.opacity(0.90))
                .frame(width: 22, height: 22)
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
        HStack(spacing: 7) {
            Text(formatTimeDuration(displayedPos))
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.76))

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
                font: .system(size: 9.5, weight: .medium),
                foregroundColor: .white.opacity(0.76)
            )
        }
    }
}
#endif
