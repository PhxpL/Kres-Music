import RushCore
import SwiftUI
import UniformTypeIdentifiers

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

/// A queue row with an identity that stays with its song. Rows keyed by index read past the end
/// of the queue after Clear or Remove.
struct QueueEntry: Identifiable, Equatable {
    let id: String
    let index: Int
    let track: Track

    static func list(_ queue: [Track]) -> [QueueEntry] {
        var seen: [String: Int] = [:]
        return queue.enumerated().map { index, track in
            let copy = seen[track.id, default: 0]
            seen[track.id] = copy + 1
            return QueueEntry(id: "\(track.id)#\(copy)", index: index, track: track)
        }
    }
}

/// "1.25x", which `%.2g` would round to "1.2x".
func playbackRateText(_ rate: Float) -> String {
    String(format: "%gx", (Double(rate) * 100).rounded() / 100)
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
        .onGeometryChange(for: PlayerBarLayoutTier.self) { proxy in
            PlayerBarLayoutTier(pageWidth: proxy.size.width)
        } action: { newTier in
            layoutTier = newTier
        }
        .onGeometryChange(for: Bool.self) { proxy in
            Self.mediumShowsAll(pageWidth: proxy.size.width, isTouch: SystemDevice.isTouch)
        } action: { mediumShowsAll = $0 }
        .onGeometryChange(for: CGFloat.self) { proxy in
            Self.titleRoom(pageWidth: proxy.size.width)
        } action: { titleRoom = $0 }
    }

    private func surface(isSmall: Bool, fullWidth: CGFloat, size: CGSize) -> some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil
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
                    tint: hasTrack ? appState.palette.subtleGlassTint : nil,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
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
                                    .help("Private Session Active")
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
        HStack(spacing: showSecondary ? 6 : 4) {
            if showSecondary {
                RustGlassInnerButton(
                    kind: engine.isShuffleEnabled ? .filled : .subtle,
                    shape: .circle,
                    help: "Shuffle"
                ) {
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

            RushHoldSeekButton(
                helpText: "Previous (Hold to Rewind)",
                onTap: { engine.previous() },
                onHoldStep: { engine.seekBy(-4) }
            ) {
                Image(systemName: "backward.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }

            RustGlassInnerButton(
                kind: .prominent(hasTrack ? appState.accentFill : Color.white.opacity(0.22)),
                shape: .rounded(12),
                help: engine.isPlaying ? "Pause" : "Play"
            ) {
                engine.togglePlayPause()
            } label: {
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
            .disabled(!hasTrack)

            RushHoldSeekButton(
                helpText: "Next (Hold to Fast-Forward)",
                onTap: { engine.next() },
                onHoldStep: { engine.seekBy(4) }
            ) {
                Image(systemName: "forward.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }

            if showSecondary {
                RustGlassInnerButton(
                    kind: engine.repeatMode == .off ? .subtle : .filled,
                    shape: .circle,
                    help: "Repeat"
                ) {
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
        }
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

            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Full-Screen Player") {
                guard hasTrack else { return }
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    appState.isNowPlayingExpanded = true
                }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(hasTrack ? 0.85 : 0.35))
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .disabled(!hasTrack)
        }
    }

    @ViewBuilder
    private func wideUtilityCluster(engine: DualDeckAudioEngine, hasTrack: Bool, showVolumeSlider: Bool, showExtraIcons: Bool, showVolumeButton: Bool) -> some View {
        HStack(spacing: 6) {
            if showExtraIcons {
                AirPlayRoutePickerView(
                    activeTint: appState.accent,
                    buttonTint: .white.opacity(0.80)
                )
                .frame(width: SystemDevice.isTouch ? 44 : 28, height: SystemDevice.isTouch ? 44 : 28)
                .iconHelp("AirPlay Audio Output")
            }

            RustGlassInnerButton(
                kind: (showAudioControlsPopover || engine.dspSettings.isAnyProcessingActive) ? .filled : .subtle,
                shape: .circle,
                help: "Audio Labs"
            ) {
                showAudioControlsPopover.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(engine.dspSettings.isAnyProcessingActive ? appState.accent : (showAudioControlsPopover ? .white : .white.opacity(0.78)))
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .popover(isPresented: $showAudioControlsPopover) {
                AudioQuickControlsPopover()
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            }

            if showExtraIcons, AppFeature.miniPlayer.isAvailable() {
                RustGlassInnerButton(
                    kind: appState.isMiniPlayerVisible ? .filled : .subtle,
                    shape: .circle,
                    help: "Mini Player"
                ) {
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

            if showVolumeButton {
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
                .popover(isPresented: $showVolumePopover) {
                    PlayerVolumePopover()
                        .environment(appState)
                }
            }

            if showVolumeSlider {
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
                .scrollWheelVolume(
                    volume: Binding(
                        get: { engine.volume },
                        set: { engine.volume = $0 }
                    )
                )
            }

            RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Full-Screen Player") {
                guard hasTrack else { return }
                withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                    appState.isNowPlayingExpanded = true
                }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(hasTrack ? 0.85 : 0.35))
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
            }
            .disabled(!hasTrack)
        }
    }
}

/// Isolated scrubber child view so 4Hz `engine.position` ticks only invalidate the slider and timestamps,
/// never the parent `FloatingGlassPlayerBar` glass surface, artwork, AirPlay picker, or transport controls.
private struct PlayerBarScrubberCluster: View {
    let engine: DualDeckAudioEngine
    let hasTrack: Bool
    let accent: Color
    let reduceTransparencyOverride: Bool
    let reduceMotionOverride: Bool

    @State private var isDraggingSeek = false
    @State private var dragPosition: TimeInterval = 0

    var body: some View {
        VStack(spacing: 3) {
            let dur = max(1.0, engine.duration)
            let displayedPos = isDraggingSeek ? dragPosition : engine.position
            RustGlassDropletSlider(
                value: Binding(
                    get: { displayedPos },
                    set: { newVal in dragPosition = newVal }
                ),
                range: 0...dur,
                scale: 0.84,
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
                },
                valueText: { formatTimeDuration($0) }
            )
            .accessibilityLabel("Playback Position")
            .disabled(!hasTrack)

            HStack {
                Text(formatTimeDuration(displayedPos))
                Spacer()
                PlayerRemainingTimeButton(
                    position: displayedPos,
                    duration: engine.duration,
                    playbackRate: Double(engine.playbackRate)
                )
            }
            .font(.kres(11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.72))
        }
        .frame(minWidth: 100, maxWidth: .infinity)
    }
}

struct AudioQuickControlsPopover: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var engine = appState.engine

        VStack(alignment: .leading, spacing: 14) {
            Text("Audio & Playback")
                .font(.kres(14, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 6) {
                Text("Streaming Quality")
                    .font(.kres(11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                Picker("Streaming Quality", selection: $engine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { q in
                        Text(q.shortLabel).tag(q)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Crossfade")
                        .font(.kres(12, weight: .medium))
                    Spacer()
                    Text(engine.crossfadeSeconds < 1.0 ? "Gapless" : "\(Int(engine.crossfadeSeconds))s")
                        .font(.kres(12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
                RustGlassDropletSlider(
                    value: $engine.crossfadeSeconds,
                    range: 0...12,
                    step: 1,
                    scale: 0.88,
                    accent: appState.accent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride,
                    valueText: { "\(Int($0))s" }
                )
                .accessibilityLabel("Crossfade")
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Playback Speed")
                        .font(.kres(12, weight: .medium))
                    Spacer()
                    Text(playbackRateText(engine.playbackRate))
                        .font(.kres(12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
                RustGlassDropletSlider(
                    value: Binding(get: { Double(engine.playbackRate) }, set: { engine.playbackRate = Float($0) }),
                    range: 0.5...2.0,
                    step: 0.05,
                    scale: 0.88,
                    accent: appState.accent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride,
                    valueText: { playbackRateText(Float($0)) }
                )
                .accessibilityLabel("Playback Speed")
            }

            Toggle(isOn: $engine.loudnessNormalization) {
                Text("Even Out Volume")
                    .font(.kres(12, weight: .medium))
            }
            .accessibilityLabel("Even Out Volume")
            .toggleStyle(.switch)
            .tint(appState.accent)
            .controlSize(.small)

            Button {
                appState.showAudioLabsSheet = true
            } label: {
                Label(
                    "Audio Labs",
                    systemImage: "waveform.badge.magnifyingglass"
                )
                .font(.kres(12, weight: .semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.rush)

            if let asset = engine.currentAsset, !asset.isLocalFile {
                RushHairline()
                HStack {
                    Text("Active Stream")
                        .font(.kres(11))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer()
                    Text(verbatim: "YouTube Music • \(asset.bitrateKbps) kbps")
                        .font(.kres(11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .frame(width: 296)
        .rustGlassMaterial(
            .thick,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
    }
}

private extension AudioQuality {
    var shortLabel: LocalizedStringKey {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Data Saver"
        }
    }
}

/// Shared Queue View styled for `Surface::Glass` (no nested `.glassEffect` inside already-glass panels).
/// Supports drag-and-drop reordering of Up Next items and horizontal swipe actions (Play Next / Remove).
struct QueuePanelView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var draggedIndex: Int?
    /// Set once the drag moves over a row. A long press alone also starts `onDrag` and never ends it.
    @State private var isLifted = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let engine = appState.engine

        VStack(alignment: .leading, spacing: 0) {
            if engine.queue.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "Queue is empty",
                    systemImage: "music.note.list",
                    description: Text("Play a song or album to fill Up Next.")
                )
                .readableNotice()
                PartyButton()
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if let current = engine.currentTrack {
                            sectionHeader("Now Playing")
                            QueueTrackRow(
                                track: current,
                                isCurrent: true,
                                isDraggable: false,
                                accent: appState.accent,
                                isPlaying: engine.isPlaying,
                                addedBy: appState.partyOwner(of: current)
                            ) {
                                engine.playQueueItem(at: engine.currentIndex)
                            }
                        }

                        let upcomingStart = engine.currentIndex + 1
                        // On one line where the names fit, and under the title where they do not.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                sectionHeader("Up Next")
                                Spacer()
                                queueButtons
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                sectionHeader("Up Next")
                                HStack(spacing: 8) { queueButtons }
                            }
                        }
                        .padding(.top, 10)
                        .padding(.trailing, 6)

                        let hasUpcoming = upcomingStart < engine.queue.count
                        let hasHistory = appState.showQueueHistory && engine.currentIndex > 0
                        let entries = (hasUpcoming || hasHistory) ? QueueEntry.list(engine.queue) : []

                        if hasUpcoming {

                            ForEach(entries.dropFirst(upcomingStart)) { entry in
                                let idx = entry.index
                                let track = entry.track
                                RushSwipeActionRow(
                                    leading: RushSwipeActionConfig(
                                        title: "Play Next",
                                        systemImage: "text.insert",
                                        tint: appState.accent
                                    ) {
                                        guard idx < engine.queue.count else { return }
                                        if idx != upcomingStart {
                                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                                engine.moveQueueItem(from: idx, to: upcomingStart)
                                            }
                                        }
                                    },
                                    trailing: RushSwipeActionConfig(
                                        title: "Remove",
                                        systemImage: "trash.fill",
                                        tint: RushTheme.destructive
                                    ) {
                                        guard idx < engine.queue.count else { return }
                                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                            engine.removeFromQueue(at: idx)
                                        }
                                    },
                                    reduceMotion: reduceMotion
                                ) {
                                    QueueTrackRow(
                                        track: track,
                                        isCurrent: false,
                                        isDraggable: true,
                                        accent: appState.accent,
                                        isPlaying: false,
                                        addedBy: appState.partyOwner(of: track),
                                        onRemove: {
                                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                                engine.removeFromQueue(at: idx)
                                            }
                                        }
                                    ) {
                                        engine.playQueueItem(at: idx)
                                    }
                                    .opacity(isLifted && draggedIndex == idx ? 0.45 : 1.0)
                                    // A cancelled drag gets no callback. The pointer moving over a row again means it is over.
                                    .onHover { hovering in
                                        if hovering { isLifted = false }
                                    }
                                    .onDrag {
                                        isLifted = false
                                        draggedIndex = idx
                                        RushHaptics.alignment()
                                        return NSItemProvider(object: "\(idx)" as NSString)
                                    }
                                    .onDrop(
                                        of: [.text],
                                        delegate: QueueReorderDropDelegate(
                                            targetIndex: idx,
                                            draggedIndex: $draggedIndex,
                                            isLifted: $isLifted,
                                            reduceMotion: reduceMotion,
                                            engine: engine
                                        )
                                    )
                                }
                            }
                        }

                        if appState.showQueueHistory, engine.currentIndex > 0 {
                            let historyStart = max(0, engine.currentIndex - 25)
                            sectionHeader("Previously Played")
                                .padding(.top, 10)
                            ForEach(entries[historyStart..<engine.currentIndex]) { entry in
                                let idx = entry.index
                                let track = entry.track
                                RushSwipeActionRow(
                                    leading: RushSwipeActionConfig(
                                        title: "Play Next",
                                        systemImage: "text.insert",
                                        tint: appState.accent
                                    ) {
                                        appState.playNext(track)
                                    },
                                    trailing: RushSwipeActionConfig(
                                        title: "Remove",
                                        systemImage: "trash.fill",
                                        tint: RushTheme.destructive
                                    ) {
                                        guard idx < engine.queue.count else { return }
                                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                            engine.removeFromQueue(at: idx)
                                        }
                                    },
                                    reduceMotion: reduceMotion
                                ) {
                                    QueueTrackRow(
                                        track: track,
                                        isCurrent: false,
                                        isDraggable: false,
                                        accent: appState.accent,
                                        isPlaying: false,
                                        onRemove: {
                                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                                engine.removeFromQueue(at: idx)
                                            }
                                        }
                                    ) {
                                        engine.playQueueItem(at: idx)
                                    }
                                    .opacity(0.85)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }

    @ViewBuilder
    private var queueButtons: some View {
        let engine = appState.engine
        PartyButton()
        KaraokeButton()
        RustGlassInnerButton(
            kind: .choice(isOn: engine.isAutoPlayEnabled, accent: appState.accentFill),
            shape: .capsule,
            help: engine.isAutoPlayEnabled ? "AutoPlay On — Plays similar songs when queue ends" : "AutoPlay Off"
        ) {
            engine.isAutoPlayEnabled.toggle()
            RushHaptics.alignment()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "infinity")
                    .font(.system(size: 10.5, weight: .bold))
                Text("AutoPlay")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
            }
            .foregroundStyle(choiceText(isOn: engine.isAutoPlayEnabled))
            .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
            .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
            .contentShape(Capsule())
        }

        if engine.currentIndex + 1 < engine.queue.count {
            RustGlassInnerButton(
                kind: .subtle,
                shape: .capsule,
                help: "Clear Upcoming Queue"
            ) {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                    engine.clearUpcomingQueue()
                }
                RushHaptics.alignment()
            } label: {
                Text("Clear")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .contentShape(Capsule())
            }
        }
    }

    private func choiceText(isOn: Bool) -> Color {
        guard isOn else { return .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66) }
        return SystemDevice.isTouch ? appState.onAccent : appState.accent
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.kres(12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.68))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Opens the party screen, where the host starts, watches and ends a party.
private struct PartyButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if AppFeature.party.isAvailable() {
            RustGlassInnerButton(
                kind: .choice(isOn: appState.isPartyActive, accent: appState.accentFill),
                shape: .capsule,
                help: appState.isPartyActive ? "Show Party" : "Start Party"
            ) {
                PartyWindow.show()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("Party")
                        .lineLimit(1)
                        .fixedSize()
                        .font(.kres(10.5, weight: .semibold))
                }
                .foregroundStyle(
                    appState.isPartyActive
                        ? (SystemDevice.isTouch ? appState.onAccent : appState.accent)
                        : .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66)
                )
                .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
                .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
                .contentShape(Capsule())
            }
        }
    }
}

/// Opens or leaves Karaoke directly from the player bar queue controls.
private struct KaraokeButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let isActive = appState.isKaraokeActive
        let hasTrack = appState.engine.currentTrack != nil
        RustGlassInnerButton(
            kind: .choice(isOn: isActive, accent: appState.accentFill),
            shape: .capsule,
            help: isActive ? "Leave Karaoke" : "Start Karaoke"
        ) {
            isActive ? appState.stopKaraoke() : appState.startKaraoke()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "music.microphone")
                    .font(.system(size: 10, weight: .bold))
                Text("Karaoke")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
            }
            .foregroundStyle(
                isActive
                    ? (SystemDevice.isTouch ? appState.onAccent : appState.accent)
                    : .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66)
            )
            .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
            .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
            .contentShape(Capsule())
        }
        .disabled(!hasTrack && !isActive)
    }
}

private struct QueueReorderDropDelegate: DropDelegate {
    let targetIndex: Int
    @Binding var draggedIndex: Int?
    @Binding var isLifted: Bool
    let reduceMotion: Bool
    let engine: DualDeckAudioEngine

    func dropEntered(info: DropInfo) {
        if draggedIndex != nil { isLifted = true }
        guard let from = draggedIndex, from != targetIndex else { return }
        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
            engine.moveQueueItem(from: from, to: targetIndex)
            draggedIndex = targetIndex
        }
        RushHaptics.alignment()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedIndex = nil
        isLifted = false
        return true
    }
}

private struct QueueTrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isDraggable: Bool
    let accent: Color
    let isPlaying: Bool
    /// The party guest whose song this is.
    var addedBy: String?
    var onRemove: (() -> Void)?
    let onSelect: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var isHovering = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        Button(action: onSelect) {
            HStack(spacing: 11) {
                ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 42)
                    .frame(width: 42, height: 42)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: RushTheme.strongHairline)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.kres(13, weight: isCurrent ? .bold : .medium))
                        .foregroundStyle(isCurrent ? .white : .white.opacity(0.92))
                        .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    HStack(spacing: 5) {
                        Text(track.artistDisplay)
                            .foregroundStyle(.white.opacity(0.64))
                        if let addedBy {
                            Text("Added by \(addedBy)")
                                .foregroundStyle(accent)
                                .layoutPriority(1)
                        }
                    }
                    .font(.kres(11, weight: .regular))
                    .lineLimit(1)
                }

                Spacer(minLength: 8)

                if isCurrent && isPlaying {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                } else if isDraggable && isHovering {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                } else {
                    Text(songLength(track.durationSeconds) ?? "")
                        .font(.kres(11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.60))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(rowShape)
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.985))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .background {
            if isCurrent {
                rowShape
                    .fill(accent.opacity(0.20))
                    .overlay {
                        rowShape.fill(Color.white.opacity(isHovering ? 0.08 : 0.04))
                    }
                    .overlay {
                        rowShape.strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.38), Color.white.opacity(0.10), Color.white.opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.65
                        )
                    }
            } else if isHovering {
                rowShape
                    .fill(Color.white.opacity(0.09))
                    .rushHairlineBorder(rowShape)
            }
        }
        .onHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: appState.engine.queue)
            if let onRemove {
                Divider()
                Button("Remove from Queue", systemImage: "trash", role: .destructive, action: onRemove)
            }
        }
    }
}

/// The side panel grows into the room of the full bar while the bar is small.
struct FillsPlayerBarRoom: ViewModifier {
    let place: PlayerBarPlace
    let barHeight: CGFloat
    let reduceMotion: Bool
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content
            .padding(place == .top ? .top : .bottom, appState.isPlayerBarSmall ? -(barHeight + FloatingGlassPlayerBar.topMargin) : 0)
            .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
    }
}

/// Pages fade out as they scroll up behind the player bar, so their text never shows through it.
/// Fading the page itself, not covering it, keeps the window's song colours behind.
struct FadesUnderPlayerBar: ViewModifier {
    let place: PlayerBarPlace
    let barHeight: CGFloat
    let reduceMotion: Bool
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content.mask {
            GeometryReader { area in
                let isSmall = appState.isPlayerBarSmall
                let room = FloatingGlassPlayerBar.room(barHeight: barHeight)
                let top = area.safeAreaInsets.top
                VStack(spacing: 0) {
                    // Beside the small bar only the window's own top edge needs it.
                    fade(from: .top, to: .bottom, halfAt: 0.80)
                        .frame(height: max(0, place == .top && isSmall ? top - room + 44 : top))
                    Color.black
                    if place == .bottom {
                        // No window edge above this bar to fade in, so it starts a little before the bar.
                        fade(from: .bottom, to: .top, halfAt: 0.88)
                            .frame(height: isSmall ? 0 : area.safeAreaInsets.bottom + 24)
                    }
                }
                .ignoresSafeArea()
                .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
            }
        }
    }

    private func fade(from edge: UnitPoint, to page: UnitPoint, halfAt half: Double) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0.15),
                .init(color: .black.opacity(0.10), location: half - 0.30),
                .init(color: .black.opacity(0.45), location: half),
                .init(color: .black, location: 1)
            ],
            startPoint: edge,
            endPoint: page
        )
    }
}

private struct PlayerBarPosition: ViewModifier {
    let place: PlayerBarPlace
    let trailing: CGFloat
    let bottom: CGFloat

    func body(content: Content) -> some View {
        switch place {
        case .top:
            content
                .padding(.trailing, trailing)
                .padding(.top, FloatingGlassPlayerBar.topMargin)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        case .bottom:
            content
                .padding(.trailing, trailing)
                .padding(.bottom, bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}
