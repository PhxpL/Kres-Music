import RushCore
import SwiftUI

struct ImmersiveNowPlayingView: View {
    let namespace: Namespace.ID
    /// Set while a drag holds the player lower than its place.
    @Binding var isPulledDown: Bool
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @Environment(\.dynamicTypeSize) private var textSize
    /// Lyrics and the queue are read like a page: they grow further than the controls around them.
    private var pageSize: DynamicTypeSize { min(textSize, .accessibility2) }

    @Namespace private var paneNamespace
    @State private var isDraggingSeek = false
    @State private var showAudioPopover = false
    @State private var showStatsPopover = false
    @State private var movingCover: URL?
    /// The moving cover's background colors, and the moment it is showing now.
    @State private var coverColors: [[Color]] = []
    @State private var coverMoment = 0
    @State private var rustCore = RustCoreBridge.shared
    @State private var dismissDragOffset: CGFloat = 0
    @State private var dismissThresholdCrossed = false
    @State private var artworkPulse = false
    @State private var isHoveringArtist = false
    @State private var showsEscHint = false
    @State private var layouts = Layouts(size: CGSize(width: 1180, height: 820))

    /// Both are measured at once, so that switching never waits for the window to change.
    private struct Layouts: Equatable {
        let cover, split: NowPlayingLayout

        init(size: CGSize) {
            cover = NowPlayingLayout(size: size, pane: .cover)
            split = NowPlayingLayout(size: size, pane: .lyrics)
        }
    }

    /// Large enough for a finger, and as it was for a pointer.
    private func side(_ size: CGFloat) -> CGFloat { SystemDevice.isTouch ? max(44, size) : size }

    /// On a touch screen the colour is behind the icon, on a Mac in it.
    private var switchedOn: Color { SystemDevice.isTouch ? appState.onAccent : appState.accent }

    private var showsOnlyCover: Bool { appState.nowPlayingPane == .cover }
    private var layout: NowPlayingLayout { showsOnlyCover ? layouts.cover : layouts.split }
    private var movingCoverKey: String? {
        guard appState.showsMovingCovers, !reduceMotion else { return nil }
        return appState.engine.currentTrack.map(MovingCoverStore.key)
    }
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    /// The song's colors, with the background taken from the moving cover's present moment.
    /// Only the background follows it: recoloring the buttons too would redraw the whole player.
    private var backdropPalette: ArtworkPalette {
        let song = appState.palette
        guard appState.songReactiveBackdropEnabled, coverColors.indices.contains(coverMoment) else { return song }
        return ArtworkPalette(accent: song.accent, secondaryAccent: song.secondaryAccent, meshColors: coverColors[coverMoment])
    }

    var body: some View {
        @Bindable var state = appState
        let engine = appState.engine

        ZStack {
            if AppFeature.visualizer.isAvailable() {
                Visualizer(style: appState.extras.visualizer).ignoresSafeArea()
            }

            VStack(spacing: 0) {
                if !appState.isCoverLyricsFullScreen {
                    topChromeBar(engine: engine)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if layout.isStacked {
                    VStack(spacing: 14) {
                        if !appState.isCoverLyricsFullScreen {
                            compactStackedPlayerHeader(engine: engine)
                        }
                        rightContentColumn(state: state)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.horizontal, layout.horizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // Balanced 2-column landscape layout (Apple Music macOS 26 proportions)
                    HStack(spacing: layout.columnSpacing) {
                        leftPlayerColumn(engine: engine)
                            .frame(width: max(layout.columnWidth, layout.artSize))

                        if !showsOnlyCover || appState.isCoverLyricsFullScreen {
                            rightContentColumn(state: state)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: appState.isCoverLyricsFullScreen ? 1320 : 1180)
                    .padding(.horizontal, layout.horizontalPadding)
                    .padding(.top, appState.isCoverLyricsFullScreen ? 32 : 12)
                    .padding(.bottom, appState.isCoverLyricsFullScreen ? 32 : 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // The three views are chosen at the bottom, aligned under the right column on wide layouts.
                if !appState.isCoverLyricsFullScreen {
                    if !layout.isStacked && !showsOnlyCover {
                        HStack(spacing: layout.columnSpacing) {
                            Color.clear
                                .frame(width: max(layout.columnWidth, layout.artSize), height: 1)
                            paneBar
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: 1180)
                        .padding(.horizontal, layout.horizontalPadding)
                        .padding(.bottom, SystemDevice.isTouch ? 8 : 24)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else {
                        paneBar
                            .padding(.horizontal, 24)
                            .padding(.bottom, SystemDevice.isTouch ? 8 : 24)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }

            if showsEscHint && appState.isCoverLyricsFullScreen {
                VStack {
                    Spacer()
                    Text("Press Esc to exit Full Screen")
                        .font(.kres(12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.black.opacity(0.45), in: Capsule())
                        .overlay { Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5) }
                        .padding(.bottom, 22)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .chromeTextSize()
        // The window's size, never the content's: a tall cover would otherwise make itself taller.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .onGeometryChange(for: Layouts.self) { proxy in
            // The height budget has some to spare, so the bottom row takes only this much from the cover.
            Layouts(size: CGSize(width: proxy.size.width, height: proxy.size.height - Self.paneBarRoom))
        } action: { newLayouts in
            layouts = newLayouts
        }
        .task(id: movingCoverKey) {
            movingCover = nil
            coverColors = []
            coverMoment = 0
            guard movingCoverKey != nil, let track = engine.currentTrack else { return }
            let file = await MovingCoverStore.shared.file(for: track)
            guard !Task.isCancelled else { return }
            movingCover = file
            guard let file else { return }
            let colors = await ArtworkColorExtractor.shared.meshColors(ofLoop: file)
            guard !Task.isCancelled else { return }
            coverColors = colors
        }
        // Solid base behind the mesh backdrop, sized to the full sheet so both move together as one.
        .background {
            ZStack {
                RushTheme.baseBackground
                ArtworkMeshBackdrop(palette: backdropPalette, isPlaying: engine.isPlaying, followsVideo: !coverColors.isEmpty)
            }
            .ignoresSafeArea()
        }
        // One sheet: the background and what is on it move together.
        .geometryGroup()
        // The whole player follows the pointer, one point for one point.
        .offset(y: reduceMotion ? 0 : dismissDragOffset)
        .background {
            if appState.keepScreenOnInNowPlaying || appState.isCoverLyricsFullScreen {
                Color.clear.staysAwakeWhileShown()
            }
            #if os(macOS)
            if appState.isCoverLyricsFullScreen {
                Color.clear.fillsScreenWhileShown {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        appState.exitCoverLyricsFullScreen()
                    }
                }
            }
            #endif
        }
        .task(id: appState.isCoverLyricsFullScreen) {
            guard appState.isCoverLyricsFullScreen else {
                showsEscHint = false
                return
            }
            withAnimation(.easeOut(duration: 0.2)) { showsEscHint = true }
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled {
                withAnimation(.easeOut(duration: 0.4)) { showsEscHint = false }
            }
        }
        .onChange(of: appState.isNowPlayingExpanded) { _, isExpanded in
            // Opened again while it was still sliding away.
            if isExpanded { dismissDragOffset = 0 }
        }
        .gesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .onChanged { value in
                    let dy = value.translation.height
                    if !isPulledDown {
                        guard dy > 0, dy > abs(value.translation.width) * 1.35 else { return }
                        isPulledDown = true
                    }
                    dismissDragOffset = max(0, dy)
                    let crossed = dy >= Self.dismissDistance
                    if crossed && !dismissThresholdCrossed { RushHaptics.alignment() }
                    dismissThresholdCrossed = crossed
                }
                .onEnded { value in
                    guard isPulledDown else { return }
                    dismissThresholdCrossed = false
                    if value.translation.height >= Self.dismissDistance
                        || value.predictedEndTranslation.height >= Self.dismissDistance * 2 {
                        // It slides on from where it was let go.
                        appState.isNowPlayingExpanded = false
                    } else {
                        withAnimation(RushMotion.player(reduceMotion: reduceMotion)) {
                            dismissDragOffset = 0
                        } completion: {
                            if dismissDragOffset == 0 { isPulledDown = false }
                        }
                    }
                }
        )
    }

    private static let dismissDistance: CGFloat = 140

    // MARK: - Top Liquid Glass Chrome Bar

    @ViewBuilder
    private func topChromeBar(engine: DualDeckAudioEngine) -> some View {
        let chromeTint = appState.palette.subtleGlassTint

        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                // Minimize button
                Button {
                    withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                        appState.isNowPlayingExpanded = false
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(width: side(34), height: side(34))
                        .contentShape(Circle())
                }
                .buttonStyle(RushPressStyle())
                .rustGlassMaterial(
                    .regular,
                    in: Circle(),
                    tint: chromeTint,
                    interactive: true,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )
                .frame(width: side(34), height: side(34))
                .iconHelp(SystemDevice.isTouch ? "Close" : "Close (Esc)")

                // Understated audio quality indicator (tapping opens Stats for Nerds popover)
                if !showsOnlyCover, !layout.compactChrome, let asset = engine.currentAsset {
                    let ext = asset.url.pathExtension.uppercased()
                    let fallbackCodec = asset.isLocalFile ? (ext.isEmpty ? "LOCAL" : ext) : "AAC"
                    let fmt = engine.liveAudioFormat
                    let codecLabel = fmt?.codecName ?? fallbackCodec
                    let isAtmos = fmt?.isDolbyAtmos == true
                    let shortCodec = isAtmos ? "Dolby Atmos" : (fmt?.isLossless == true ? (fmt?.codecName ?? fallbackCodec) : fallbackCodec)
                    let pillText = isAtmos
                        ? "Dolby Atmos"
                        : (asset.bitrateKbps > 0 ? "\(shortCodec) · \(asset.bitrateKbps) kbps" : shortCodec)
                    let sampleRateText = engine.liveSampleRateHz > 0
                        ? String(format: "%.1f kHz", engine.liveSampleRateHz / 1000)
                        : "–"
                    if appState.showStatsForNerds || isAtmos {
                    Button {
                        showStatsPopover.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isAtmos ? "dot.radiowaves.left.and.right" : "waveform")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(appState.accent)
                            Text(pillText)
                                .font(.kres(11, weight: isAtmos ? .bold : .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(isAtmos ? 0.96 : 0.84))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .frame(minHeight: SystemDevice.isTouch ? 44 : nil)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.97))
                    .accessibilityLabel("Stats for nerds")
                    .accessibilityValue(pillText)
                    .rustGlassMaterial(
                        .clear,
                        in: Capsule(),
                        tint: chromeTint,
                        interactive: true,
                        reduceTransparency: reduceTransparency,
                        castsShadow: false
                    )
                    .popover(isPresented: $showStatsPopover, arrowEdge: SystemDevice.isTouch ? .top : .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Stats for nerds")
                                .font(.kres(13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Divider()
                            statRow("Source", asset.isLocalFile ? String(localized: "Local File") : Self.displaySource(for: asset.clientName))
                            statRow("Codec", codecLabel)
                            statRow("Channels", fmt?.channelLabel ?? String(localized: "Stereo"))
                            if asset.bitrateKbps > 0 {
                                statRow("Bitrate", "\(asset.bitrateKbps) kbps")
                            }
                            statRow("Sample rate", sampleRateText)
                            statRow(
                                "Spatial Audio",
                                fmt?.isSpatialPassthrough == true
                                    ? String(localized: "Atmos Passthrough")
                                    : String(localized: String.LocalizationValue(engine.dolbyAtmosMode.rawValue))
                            )
                            statRow("Speed", String(format: "%.2g×", engine.playbackRate))
                            statRow("Loudness", engine.loudnessNormalization ? String(localized: "Normalized") : String(localized: "Off"))
                            statRow(
                                "Skip silence",
                                engine.isSkippingSilence
                                    ? String(localized: "Skipping 2.5×")
                                    : (engine.skipSilence ? String(localized: "On") : String(localized: "Off"))
                            )
                            statRow(
                                "Audio DSP",
                                fmt?.isSpatialPassthrough == true
                                    ? String(localized: "Bypassed (Atmos)")
                                    : (engine.dspSettings.isAnyProcessingActive ? String(localized: "Active") : String(localized: "Bypass"))
                            )
                            statRow("Proxy route", rustCore.proxyProtocol == .off ? String(localized: "Off") : "\(rustCore.proxyProtocol)")
                            if !reduceMotion {
                                statRow("Canvas", movingCover == nil ? "–" : "✓")
                            }
                        }
                        .padding(14)
                        .frame(width: 280)
                    }
                    .help("Stats for nerds · \(asset.isLocalFile ? "Local File" : Self.displaySource(for: asset.clientName)) · \(pillText)")
                    }
                }

                Spacer()

                if !showsOnlyCover {
                    // Only an iPad has room for it here. Elsewhere it is in the song's menu.
                    if SystemDevice.isTouch && !layout.compactChrome {
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.startKaraoke() }
                        } label: {
                            Image(systemName: "music.microphone")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .frame(width: side(34), height: side(34))
                                .contentShape(Circle())
                                .accessibilityLabel("Karaoke")
                        }
                        .buttonStyle(RushPressStyle())
                        .rustGlassMaterial(
                            .regular,
                            in: Circle(),
                            tint: chromeTint,
                            interactive: true,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                        .disabled(engine.currentTrack == nil)
                        .iconHelp("Karaoke")
                    }

                    // Unified Output & Audio Labs pill (zero nested glass)
                    HStack(spacing: 4) {
                        AirPlayRoutePickerView(
                            activeTint: appState.accent,
                            buttonTint: .white.opacity(0.84)
                        )
                        .frame(width: side(28), height: side(28))
                        .iconHelp("AirPlay Audio Output")

                        Rectangle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 0.75, height: 14)

                        RustGlassInnerButton(
                            kind: (showAudioPopover || engine.dspSettings.isAnyProcessingActive) ? .filled : .subtle,
                            shape: .capsule,
                            help: "Audio Labs"
                        ) {
                            showAudioPopover.toggle()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 12, weight: .semibold))
                                if SystemDevice.isTouch && !layout.compactChrome {
                                    Text("Audio Labs")
                                        .font(.kres(12, weight: .medium))
                                }
                            }
                            .foregroundStyle(
                                engine.dspSettings.isAnyProcessingActive
                                    ? appState.accent
                                    : .white.opacity(showAudioPopover ? 1.0 : 0.86)
                            )
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .frame(minWidth: SystemDevice.isTouch ? 44 : nil, minHeight: SystemDevice.isTouch ? 44 : nil)
                            .contentShape(Capsule())
                        }
                        .popover(isPresented: $showAudioPopover) {
                            AudioQuickControlsPopover()
                                .environment(appState)
                                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, SystemDevice.isTouch ? 0 : 3)
                    .rustGlassMaterial(
                        .regular,
                        in: Capsule(),
                        tint: chromeTint,
                        interactive: false,
                        reduceTransparency: reduceTransparency,
                        castsShadow: false
                    )
                }

            }
            .frame(height: side(38))
            .padding(.horizontal, chromePadding)
            .padding(.top, SystemDevice.isTouch ? 8 : 36) // Clears macOS window traffic lights cleanly
            .padding(.bottom, 8)
        }
    }

    private var chromePadding: CGFloat { layout.compactChrome ? 18 : 32 }

    // A Mac window has its top row lower for the window buttons, so all of the bottom row comes off the cover.
    private nonisolated static let paneBarRoom: CGFloat = SystemDevice.isTouch ? 24 : 96

    /// Cover, Lyrics and Queue as icons in one row.
    private var paneBar: some View {
        HStack(spacing: 0) {
            ForEach(NowPlayingPane.allCases) { mode in
                let isSelected = appState.nowPlayingPane == mode
                Button {
                    withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                        appState.nowPlayingPane = mode
                    }
                } label: {
                    Image(systemName: mode.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isSelected ? appState.onAccent : .white.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(appState.accentFill)
                                    .matchedGeometryEffect(id: "nowPlayingPaneThumb", in: paneNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.96))
                .accessibilityLabel(LocalizedStringKey(mode.rawValue))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .rustGlassMaterial(
            .regular,
            in: Capsule(),
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
        .frame(maxWidth: 360)
    }

    // MARK: - Compact Stacked Header (Narrow Windows < 740pt)

    @ViewBuilder
    private func compactStackedPlayerHeader(engine: DualDeckAudioEngine) -> some View {
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL ?? engine.currentTrack?.highResArtworkURL, cornerRadius: 12, targetSize: 72)
                    .frame(width: 68, height: 68)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)

                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                        .font(.kres(16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "")
                        .font(.kres(13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if SystemDevice.isTouch {
                    if let track = engine.currentTrack {
                        likeButton(track: track)
                        moreMenu(track: track, engine: engine)
                    }
                } else {
                    HStack(spacing: 6) {
                        RushHoldSeekButton(
                            helpText: "Previous (Hold to Rewind)",
                            onTap: { engine.previous() },
                            onHoldStep: { engine.seekBy(-4) }
                        ) {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .contentShape(Circle())
                        }

                        RustGlassInnerButton(
                            kind: .prominent(hasTrack ? appState.accentFill : Color.white.opacity(0.22)),
                            shape: .circle,
                            help: engine.isPlaying ? "Pause" : "Play"
                        ) {
                            engine.togglePlayPause()
                        } label: {
                            Group {
                                if engine.isLoading {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                }
                            }
                            .frame(width: 40, height: 40)
                            .contentShape(Circle())
                        }

                        RushHoldSeekButton(
                            helpText: "Next (Hold to Fast-Forward)",
                            onTap: { engine.next() },
                            onHoldStep: { engine.seekBy(4) }
                        ) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .contentShape(Circle())
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }

            ImmersiveScrubberCluster(
                engine: engine,
                hasTrack: hasTrack,
                accent: hasTrack ? appState.accent : .white.opacity(0.75),
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                isDraggingSeek: $isDraggingSeek
            )

            if SystemDevice.isTouch {
                transportControls(engine: engine)
            }
        }
        .padding(14)
        .rustGlassMaterial(
            .regular,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
    }

    // MARK: - Left Player Column

    @ViewBuilder
    private func leftPlayerColumn(engine: DualDeckAudioEngine) -> some View {
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: layout.artSize < 260 ? 14 : 22) {
            Spacer(minLength: 0)

            // Hero Artwork Card (double-click to play/pause, two-finger horizontal swipe to skip)
            let poseScale: CGFloat = reduceMotion ? 1.0 : (artworkPulse ? 0.955 : (isDraggingSeek ? 0.965 : (engine.isPlaying ? 1.0 : 0.935)))
            let artShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

            if AppFeature.turntable.isAvailable(), appState.extras.coverStyle == .turntable {
                TurntableCover(size: layout.artSize, style: appState.extras.record)
                    .trackpadSwipeSkip(
                        enabled: hasTrack,
                        reduceMotion: reduceMotion,
                        onNext: { engine.next() },
                        onPrevious: { engine.previous() }
                    )
            } else {
                PlayerCover(
                    url: engine.currentTrack?.highResArtworkURL,
                    loop: movingCover,
                    size: layout.artSize,
                    isMoving: engine.isPlaying && !reduceMotion,
                    driftsWhenStill: showsOnlyCover && appState.movingCoversEnabled,
                    onLoopProgress: { progress in
                        guard !coverColors.isEmpty else { return }
                        // One ahead, to make up for the time the fade takes.
                        let moment = (Int((progress * Double(coverColors.count)).rounded()) + 1) % coverColors.count
                        if moment != coverMoment { coverMoment = moment }
                    }
                )
                    .scaleEffect(poseScale)
                    .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: engine.isPlaying)
                    .animation(RushMotion.press(reduceMotion: reduceMotion), value: isDraggingSeek)
                    .animation(RushMotion.press(reduceMotion: reduceMotion), value: artworkPulse)
                    .contentShape(artShape)
                    .onTapGesture(count: 2) {
                        engine.togglePlayPause()
                        RushHaptics.generic()
                        guard !reduceMotion else { return }
                        artworkPulse = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                            artworkPulse = false
                        }
                    }
                    .trackpadSwipeSkip(
                        enabled: hasTrack,
                        reduceMotion: reduceMotion,
                        onNext: { engine.next() },
                        onPrevious: { engine.previous() }
                    )
                    .help("Double-click to Play/Pause · Two-finger swipe to Skip")
            }

            if !appState.isCoverLyricsFullScreen {
            // Track Metadata & Like Control
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                            .font(.kres(22, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        if engine.currentTrack?.isExplicit == true {
                            Text("E")
                                .font(.kres(10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.82))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .accessibilityLabel("Explicit")
                        }
                    }

                    if engine.errorMessage == nil,
                       let track = engine.currentTrack,
                       let artist = track.artists.first,
                       let artistId = artist.id, !artistId.isEmpty {
                        Button {
                            appState.isNowPlayingExpanded = false
                            appState.openArtist(id: artistId, name: track.artistDisplay)
                        } label: {
                            Text(track.artistDisplay)
                                .font(.kres(15, weight: .medium))
                                .foregroundStyle(.white.opacity(isHoveringArtist ? 0.96 : 0.74))
                                .underline(isHoveringArtist, color: .white.opacity(0.45))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .fingerSized()
                        .onHover { hovering in
                            withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) {
                                isHoveringArtist = hovering
                            }
                        }
                    } else {
                        Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "")
                            .font(.kres(15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if let track = engine.currentTrack {
                    HStack(spacing: 8) {
                        likeButton(track: track)
                        moreMenu(track: track, engine: engine)
                    }
                }
            }
            .frame(maxWidth: layout.columnWidth)

            // Droplet Lens Scrubber with tabular elapsed / remaining (isolated child view for 4Hz position ticks)
            ImmersiveScrubberCluster(
                engine: engine,
                hasTrack: hasTrack,
                accent: hasTrack ? appState.accent : .white.opacity(0.75),
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                isDraggingSeek: $isDraggingSeek
            )
            .frame(maxWidth: layout.columnWidth)

            transportControls(engine: engine)

            if layout.showsVolume {
                // Droplet Volume Row (with mute toggle, scroll-wheel volume & Force Touch detents)
                HStack(spacing: 10) {
                    Button {
                        engine.toggleMute()
                        RushHaptics.alignment()
                    } label: {
                        Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.72))
                            .frame(width: side(22), height: side(22))
                            .contentShape(Rectangle())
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
                        scale: 0.80,
                        accent: .white,
                        reduceTransparencyOverride: appState.reduceTransparencyOverride,
                        reduceMotionOverride: appState.reduceMotionOverride
                    )
                    .accessibilityLabel("Volume")

                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 22, height: 22)
                }
                .frame(width: min(showsOnlyCover ? layout.columnWidth : 288, layout.columnWidth))
                .scrollWheelVolume(
                    volume: Binding(
                        get: { engine.volume },
                        set: { engine.volume = $0 }
                    )
                )
            }
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func likeButton(track: Track) -> some View {
        let liked = appState.isTrackLiked(track.id)
        Button {
            appState.toggleLike(track: track)
            RushHaptics.alignment()
        } label: {
            Image(systemName: liked ? "heart.fill" : "heart")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(liked ? appState.accent : .white.opacity(0.86))
                .frame(width: side(36), height: side(36))
                .contentShape(Circle())
        }
        .buttonStyle(RushPressStyle())
        .rustGlassMaterial(
            .clear,
            in: Circle(),
            tint: liked ? appState.accent.opacity(0.28) : appState.palette.subtleGlassTint,
            interactive: true,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
        .iconHelp(liked ? "Unlike" : "Like")
    }

    private func moreMenu(track: Track, engine: DualDeckAudioEngine) -> some View {
        Menu {
            TrackContextMenu(track: track, queue: engine.queue)
            // What the top row has no room for.
            if showsOnlyCover || layout.compactChrome || !SystemDevice.isTouch {
                Divider()
                Button("Start Karaoke", systemImage: "music.microphone") {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.startKaraoke() }
                }
                Button("Audio Labs", systemImage: "slider.horizontal.3") {
                    appState.showAudioLabsSheet = true
                }
                if let asset = engine.currentAsset, !asset.isLocalFile {
                    Text("AAC · \(asset.bitrateKbps) kbps")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.86))
                .frame(width: side(36), height: side(36))
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(width: side(36), height: side(36))
        .rustGlassMaterial(
            .clear,
            in: Circle(),
            tint: appState.palette.subtleGlassTint,
            interactive: true,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
        .iconHelp("More Options")
    }

    @ViewBuilder
    private func transportControls(engine: DualDeckAudioEngine) -> some View {
        let hasTrack = engine.currentTrack != nil
        // Unified Song-Tinted Liquid Glass Transport Capsule (Surface::Glass inner buttons — zero nested glass)
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                RustGlassInnerButton(
                    kind: .choice(isOn: engine.isShuffleEnabled, accent: appState.accentFill),
                    shape: .circle,
                    help: "Shuffle"
                ) {
                    engine.toggleShuffle()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(engine.isShuffleEnabled ? switchedOn : .white.opacity(0.76))
                        .frame(width: side(38), height: side(38))
                        .contentShape(Circle())
                }
                .accessibilityAddTraits(engine.isShuffleEnabled ? .isSelected : [])

                RushHoldSeekButton(
                    helpText: "Previous (Hold to Rewind)",
                    onTap: { engine.previous() },
                    onHoldStep: { engine.seekBy(-4) }
                ) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }

                RustGlassInnerButton(
                    kind: .prominent(hasTrack ? appState.accentFill : Color.white.opacity(0.22)),
                    shape: .circle,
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
                                .font(.system(size: 21, weight: .bold))
                                .foregroundStyle(hasTrack ? appState.onAccent : .white)
                                .offset(x: engine.isPlaying ? 0 : 1.5)
                        }
                    }
                    .frame(width: 54, height: 54)
                    .contentShape(Circle())
                }

                RushHoldSeekButton(
                    helpText: "Next (Hold to Fast-Forward)",
                    onTap: { engine.next() },
                    onHoldStep: { engine.seekBy(4) }
                ) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }

                RustGlassInnerButton(
                    kind: .choice(isOn: engine.repeatMode != .off, accent: appState.accentFill),
                    shape: .circle,
                    help: "Repeat"
                ) {
                    engine.cycleRepeatMode()
                } label: {
                    Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.76) : switchedOn)
                        .frame(width: side(38), height: side(38))
                        .contentShape(Circle())
                }
                .accessibilityValue(engine.repeatMode.spokenValue)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .environment(\.layoutDirection, .leftToRight)
            .rustGlassMaterial(
                .regular,
                in: Capsule(),
                tint: appState.palette.glassTint,
                interactive: false,
                reduceTransparency: reduceTransparency,
                castsShadow: true
            )
            .glassEffectID("playerSurface", in: namespace)
        }
    }

    // MARK: - Right Content Column

    @ViewBuilder
    private func rightContentColumn(state: AppState) -> some View {
        Group {
            switch state.nowPlayingPane {
            case .cover:
                EmptyView()
            case .lyrics:
                WordSyncedLyricsView(compact: false)
            case .queue:
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        // The list below has its own "Up Next".
                        Text("Queue")
                            .font(.kres(18, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(appState.engine.queue.count) songs")
                            .font(.kres(12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.64))
                    }
                    .padding(.horizontal, 10)

                    QueuePanelView()
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .black, location: 0.03),
                                    .init(color: .black, location: 0.94),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
                .padding(20)
                .rustGlassMaterial(
                    .regular,
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous),
                    tint: appState.palette.subtleGlassTint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: true
                )
            }
        }
        .dynamicTypeSize(pageSize)
        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: state.nowPlayingPane)
    }

    private static func displaySource(for clientName: String) -> String {
        switch clientName.uppercased() {
        case "VISIONOS", "IOS", "ANDROID_VR", "WEB_REMIX", "TVHTML5":
            return "YouTube Music"
        default:
            return clientName
        }
    }

    private func statRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.kres(11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.kres(11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }
}

/// Isolated scrubber child view so 4Hz `engine.position` ticks never invalidate
/// `ImmersiveNowPlayingView`, `ArtworkMeshBackdrop` (`MeshGradient`), or the lyrics/queue pane.
private struct ImmersiveScrubberCluster: View {
    let engine: DualDeckAudioEngine
    let hasTrack: Bool
    let accent: Color
    let reduceTransparencyOverride: Bool
    let reduceMotionOverride: Bool
    @Binding var isDraggingSeek: Bool

    @State private var dragPosition: TimeInterval = 0

    var body: some View {
        VStack(spacing: 5) {
            let dur = max(1.0, engine.duration)
            let displayedPos = isDraggingSeek ? dragPosition : engine.position

            RustGlassDropletSlider(
                value: Binding(
                    get: { displayedPos },
                    set: { newVal in
                        dragPosition = newVal
                    }
                ),
                range: 0...dur,
                scale: 0.90,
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

            HStack {
                Text(formatTimeDuration(displayedPos))
                Spacer()
                PlayerRemainingTimeButton(
                    position: displayedPos,
                    duration: engine.duration,
                    playbackRate: Double(engine.playbackRate),
                    foregroundColor: .white.opacity(0.68)
                )
            }
            .font(.kres(11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.68))
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
