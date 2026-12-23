import AppKit
import RushCore
import SwiftUI

private struct ImmersiveLayoutMetrics: Equatable, Sendable {
    let isStacked: Bool
    let compactChrome: Bool
    let artSize: CGFloat
    let columnWidth: CGFloat
    let horizontalPadding: CGFloat
    let columnSpacing: CGFloat

    static let standard = ImmersiveLayoutMetrics(
        isStacked: false,
        compactChrome: false,
        artSize: 364,
        columnWidth: 364,
        horizontalPadding: 48,
        columnSpacing: 56
    )

    init(isStacked: Bool, compactChrome: Bool, artSize: CGFloat, columnWidth: CGFloat, horizontalPadding: CGFloat, columnSpacing: CGFloat) {
        self.isStacked = isStacked
        self.compactChrome = compactChrome
        self.artSize = artSize
        self.columnWidth = columnWidth
        self.horizontalPadding = horizontalPadding
        self.columnSpacing = columnSpacing
    }

    init(size: CGSize) {
        let stacked = size.width < 740
        let compactChrome = size.width < 680
        if stacked {
            self.isStacked = true
            self.compactChrome = compactChrome
            self.artSize = 72
            self.columnWidth = max(280, size.width - 36)
            self.horizontalPadding = 18
            self.columnSpacing = 14
        } else {
            let rawArt = min(364, max(200, min(size.height - 340, (size.width - 140) * 0.38)))
            let quantizedArt = max(200, min(364, (rawArt / 16).rounded(.down) * 16))
            self.isStacked = false
            self.compactChrome = compactChrome
            self.artSize = quantizedArt
            self.columnWidth = min(364, max(268, quantizedArt + 8))
            self.horizontalPadding = size.width >= 1000 ? 48 : 28
            self.columnSpacing = size.width >= 1000 ? 56 : 28
        }
    }
}

struct ImmersiveNowPlayingView: View {
    let namespace: Namespace.ID
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @Namespace private var paneNamespace
    @State private var isDraggingSeek = false
    @State private var showAudioPopover = false
    @State private var showStatsPopover = false
    @State private var canvasAssetURL: String?
    @State private var rustCore = RustCoreBridge.shared
    @State private var dismissDragOffset: CGFloat = 0
    @State private var dismissThresholdCrossed = false
    @State private var artworkPulse = false
    @State private var isHoveringArtist = false
    @State private var layout: ImmersiveLayoutMetrics = .standard

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var state = appState
        let engine = appState.engine

        ZStack {
            // Album-art MeshGradient backdrop so Liquid Glass refracts and blends with the song's colors
            ArtworkMeshBackdrop(palette: appState.palette, isPlaying: engine.isPlaying)

            VStack(spacing: 0) {
                topChromeBar(engine: engine)

                if layout.isStacked {
                    VStack(spacing: 14) {
                        compactStackedPlayerHeader(engine: engine)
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
                            .frame(width: layout.columnWidth)

                        rightContentColumn(state: state)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: 1180)
                    .padding(.horizontal, layout.horizontalPadding)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onGeometryChange(for: ImmersiveLayoutMetrics.self) { proxy in
            ImmersiveLayoutMetrics(size: proxy.size)
        } action: { newLayout in
            layout = newLayout
        }
        .scaleEffect(reduceMotion ? 1.0 : max(0.92, 1.0 - (dismissDragOffset / 1600.0)))
        .offset(y: reduceMotion ? 0 : dismissDragOffset)
        .opacity(max(0.55, 1.0 - Double(dismissDragOffset / 520.0)))
        .gesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .global)
                .onChanged { value in
                    let dy = value.translation.height
                    let dx = value.translation.width
                    guard dy > 0, dy > abs(dx) * 1.35 else { return }
                    dismissDragOffset = RushGesturePhysics.rubberBand(dy, limit: 220, coefficient: 0.72)
                    let crossed = dy >= 110
                    if crossed && !dismissThresholdCrossed {
                        dismissThresholdCrossed = true
                        RushHaptics.alignment()
                    } else if !crossed && dismissThresholdCrossed {
                        dismissThresholdCrossed = false
                    }
                }
                .onEnded { value in
                    let dy = value.translation.height
                    let predictedDy = value.predictedEndTranslation.height
                    if dy >= 110 || predictedDy >= 220 {
                        withAnimation(RushMotion.momentum(reduceMotion: reduceMotion)) {
                            appState.isNowPlayingExpanded = false
                            dismissDragOffset = 0
                            dismissThresholdCrossed = false
                        }
                    } else {
                        dismissThresholdCrossed = false
                        withAnimation(RushMotion.momentum(reduceMotion: reduceMotion)) {
                            dismissDragOffset = 0
                        }
                    }
                }
        )
    }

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
                        .frame(width: 34, height: 34)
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
                .iconHelp("Close (Esc)")

                // Understated audio quality indicator (tapping opens Stats for Nerds popover)
                if let asset = engine.currentAsset {
                    Button {
                        showStatsPopover.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(appState.accent)
                            Text(layout.compactChrome ? "\(asset.bitrateKbps)k" : "AAC · \(asset.bitrateKbps) kbps")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.84))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.97))
                    .rustGlassMaterial(
                        .clear,
                        in: Capsule(),
                        tint: chromeTint,
                        interactive: true,
                        reduceTransparency: reduceTransparency,
                        castsShadow: false
                    )
                    .popover(isPresented: $showStatsPopover, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Stats for nerds")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Divider()
                            statRow("Source", asset.clientName)
                            statRow("Codec", "AAC / MP4")
                            statRow("Bitrate", "\(asset.bitrateKbps) kbps")
                            statRow("Proxy route", rustCore.proxyProtocol == .off ? String(localized: "Off") : "\(rustCore.proxyProtocol)")
                            if !reduceMotion {
                                statRow("Canvas", canvasAssetURL.map { $0.isEmpty ? "–" : "✓" } ?? String(localized: "Checking…"))
                            }
                        }
                        .padding(14)
                        .frame(width: 240)
                        .task(id: engine.currentTrack?.id) {
                            canvasAssetURL = nil
                            guard !reduceMotion, let track = engine.currentTrack else { return }
                            let asset = await rustCore.resolveCanvas(title: track.title, artist: track.artistDisplay)
                            guard !Task.isCancelled else { return }
                            canvasAssetURL = asset?.videoUrl ?? ""
                        }
                    }
                    .help("Stats for nerds · \(asset.clientName) · \(asset.bitrateKbps) kbps AAC")
                }

                Spacer()

                Button {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.startKaraoke() }
                } label: {
                    Image(systemName: "music.microphone")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 34, height: 34)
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
                .disabled(engine.currentTrack == nil)
                .iconHelp("Karaoke: big lyrics and quieter vocals (⇧⌘K)")

                // Unified Output & Audio Labs pill (zero nested glass)
                HStack(spacing: 4) {
                    AirPlayRoutePickerView(
                        activeTintColor: NSColor(appState.accent),
                        buttonTintColor: NSColor.white.withAlphaComponent(0.84)
                    )
                    .frame(width: 28, height: 28)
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
                            Text("Audio Labs")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(
                            engine.dspSettings.isAnyProcessingActive
                                ? appState.accent
                                : .white.opacity(showAudioPopover ? 1.0 : 0.86)
                        )
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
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
                .padding(.vertical, 3)
                .rustGlassMaterial(
                    .regular,
                    in: Capsule(),
                    tint: chromeTint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )

                // Unified Liquid Glass Segmented Switcher (single glass capsule + smooth Surface::Glass fill thumb)
                HStack(spacing: 2) {
                    ForEach(SidePanelMode.allCases) { mode in
                        let isSelected = appState.nowPlayingPane == mode
                        Button {
                            withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                                appState.nowPlayingPane = mode
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .lyrics ? "quote.bubble" : "list.bullet")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(LocalizedStringKey(mode.rawValue))
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            }
                            .foregroundStyle(isSelected ? .white : .white.opacity(0.68))
                            .padding(.horizontal, 12)
                            .frame(height: 28)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(appState.accent.opacity(0.30))
                                        .overlay {
                                            Capsule().fill(Color.white.opacity(0.14))
                                        }
                                        .overlay {
                                            Capsule().strokeBorder(
                                                LinearGradient(
                                                    colors: [Color.white.opacity(0.42), Color.white.opacity(0.10), Color.white.opacity(0.24)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: 0.65
                                            )
                                        }
                                        .matchedGeometryEffect(id: "nowPlayingPaneThumb", in: paneNamespace)
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.97))
                    }
                }
                .padding(3)
                .rustGlassMaterial(
                    .regular,
                    in: Capsule(),
                    tint: chromeTint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )
            }
            .frame(height: 38)
            .padding(.horizontal, layout.compactChrome ? 18 : 32)
            .padding(.top, 36) // Clears macOS window traffic lights cleanly
            .padding(.bottom, 8)
        }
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
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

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
                        kind: .prominent(hasTrack ? appState.accent : Color.white.opacity(0.22)),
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
                                    .foregroundStyle(.white)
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

            ImmersiveScrubberCluster(
                engine: engine,
                hasTrack: hasTrack,
                accent: hasTrack ? appState.accent : .white.opacity(0.75),
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                isDraggingSeek: $isDraggingSeek
            )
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
        let chromeTint = appState.palette.subtleGlassTint
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: layout.artSize < 260 ? 14 : 22) {
            Spacer(minLength: 0)

            // Hero Artwork Card (double-click to play/pause, two-finger horizontal swipe to skip)
            let poseScale: CGFloat = reduceMotion ? 1.0 : (artworkPulse ? 0.955 : (isDraggingSeek ? 0.965 : (engine.isPlaying ? 1.0 : 0.935)))
            let artShape = RoundedRectangle(cornerRadius: 20, style: .continuous)

            ArtworkImage(url: engine.currentTrack?.highResArtworkURL, cornerRadius: 20, targetSize: layout.artSize)
                .frame(width: layout.artSize, height: layout.artSize)
                .overlay {
                    artShape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.32),
                                Color.white.opacity(0.08),
                                Color.white.opacity(0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
                }
                .scaleEffect(poseScale)
                .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
                .shadow(color: .black.opacity(0.48), radius: 34, y: 18)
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

            // Track Metadata & Like Control
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        if engine.currentTrack?.isExplicit == true {
                            Text("E")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.82))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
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
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.white.opacity(isHoveringArtist ? 0.96 : 0.74))
                                .underline(isHoveringArtist, color: .white.opacity(0.45))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) {
                                isHoveringArtist = hovering
                            }
                        }
                    } else {
                        Text(engine.errorMessage ?? engine.currentTrack?.artistDisplay ?? "")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.white.opacity(0.74))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if let track = engine.currentTrack {
                    HStack(spacing: 8) {
                        let liked = appState.isTrackLiked(track.id)
                        Button {
                            appState.toggleLike(track: track)
                            RushHaptics.alignment()
                        } label: {
                            Image(systemName: liked ? "heart.fill" : "heart")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(liked ? appState.accent : .white.opacity(0.86))
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle())
                        .rustGlassMaterial(
                            .clear,
                            in: Circle(),
                            tint: liked ? appState.accent.opacity(0.28) : chromeTint,
                            interactive: true,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                        .iconHelp(liked ? "Unlike" : "Like")

                        Menu {
                            TrackContextMenu(track: track, queue: engine.queue)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.86))
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 36, height: 36)
                        .rustGlassMaterial(
                            .clear,
                            in: Circle(),
                            tint: chromeTint,
                            interactive: true,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                        .iconHelp("More Options")
                    }
                }
            }

            // Droplet Lens Scrubber with tabular elapsed / remaining (isolated child view for 4Hz position ticks)
            ImmersiveScrubberCluster(
                engine: engine,
                hasTrack: hasTrack,
                accent: hasTrack ? appState.accent : .white.opacity(0.75),
                reduceTransparencyOverride: appState.reduceTransparencyOverride,
                reduceMotionOverride: appState.reduceMotionOverride,
                isDraggingSeek: $isDraggingSeek
            )

            // Unified Song-Tinted Liquid Glass Transport Capsule (Surface::Glass inner buttons — zero nested glass)
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 10) {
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
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }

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
                        kind: .prominent(hasTrack ? appState.accent : Color.white.opacity(0.22)),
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
                                    .foregroundStyle(.white)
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
                        kind: engine.repeatMode == .off ? .subtle : .filled,
                        shape: .circle,
                        help: "Repeat"
                    ) {
                        engine.cycleRepeatMode()
                    } label: {
                        Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.76) : appState.accent)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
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

            // Droplet Volume Row (with mute toggle, scroll-wheel volume & Force Touch detents)
            HStack(spacing: 10) {
                Button {
                    engine.toggleMute()
                    RushHaptics.alignment()
                } label: {
                    Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(width: 22, height: 22)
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

                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 22, height: 22)
            }
            .frame(width: min(288, layout.columnWidth))
            .scrollWheelVolume(
                volume: Binding(
                    get: { engine.volume },
                    set: { engine.volume = $0 }
                )
            )

            Spacer(minLength: 0)
        }
    }

    // MARK: - Right Content Column

    @ViewBuilder
    private func rightContentColumn(state: AppState) -> some View {
        Group {
            switch state.nowPlayingPane {
            case .lyrics:
                WordSyncedLyricsView(compact: false)
            case .queue:
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Up Next")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(appState.engine.queue.count) songs")
                            .font(.system(size: 12, weight: .medium))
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
        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: state.nowPlayingPane)
    }

    private func statRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .semibold))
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
            let remaining = max(0, engine.duration - displayedPos)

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
                }
            )

            HStack {
                Text(formatTimeDuration(displayedPos))
                Spacer()
                Text(engine.duration > 0 ? "-\(formatTimeDuration(remaining))" : "--:--")
            }
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.68))
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
