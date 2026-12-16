import RushCore
import SwiftUI

struct ImmersiveNowPlayingView: View {
    let namespace: Namespace.ID
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @Namespace private var paneNamespace
    @State private var isDraggingSeek = false
    @State private var dragPosition: TimeInterval = 0
    @State private var showAudioPopover = false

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

                // Landscape 2-column layout (maxWidth 1160)
                HStack(spacing: 48) {
                    leftPlayerColumn(engine: engine)
                        .frame(maxWidth: 400)

                    rightContentColumn(state: state)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: 1160)
                .padding(.horizontal, 40)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func topChromeBar(engine: DualDeckAudioEngine) -> some View {
        let chromeTint = appState.palette.subtleGlassTint
        let selectedTint = appState.palette.accent.opacity(0.34)

        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        appState.isNowPlayingExpanded = false
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .contentShape(Circle())
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)
                .help("Minimize Player (Esc / Cmd+L)")

                if let asset = engine.currentAsset {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(appState.palette.accent)
                        Text("\(asset.clientName) • \(asset.bitrateKbps) kbps AAC")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .rushChromeGlass(in: Capsule(), tint: chromeTint, reduceTransparency: reduceTransparency)
                }

                Spacer()

                // Audio Quality / Crossfade quick controls
                Button {
                    showAudioPopover.toggle()
                } label: {
                    Label("Audio", systemImage: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(in: Capsule(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)
                .popover(isPresented: $showAudioPopover) {
                    AudioQuickControlsPopover()
                        .environment(appState)
                }

                // Lyrics / Queue glass segmented morph blended with song color
                HStack(spacing: 4) {
                    ForEach(SidePanelMode.allCases) { mode in
                        let selected = appState.nowPlayingPane == mode
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                appState.nowPlayingPane = mode
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode == .lyrics ? "quote.bubble" : "list.bullet")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(mode.rawValue)
                                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                            }
                            .foregroundStyle(selected ? .white : .white.opacity(0.72))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(RushPressStyle())
                        .background {
                            if selected {
                                Color.clear
                                    .rushChromeGlass(in: Capsule(), tint: selectedTint, reduceTransparency: reduceTransparency)
                                    .glassEffectID("nowPlayingPaneThumb", in: paneNamespace)
                            }
                        }
                    }
                }
                .padding(3)
                .rushChromeGlass(in: Capsule(), tint: chromeTint, reduceTransparency: reduceTransparency)
            }
            .frame(height: 38)
            .padding(.horizontal, 28)
            .padding(.top, 36) // Clears macOS window traffic lights cleanly
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder
    private func leftPlayerColumn(engine: DualDeckAudioEngine) -> some View {
        let chromeTint = appState.palette.subtleGlassTint

        VStack(spacing: 20) {
            Spacer(minLength: 0)

            // Solid Artwork Card (content layer stays crisp & unfrosted)
            let poseScale: CGFloat = reduceMotion ? 1.0 : (isDraggingSeek ? 0.96 : (engine.isPlaying ? 1.0 : 0.93))
            ArtworkImage(url: engine.currentTrack?.highResArtworkURL, cornerRadius: 18, targetSize: 680)
                .frame(width: 344, height: 344)
                .rushHairlineBorder(RoundedRectangle(cornerRadius: 18, style: .continuous), color: RushTheme.strongHairline)
                .scaleEffect(poseScale)
                .shadow(color: .black.opacity(0.55), radius: 28, y: 14)
                .animation(RushMotion.ui(reduceMotion: reduceMotion), value: engine.isPlaying)
                .animation(RushMotion.press(reduceMotion: reduceMotion), value: isDraggingSeek)

            // Title, Artist & Song-Tinted Glass Like Button
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.currentTrack?.title ?? "Not Playing")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if let track = engine.currentTrack,
                       let artist = track.artists.first,
                       let artistId = artist.id, !artistId.isEmpty {
                        Button {
                            appState.isNowPlayingExpanded = false
                            appState.openArtist(id: artistId, name: track.artistDisplay)
                        } label: {
                            Text(track.artistDisplay)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(engine.currentTrack?.artistDisplay ?? "")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if let track = engine.currentTrack {
                    let liked = appState.isTrackLiked(track.id)
                    Button {
                        appState.toggleLike(track: track)
                    } label: {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(liked ? appState.palette.accent : .white)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .rushChromeGlass(
                        in: Circle(),
                        tint: liked ? appState.palette.accent.opacity(0.28) : chromeTint,
                        interactive: true,
                        reduceTransparency: reduceTransparency
                    )
                }
            }
            .frame(width: 344)

            // Interactive Scrubber with tabular elapsed / remaining
            VStack(spacing: 5) {
                let dur = max(1.0, engine.duration)
                let displayedPos = isDraggingSeek ? dragPosition : engine.position
                let remaining = max(0, engine.duration - displayedPos)

                Slider(
                    value: Binding(
                        get: { displayedPos },
                        set: { newVal in
                            isDraggingSeek = true
                            dragPosition = newVal
                        }
                    ),
                    in: 0...dur,
                    onEditingChanged: { editing in
                        if !editing {
                            engine.seek(to: dragPosition)
                            isDraggingSeek = false
                        }
                    }
                )
                .tint(appState.palette.accent)

                HStack {
                    Text(formatTimeDuration(displayedPos))
                    Spacer()
                    Text(engine.duration > 0 ? "-\(formatTimeDuration(remaining))" : "--:--")
                }
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.72))
            }
            .frame(width: 344)

            // Song-Tinted Liquid Glass Transport Bar (morphs from FloatingGlassPlayerBar)
            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    Button { engine.toggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.isShuffleEnabled ? appState.palette.accent : .white.opacity(0.80))
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)

                    Button { engine.previous() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)

                    Button { engine.togglePlayPause() } label: {
                        Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22, weight: .bold))
                            .frame(width: 56, height: 56)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(appState.palette.accent)

                    Button { engine.next() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)

                    Button { engine.cycleRepeatMode() } label: {
                        Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.80) : appState.palette.accent)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .rushChromeGlass(in: Capsule(), tint: appState.palette.glassTint, reduceTransparency: reduceTransparency)
                .glassEffectID("playerSurface", in: namespace)
            }

            // Volume Row
            HStack(spacing: 10) {
                Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.72))
                Slider(
                    value: Binding(
                        get: { Double(engine.volume) },
                        set: { engine.volume = Float($0) }
                    ),
                    in: 0...1
                )
                .tint(.white)
                .controlSize(.small)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .frame(width: 280)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func rightContentColumn(state: AppState) -> some View {
        Group {
            switch state.nowPlayingPane {
            case .lyrics:
                WordSyncedLyricsView(compact: false)
            case .queue:
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Playing Queue")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(appState.engine.queue.count) songs")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .padding(.horizontal, 10)
                    QueuePanelView()
                }
                .padding(18)
                .rushChromeGlass(
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous),
                    tint: appState.palette.subtleGlassTint,
                    reduceTransparency: reduceTransparency
                )
            }
        }
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: state.nowPlayingPane)
    }
}
