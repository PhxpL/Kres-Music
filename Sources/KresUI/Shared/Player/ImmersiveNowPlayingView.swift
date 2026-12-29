import RushCore
import SwiftUI

@MainActor
@Observable
final class MovingCoverMoment {
    var coverColors: [[Color]] = []
    var coverMoment: Int = 0

    func reset() {
        coverColors = []
        coverMoment = 0
    }

    func setColors(_ colors: [[Color]]) {
        coverColors = colors
        coverMoment = 0
    }

    func update(progress: Double) {
        guard !coverColors.isEmpty else { return }
        // One ahead, to make up for the time the fade takes.
        let moment = (Int((progress * Double(coverColors.count)).rounded()) + 1) % coverColors.count
        if moment != coverMoment {
            coverMoment = moment
        }
    }

    func palette(from song: ArtworkPalette, reactiveEnabled: Bool) -> ArtworkPalette {
        guard reactiveEnabled, coverColors.indices.contains(coverMoment) else { return song }
        return ArtworkPalette(
            accent: song.accent,
            secondaryAccent: song.secondaryAccent,
            meshColors: coverColors[coverMoment]
        )
    }
}

private struct ImmersiveBackdropLayer: View {
    @Environment(AppState.self) private var appState
    let moment: MovingCoverMoment
    let isPlaying: Bool

    var body: some View {
        let palette = moment.palette(
            from: appState.palette,
            reactiveEnabled: appState.songReactiveBackdropEnabled
        )
        ZStack {
            RushTheme.baseBackground
            ArtworkMeshBackdrop(
                palette: palette,
                isPlaying: isPlaying,
                followsVideo: !moment.coverColors.isEmpty
            )
        }
        .ignoresSafeArea()
    }
}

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
    @AppStorage("rush.station.ambientVideo") private var stationAmbientVideoEnabled = true
    @State private var isAmbientHostVisible = true
    @State private var isDraggingSeek = false
    @State private var showAudioPopover = false
    @State private var showStatsPopover = false
    @State private var movingCover: URL?
    @State private var movingCoverMoment = MovingCoverMoment()
    @State private var rustCore = RustCoreBridge.shared
    @State private var dismissDragOffset: CGFloat = 0
    @State private var dismissThresholdCrossed = false
    @State private var artworkPulse = false
    @State private var pulseTask: Task<Void, Never>?
    @State private var isHoveringArtist = false
    @State private var showsEscHint = false
    @State private var isMinimalFullScreenActive = false
    @State private var escKeyMonitor: Any?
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

    private var showsOnlyCover: Bool { appState.nowPlayingPane == .cover }
    private var layout: NowPlayingLayout { showsOnlyCover ? layouts.cover : layouts.split }
    private var movingCoverKey: String? {
        guard appState.showsMovingCovers, !reduceMotion else { return nil }
        return appState.engine.currentTrack.map(MovingCoverStore.key)
    }
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var isLiveStation: Bool { appState.engine.currentAsset?.isLive == true }
    private var shouldShowStationAmbientVideo: Bool {
        isLiveStation && stationAmbientVideoEnabled && !reduceMotion
    }
    private var shouldActivateStationVideoDecoding: Bool {
        shouldShowStationAmbientVideo && isAmbientHostVisible
    }

    var body: some View {
        @Bindable var state = appState
        let engine = appState.engine

        mainStage(state: state, engine: engine)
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
                movingCoverMoment.reset()
                guard movingCoverKey != nil, let track = engine.currentTrack else { return }
                let file = await MovingCoverStore.shared.file(for: track)
                guard !Task.isCancelled else { return }
                movingCover = file
                guard let file else { return }
                let colors = await ArtworkColorExtractor.shared.meshColors(ofLoop: file)
                guard !Task.isCancelled else { return }
                movingCoverMoment.setColors(colors)
            }
            // Solid base behind the mesh backdrop, sized to the full sheet so both move together as one.
            .background {
                ZStack {
                    ImmersiveBackdropLayer(moment: movingCoverMoment, isPlaying: engine.isPlaying)
                    if shouldShowStationAmbientVideo {
                        StationAmbientVideoView(
                            player: engine.activeDeck,
                            isActive: shouldActivateStationVideoDecoding,
                            onVisibilityChange: { visible in
                                isAmbientHostVisible = visible
                            }
                        )
                        .transition(.opacity)
                    }
                }
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.35),
                    value: shouldShowStationAmbientVideo
                )
            }
            // One sheet: the background and what is on it move together.
            .geometryGroup()
            // The whole player follows the pointer, one point for one point.
            .offset(y: reduceMotion ? 0 : dismissDragOffset)
            .background { screenAndWindowBehaviors }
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
            .onAppear {
                isAmbientHostVisible = true
                StationAmbientVideoCoordinator.shared.setActive(
                    shouldActivateStationVideoDecoding,
                    for: "immersive",
                    engine: engine
                )
            }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
                guard isMinimalFullScreenActive,
                      let window = note.object as? NSWindow,
                      window === MainWindow.current else { return }
                exitMinimalFullScreen(exitWindowFullScreen: false)
            }
            #endif
            .onChange(of: shouldActivateStationVideoDecoding) { _, active in
                StationAmbientVideoCoordinator.shared.setActive(active, for: "immersive", engine: engine)
            }
            .onChange(of: engine.currentAsset?.isLive) { _, _ in
                StationAmbientVideoCoordinator.shared.setActive(
                    shouldActivateStationVideoDecoding,
                    for: "immersive",
                    engine: engine
                )
            }
            .onDisappear {
                pulseTask?.cancel()
                pulseTask = nil
                #if os(macOS)
                removeEscKeyMonitor()
                #endif
                isMinimalFullScreenActive = false
                isAmbientHostVisible = false
                StationAmbientVideoCoordinator.shared.setActive(false, for: "immersive", engine: engine)
            }
            .gesture(dismissDragGesture)
    }

    @ViewBuilder
    private func mainStage(state: AppState, engine: DualDeckAudioEngine) -> some View {
        ZStack {
            if AppFeature.visualizer.isAvailable() {
                Visualizer(style: appState.extras.visualizer).ignoresSafeArea()
            }

            VStack(spacing: 0) {
                if !appState.isCoverLyricsFullScreen && !isMinimalFullScreenActive {
                    ImmersiveTopChromeBar(
                        engine: engine,
                        rustCore: rustCore,
                        showsOnlyCover: showsOnlyCover,
                        compactChrome: layout.compactChrome,
                        hasMovingCover: movingCover != nil,
                        reduceMotion: reduceMotion,
                        reduceTransparency: reduceTransparency,
                        showAudioPopover: $showAudioPopover,
                        showStatsPopover: $showStatsPopover
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if layout.isStacked {
                    stackedLayout(state: state, engine: engine)
                } else {
                    splitLayout(state: state, engine: engine)
                }

                if !appState.isCoverLyricsFullScreen && !isMinimalFullScreenActive {
                    bottomPaneBarContainer
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: isMinimalFullScreenActive)

            if showsEscHint && appState.isCoverLyricsFullScreen {
                escHintBanner
            }

            if isLiveStation {
                let topAlignedWithChrome = showsOnlyCover || appState.isCoverLyricsFullScreen || isMinimalFullScreenActive
                StationLiveBadge()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, layout.compactChrome ? 18 : 32)
                    .padding(.top, topAlignedWithChrome
                        ? (SystemDevice.isTouch ? 8 : 36)
                        : (SystemDevice.isTouch ? 64 : 86))
                    .transition(.opacity)
            }
        }
    }

    private func stackedLayout(state: AppState, engine: DualDeckAudioEngine) -> some View {
        VStack(spacing: 14) {
            if !appState.isCoverLyricsFullScreen {
                ImmersiveCompactHeader(
                    namespace: namespace,
                    engine: engine,
                    showsOnlyCover: showsOnlyCover,
                    compactChrome: layout.compactChrome,
                    reduceMotion: reduceMotion,
                    reduceTransparency: reduceTransparency,
                    isDraggingSeek: $isDraggingSeek
                )
            }
            rightContentColumn(state: state)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, layout.horizontalPadding)
        .padding(.top, 8)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func splitLayout(state: AppState, engine: DualDeckAudioEngine) -> some View {
        // Balanced 2-column landscape layout (Apple Music macOS 26 proportions)
        HStack(spacing: layout.columnSpacing) {
            leftPlayerColumn(engine: engine)
                .frame(width: max(layout.columnWidth, layout.artSize))

            if (!showsOnlyCover && !isMinimalFullScreenActive) || appState.isCoverLyricsFullScreen {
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

    @ViewBuilder
    private var bottomPaneBarContainer: some View {
        // The three views are chosen at the bottom, aligned under the right column on wide layouts.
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

    private var escHintBanner: some View {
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

    @ViewBuilder
    private var screenAndWindowBehaviors: some View {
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

    private var dismissDragGesture: some Gesture {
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
    }

    private static let dismissDistance: CGFloat = 140

    #if os(macOS)
    private func enterMinimalFullScreen() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
            isMinimalFullScreenActive = true
        }
        installEscKeyMonitor()
        if let window = MainWindow.current, !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }

    private func exitMinimalFullScreen(exitWindowFullScreen: Bool = true) {
        removeEscKeyMonitor()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
            isMinimalFullScreenActive = false
        }
        if exitWindowFullScreen, let window = MainWindow.current, window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
    }

    private func installEscKeyMonitor() {
        removeEscKeyMonitor()
        escKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53 else { return event }
            exitMinimalFullScreen(exitWindowFullScreen: true)
            return nil
        }
    }

    private func removeEscKeyMonitor() {
        if let escKeyMonitor {
            NSEvent.removeMonitor(escKeyMonitor)
            self.escKeyMonitor = nil
        }
    }
    #endif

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
            .regular, in: Capsule(), tint: appState.palette.subtleGlassTint,
            interactive: false, reduceTransparency: reduceTransparency, castsShadow: false
        )
        .frame(maxWidth: 360)
    }

    // MARK: - Left Player Column

    @ViewBuilder
    private func leftPlayerColumn(engine: DualDeckAudioEngine) -> some View {
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: layout.artSize < 260 ? 14 : 22) {
            Spacer(minLength: 0)
            heroArtwork(engine: engine, hasTrack: hasTrack)

            if !appState.isCoverLyricsFullScreen {
                trackMetadataRow(engine: engine)
                    .frame(maxWidth: layout.columnWidth)

                if !isMinimalFullScreenActive {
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
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))

                    ImmersiveTransportControls(
                        namespace: namespace,
                        engine: engine,
                        reduceTransparency: reduceTransparency
                    )
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))

                    if layout.showsVolume {
                        volumeRow(engine: engine)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func heroArtwork(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        // Hero Artwork Card (double-click to play/pause, two-finger horizontal swipe to skip)
        if AppFeature.turntable.isAvailable(), appState.extras.coverStyle == .turntable {
            TurntableCover(size: layout.artSize, style: appState.extras.record)
                .trackpadSwipeSkip(
                    enabled: hasTrack,
                    reduceMotion: reduceMotion,
                    onNext: { engine.next() },
                    onPrevious: { engine.previous() }
                )
        } else {
            playerCoverArtwork(engine: engine, hasTrack: hasTrack)
        }
    }

    private func playerCoverArtwork(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let poseScale: CGFloat = reduceMotion
            ? 1.0
            : (artworkPulse ? 0.955 : (isDraggingSeek ? 0.965 : (engine.isPlaying ? 1.0 : 0.935)))
        let artShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

        return PlayerCover(
            url: engine.currentTrack?.highResArtworkURL,
            loop: movingCover,
            size: layout.artSize,
            isMoving: engine.isPlaying && !reduceMotion,
            driftsWhenStill: showsOnlyCover && appState.movingCoversEnabled,
            onLoopProgress: { progress in
                movingCoverMoment.update(progress: progress)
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
            pulseTask?.cancel()
            artworkPulse = true
            pulseTask = Task {
                try? await Task.sleep(for: .milliseconds(140))
                guard !Task.isCancelled else { return }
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

    private func trackMetadataRow(engine: DualDeckAudioEngine) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                        .font(.kres(22, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if engine.currentTrack?.isExplicit == true {
                        ExplicitBadge(style: .compact)
                    }
                }
                artistLabel(engine: engine)
            }
            Spacer(minLength: 8)
            if let track = engine.currentTrack, !isMinimalFullScreenActive {
                HStack(spacing: 8) {
                    ImmersiveLikeButton(track: track, reduceTransparency: reduceTransparency)
                    ImmersiveMoreMenu(
                        track: track,
                        engine: engine,
                        showsOnlyCover: showsOnlyCover,
                        compactChrome: layout.compactChrome,
                        reduceMotion: reduceMotion,
                        reduceTransparency: reduceTransparency,
                        onEnterMinimalFullScreen: {
                            #if os(macOS)
                            enterMinimalFullScreen()
                            #endif
                        }
                    )
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func artistLabel(engine: DualDeckAudioEngine) -> some View {
        if engine.errorMessage == nil,
           let track = engine.currentTrack,
           let artistId = track.artists.first?.id, !artistId.isEmpty {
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
                withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) { isHoveringArtist = hovering }
            }
        } else {
            Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "")
                .font(.kres(15, weight: .medium))
                .foregroundStyle(.white.opacity(0.74))
                .lineLimit(1)
        }
    }

    private func volumeRow(engine: DualDeckAudioEngine) -> some View {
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
                .accessibilityHidden(true)
        }
        .frame(width: min(showsOnlyCover ? layout.columnWidth : 288, layout.columnWidth))
        .scrollWheelVolume(volume: Binding(get: { engine.volume }, set: { engine.volume = $0 }))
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
                ImmersiveQueuePane(reduceTransparency: reduceTransparency)
            }
        }
        .dynamicTypeSize(pageSize)
        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: state.nowPlayingPane)
    }
}
