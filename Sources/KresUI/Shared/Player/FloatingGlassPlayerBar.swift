import RushCore
import SwiftUI

enum PlayerBarLayoutTier: Equatable, Sendable {
    case ultraCompact
    case compact
    case medium
    case wide

    var isCompact: Bool { self == .compact || self == .ultraCompact }
    var sideMargin: CGFloat { isCompact ? 12 : 20 }

    /// From the width of the page and not of the bar. The bar's margins depend on the layout, so a layout
    /// chosen from the bar's own width could change that width and flip back and forth without end.
    init(pageWidth: CGFloat) {
        if pageWidth < 454 {
            self = .ultraCompact
        } else if pageWidth < 820 {
            self = .compact
        } else if pageWidth < 1120 {
            self = .medium
        } else {
            self = .wide
        }
    }
}

extension RepeatMode {
    var spokenValue: Text {
        switch self {
        case .off: Text("Off")
        case .all: Text("All")
        case .one: Text("One")
        }
    }
}

/// The player bar. While the page scrolls down it becomes a slim pill in the top corner, or on a phone in
/// the sidebar: one piece of glass that changes shape, with the cover travelling along and the controls
/// fading over.
struct FloatingGlassPlayerBar: View {
    static let topMargin: CGFloat = 8

    /// The player below the page, full or small, ends this far from the safe area, which is near the edge
    /// of the screen itself.
    static func bottomGap(safeAreaBottom: CGFloat) -> CGFloat {
        safeAreaBottom > 0 ? 10 - safeAreaBottom : topMargin
    }

    /// How much lower that is than the player above the home indicator would be.
    static func sink(safeAreaBottom: CGFloat) -> CGFloat { topMargin - bottomGap(safeAreaBottom: safeAreaBottom) }

    /// On a Mac the medium bar has room for shuffle, repeat, AirPlay, Mini Player and volume from this
    /// page width on. The default window's page is about 984 wide.
    nonisolated static func mediumShowsAll(pageWidth: CGFloat, isTouch: Bool) -> Bool {
        !isTouch && pageWidth >= 940
    }

    nonisolated static func titleRoom(pageWidth: CGFloat) -> CGFloat { pageWidth >= 1400 ? 320 : 210 }

    /// The height pages leave free for the full bar.
    static func room(barHeight: CGFloat) -> CGFloat { barHeight + topMargin + 10 }

    /// Beside the lyrics or queue panel, not on top of it, but never off a narrow page.
    static func pillTrailing(pageWidth: CGFloat, margin: CGFloat, panelWidth: CGFloat) -> CGFloat {
        let furthest = pageWidth - PlayerPill.metrics(.top).size.width - margin
        return min(margin + panelWidth, max(margin, furthest))
    }

    static func shapeChange(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.86)
    }

    let namespace: Namespace.ID
    /// Height of the full bar, so the window can keep room for it.
    @Binding var barHeight: CGFloat
    /// Told to the page, for the player below it.
    var sink: Binding<CGFloat> = .constant(0)
    var place = PlayerBarPlace.top
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var showAudioControlsPopover = false
    @State private var layoutTier: PlayerBarLayoutTier = .wide
    @State private var mediumShowsAll = false
    @State private var titleRoom: CGFloat = 210
    @State private var showVolumePopover = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    private var isCompact: Bool { layoutTier.isCompact }
    private var sideMargin: CGFloat { layoutTier.sideMargin }

    var body: some View {
        GeometryReader { area in
            let isSmall = appState.isPlayerBarSmall
            let fullWidth = max(0, area.size.width - sideMargin * 2)
            let pillSize = PlayerPill.metrics(place).size
            let size = isSmall ? pillSize : CGSize(width: fullWidth, height: barHeight)
            let panelWidth = isSmall && appState.sidePanel != nil ? RushTheme.sidePanelWidth + 16 : 0

            if place == .bottom, !isSmall {
                // The page has faded out below the bar, so a touch there must not play a song nobody sees.
                Color.black.opacity(0.001)
                    .frame(height: Self.topMargin + area.safeAreaInsets.bottom)
                    .onTapGesture {}
                    .accessibilityHidden(true)
                    .offset(y: area.size.height - Self.topMargin)
            }

            surface(isSmall: isSmall, fullWidth: fullWidth, size: size)
                // Player controls keep their order in right-to-left languages too.
                .environment(\.layoutDirection, .leftToRight)
                .modifier(PlayerBarPosition(
                    place: place,
                    trailing: isSmall && place == .top
                        ? Self.pillTrailing(pageWidth: area.size.width, margin: sideMargin, panelWidth: panelWidth)
                        : sideMargin,
                    bottom: Self.bottomGap(safeAreaBottom: area.safeAreaInsets.bottom)
                ))
                .animation(Self.shapeChange(reduceMotion: reduceMotion), value: isSmall)
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset in
            sink.wrappedValue = place == .bottom ? Self.sink(safeAreaBottom: inset) : 0
        }
        .onGeometryChange(for: PlayerBarLayoutTier.self) { PlayerBarLayoutTier(pageWidth: $0.size.width) } action: { layoutTier = $0 }
        .onGeometryChange(for: Bool.self) {
            Self.mediumShowsAll(pageWidth: $0.size.width, isTouch: SystemDevice.isTouch)
        } action: { mediumShowsAll = $0 }
        .onGeometryChange(for: CGFloat.self) { Self.titleRoom(pageWidth: $0.size.width) } action: { titleRoom = $0 }
    }

    private func surface(isSmall: Bool, fullWidth: CGFloat, size: CGSize) -> some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil
        let effectiveMode = appState.effectiveWindowMaterialMode(reduceTransparency: reduceTransparency)
        let barOpaque = reduceTransparency || effectiveMode == .solid
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let pill = PlayerPill.metrics(place)
        // The corner that stays put, or nearly so.
        let corner: Alignment = place == .top ? .topTrailing : .bottomTrailing

        return GlassEffectContainer(spacing: isCompact ? 10 : 14) {
            Color.black.opacity(0.001)
                .frame(width: size.width, height: size.height)
                .contentShape(shape)
                // Stops clicks from reaching the page. A click beside the pill's buttons opens the full bar.
                .onTapGesture { appState.showFullPlayerBar() }
                // Laid out at full width all along, so nothing inside moves while the glass changes shape.
                .overlay(alignment: corner) {
                    fullBar(engine: engine, hasTrack: hasTrack)
                        .frame(width: fullWidth)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
                        .modifier(PlayerBarFade(isShown: !isSmall, reduceMotion: reduceMotion))
                }
                // Kept at the edge where the pill ends up, so its buttons do not slide in with the glass.
                .overlay(alignment: corner) {
                    PlayerPill(metrics: pill)
                        .frame(width: pill.size.width, height: pill.size.height)
                        .modifier(PlayerBarFade(isShown: isSmall, reduceMotion: reduceMotion))
                }
                .overlay(alignment: .topLeading) {
                    cover(track: engine.currentTrack, isSmall: isSmall)
                }
                .clipShape(shape)
                .rustGlassMaterial(
                    .regular,
                    in: shape,
                    tint: barOpaque ? nil : (hasTrack && appState.followsSongColor ? appState.palette.subtleGlassTint : nil),
                    interactive: false,
                    reduceTransparency: barOpaque,
                    castsShadow: true
                )
                .animation(reduceMotion ? .easeOut(duration: 0.18) : .easeInOut(duration: 0.65), value: appState.palette)
                .trackpadSwipeSkip(
                    enabled: hasTrack && !isSmall,
                    reduceMotion: reduceMotion,
                    onNext: { engine.next() },
                    onPrevious: { engine.previous() }
                )
                .glassEffectID("playerSurface", in: namespace)
        }
    }

    /// The cover belongs to both shapes. The buttons under it take the clicks.
    private func cover(track: Track?, isSmall: Bool) -> some View {
        let pill = PlayerPill.metrics(place)
        let side = isSmall ? pill.coverSize : barCoverSize
        let shape = RoundedRectangle(cornerRadius: isSmall ? side / 2 : 10, style: .circular)
        return ArtworkImage(url: track?.mediumArtworkURL, cornerRadius: 0, targetSize: 54)
            .frame(width: side, height: side)
            .clipShape(shape)
            .rushHairlineBorder(shape, color: RushTheme.strongHairline)
            .shadow(color: .black.opacity(0.30), radius: 7, y: 3)
            .background {
                PlayerPillProgressRing(engine: appState.engine, accent: appState.accent)
                    .padding(-4)
                    .modifier(PlayerBarFade(isShown: isSmall, reduceMotion: reduceMotion))
            }
            .padding(.leading, isSmall ? pill.coverInset : (isCompact ? 14 : 20))
            .padding(.top, isSmall ? pill.coverInset : (isCompact ? 10 : max(0, (barHeight - side) / 2)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var barCoverSize: CGFloat { isCompact ? 44 : 54 }

    private func fullBar(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let isUltraCompact = layoutTier == .ultraCompact
        let isMedium = layoutTier == .medium

        return Group {
            if isCompact {
                VStack(spacing: 10) {
                    HStack(spacing: isUltraCompact ? 6 : 10) {
                        trackInfoCluster(engine: engine, hasTrack: hasTrack, isCompact: true)
                        Spacer(minLength: 4)
                        transportCluster(engine: engine, hasTrack: hasTrack, showSecondary: false)
                        compactUtilityCluster(track: engine.currentTrack, showSidePanelButtons: !isUltraCompact)
                    }
                    // With no song there is nothing to seek, and the page gets the room.
                    if hasTrack { scrubber(engine: engine, hasTrack: hasTrack) }
                }
            } else {
                HStack(spacing: isMedium ? 12 : 18) {
                    trackInfoCluster(engine: engine, hasTrack: hasTrack, isCompact: false)
                    transportCluster(engine: engine, hasTrack: hasTrack, showSecondary: !isMedium || mediumShowsAll)
                    scrubber(engine: engine, hasTrack: hasTrack)
                    wideUtilityCluster(
                        engine: engine,
                        hasTrack: hasTrack,
                        showVolumeSlider: !isMedium && !appState.customization.hideVolumeBar,
                        showExtraIcons: !isMedium || mediumShowsAll,
                        showVolumeButton: isMedium && mediumShowsAll && !appState.customization.hideVolumeBar
                    )
                }
            }
        }
        .padding(.horizontal, isCompact ? 14 : 20)
        .padding(.vertical, isCompact ? 10 : 12)
    }

    private func scrubber(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        PlayerBarScrubberCluster(
            engine: engine,
            hasTrack: hasTrack,
            accent: hasTrack ? appState.accent : .white.opacity(0.75),
            reduceTransparencyOverride: appState.reduceTransparencyOverride,
            reduceMotionOverride: appState.reduceMotionOverride
        )
    }

    @ViewBuilder
    private func trackInfoCluster(engine: DualDeckAudioEngine, hasTrack: Bool, isCompact: Bool) -> some View {
        HStack(spacing: isCompact ? 8 : 10) {
            Button {
                guard hasTrack else { return }
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    appState.isNowPlayingExpanded = true
                }
            } label: {
                HStack(spacing: isCompact ? 10 : 14) {
                    // The travelling cover is drawn over this spot.
                    Color.clear
                        .frame(width: barCoverSize, height: barCoverSize)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            title(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                                .font(.kres(isCompact ? 13 : 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if engine.currentTrack?.isExplicit == true {
                                ExplicitBadge(style: .compact)
                            }
                            if appState.isPrivateSession {
                                Image(systemName: "eye.slash.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.78))
                                    .iconHelp("Private Session Active")
                            }
                        }
                        Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? String(localized: "Pick a song to start"))
                            .font(.kres(isCompact ? 11.5 : 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .id(engine.currentTrack?.id ?? "idle")
                    .transition(.opacity)
                    .animation(reduceMotion ? .easeOut(duration: 0.14) : .easeInOut(duration: 0.26), value: engine.currentTrack?.id)
                    .frame(minWidth: isCompact ? 52 : 100, maxWidth: isCompact ? 190 : titleRoom, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.985))

            if let track = engine.currentTrack, !isCompact {
                likeButton(track: track)

                Menu {
                    TrackContextMenu(track: track, queue: engine.queue)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                        .fingerSized()
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .frame(width: 32, height: 32)
                .iconHelp("More Options")
            }
        }
    }

    @ViewBuilder
    private func title(_ text: String) -> some View {
        if SystemDevice.isTouch {
            ScrollingTitle(text: text, reduceMotion: reduceMotion)
        } else {
            Text(text)
        }
    }

    private func likeButton(track: Track) -> some View {
        let liked = appState.isTrackLiked(track.id)
        return RustGlassInnerButton(
            kind: liked ? .filled : .subtle,
            shape: .circle,
            help: liked ? "Unlike" : "Like"
        ) {
            appState.toggleLike(track: track)
        } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.system(size: isCompact ? 13 : 14, weight: .semibold))
                .foregroundStyle(liked ? appState.accent : .white.opacity(0.78))
                .symbolEffect(.bounce, value: liked && !reduceMotion)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
    }

    @ViewBuilder
    private func transportCluster(engine: DualDeckAudioEngine, hasTrack: Bool, showSecondary: Bool) -> some View {
        let config = RushHoldSeekButton(
            helpText: "Previous (Hold to Rewind)",
            onTap: { engine.previous() },
            onHoldStep: { engine.seekBy(-4) },
            label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
        )
        let nextSeek = RushHoldSeekButton(
            helpText: "Next (Hold to Fast-Forward)",
            onTap: { engine.next() },
            onHoldStep: { engine.seekBy(4) },
            label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
        )
        HStack(spacing: showSecondary ? 6 : 4) {
            if showSecondary { shuffleButton(engine: engine) }
            config
            playPauseButton(engine: engine, hasTrack: hasTrack)
            nextSeek
            if showSecondary { repeatButton(engine: engine) }
        }
    }

    private func shuffleButton(engine: DualDeckAudioEngine) -> some View {
        RustGlassInnerButton(kind: engine.isShuffleEnabled ? .filled : .subtle, shape: .circle, help: "Shuffle") {
            engine.toggleShuffle()
        } label: {
            Image(systemName: "shuffle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(engine.isShuffleEnabled ? appState.accent : .white.opacity(0.76))
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .accessibilityAddTraits(engine.isShuffleEnabled ? .isSelected : [])
    }

    private func playPauseButton(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        RustGlassInnerButton(
            kind: .prominent(hasTrack ? appState.accentFill : Color.white.opacity(0.22)),
            shape: .rounded(12),
            help: engine.isPlaying ? "Pause" : "Play"
        ) {
            engine.togglePlayPause()
        } label: {
            playPauseIcon(engine: engine, hasTrack: hasTrack)
        }
        .disabled(!hasTrack)
    }

    private func repeatButton(engine: DualDeckAudioEngine) -> some View {
        RustGlassInnerButton(kind: engine.repeatMode == .off ? .subtle : .filled, shape: .circle, help: "Repeat") {
            engine.cycleRepeatMode()
        } label: {
            Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.76) : appState.accent)
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .accessibilityValue(engine.repeatMode.spokenValue)
    }

    @ViewBuilder
    private func playPauseIcon(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        Group {
            if engine.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(hasTrack ? appState.onAccent : .white)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .frame(width: 40, height: 36)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func compactUtilityCluster(track: Track?, showSidePanelButtons: Bool) -> some View {
        let hasTrack = track != nil
        HStack(spacing: 4) {
            if showSidePanelButtons {
                if let track { likeButton(track: track) }

                SidePanelButton(mode: .lyrics, iconSize: 13, size: 32)

                SidePanelButton(mode: .queue, iconSize: 13, size: 32)
            }

            fullScreenExpandButton(hasTrack: hasTrack, iconSize: 12, buttonSize: 32)
        }
    }

    @ViewBuilder
    private func wideUtilityCluster(
        engine: DualDeckAudioEngine,
        hasTrack: Bool,
        showVolumeSlider: Bool,
        showExtraIcons: Bool,
        showVolumeButton: Bool
    ) -> some View {
        HStack(spacing: 6) {
            if showExtraIcons {
                AirPlayRoutePickerView(activeTint: appState.accent, buttonTint: .white.opacity(0.80))
                    .frame(width: SystemDevice.isTouch ? 44 : 28, height: SystemDevice.isTouch ? 44 : 28)
                    .iconHelp("AirPlay Audio Output")
            }

            audioLabsButton(engine: engine)

            if showExtraIcons, AppFeature.miniPlayer.isAvailable() {
                RustGlassInnerButton(kind: appState.isMiniPlayerVisible ? .filled : .subtle, shape: .circle, help: "Mini Player") {
                    appState.toggleMiniPlayer()
                } label: {
                    Image(systemName: "pip")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(appState.isMiniPlayerVisible ? appState.accent : .white.opacity(0.78))
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
            }

            SidePanelButton(mode: .lyrics, iconSize: 14, size: 34)
            SidePanelButton(mode: .queue, iconSize: 14, size: 34)

            if showVolumeButton { volumePopoverButton(engine: engine) }
            if showVolumeSlider { inlineVolumeSlider(engine: engine) }

            fullScreenExpandButton(hasTrack: hasTrack, iconSize: 13, buttonSize: 34)
        }
    }

    private func audioLabsButton(engine: DualDeckAudioEngine) -> some View {
        let isProcessing = engine.dspSettings.isAnyProcessingActive
        let iconColor: Color = isProcessing ? appState.accent : (showAudioControlsPopover ? .white : .white.opacity(0.78))
        return RustGlassInnerButton(
            kind: (showAudioControlsPopover || isProcessing) ? .filled : .subtle,
            shape: .circle,
            help: "Audio Labs"
        ) {
            showAudioControlsPopover.toggle()
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .popover(isPresented: $showAudioControlsPopover) {
            AudioQuickControlsPopover()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
    }

    private func volumePopoverButton(engine: DualDeckAudioEngine) -> some View {
        RustGlassInnerButton(kind: showVolumePopover ? .filled : .subtle, shape: .circle, help: "Volume") {
            showVolumePopover.toggle()
        } label: {
            Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .scrollWheelVolume(volume: Binding(get: { engine.volume }, set: { engine.volume = $0 }))
        .popover(isPresented: $showVolumePopover) { PlayerVolumePopover().environment(appState) }
    }

    private func inlineVolumeSlider(engine: DualDeckAudioEngine) -> some View {
        HStack(spacing: 6) {
            Button {
                engine.toggleMute()
                RushHaptics.alignment()
            } label: {
                Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .fingerSized()
            }
            .buttonStyle(.plain)
            .iconHelp(engine.volume == 0 ? "Unmute" : "Mute")

            RustGlassDropletSlider(
                value: Binding(
                    get: { Double(engine.volume) },
                    set: { newVal in
                        let oldVal = Double(engine.volume)
                        engine.volume = Float(newVal)
                        RushHaptics.fireIfCrossedDetent(from: oldVal, to: newVal, detents: [0.0, 0.5, 1.0])
                    }
                ),
                range: 0...1,
                scale: 0.78,
                accent: .white,
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride
            )
            .accessibilityLabel("Volume")
            .frame(width: 78)
        }
        .padding(.leading, 2)
        .scrollWheelVolume(volume: Binding(get: { engine.volume }, set: { engine.volume = $0 }))
    }

    private func fullScreenExpandButton(hasTrack: Bool, iconSize: CGFloat, buttonSize: CGFloat) -> some View {
        RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Full-Screen Player") {
            guard hasTrack else { return }
            withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) { appState.isNowPlayingExpanded = true }
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(.white.opacity(hasTrack ? 0.85 : 0.35))
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(Circle())
        }
        .disabled(!hasTrack)
    }
}

private struct PlayerBarPosition: ViewModifier {
    let place: PlayerBarPlace
    let trailing: CGFloat
    let bottom: CGFloat

    func body(content: Content) -> some View {
        let alignment: Alignment = place == .top ? .topTrailing : .bottomTrailing
        content
            .padding(.trailing, trailing)
            .padding(place == .top ? .top : .bottom, place == .top ? FloatingGlassPlayerBar.topMargin : bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}
