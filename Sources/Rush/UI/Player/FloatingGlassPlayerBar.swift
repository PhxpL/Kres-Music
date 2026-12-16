import RushCore
import SwiftUI

struct FloatingGlassPlayerBar: View {
    let namespace: Namespace.ID
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var isDraggingSeek = false
    @State private var dragPosition: TimeInterval = 0
    @State private var showAudioControlsPopover = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let engine = appState.engine
        let barShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 18) {
                // Track Info (bigger artwork & typography, opens Landscape Now Playing)
                Button {
                    guard engine.currentTrack != nil else { return }
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        appState.isNowPlayingExpanded = true
                    }
                } label: {
                    HStack(spacing: 14) {
                        ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 12, targetSize: 116)
                            .frame(width: 58, height: 58)
                            .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                            .shadow(color: .black.opacity(0.32), radius: 8, y: 4)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(engine.currentTrack?.title ?? "Not Playing")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(engine.currentTrack?.artistDisplay ?? "Select a track to start KresMusic")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(1)
                        }
                        .frame(minWidth: 170, maxWidth: 240, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.98))

                if let track = engine.currentTrack {
                    let liked = appState.isTrackLiked(track.id)
                    Button {
                        appState.toggleLike(track: track)
                    } label: {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(liked ? appState.palette.accent : .white.opacity(0.75))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help(liked ? "Unlike Song" : "Like Song")
                }

                // Transport Controls (larger hit targets)
                HStack(spacing: 8) {
                    Button {
                        engine.toggleShuffle()
                    } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.isShuffleEnabled ? appState.palette.accent : .white.opacity(0.75))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Shuffle")

                    Button {
                        engine.previous()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Previous (Cmd+Left)")

                    Button {
                        engine.togglePlayPause()
                    } label: {
                        Group {
                            if engine.isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 17, weight: .bold))
                            }
                        }
                        .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(engine.currentTrack != nil ? appState.palette.accent : Color.white.opacity(0.24))
                    .help("Play / Pause")

                    Button {
                        engine.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Next (Cmd+Right)")

                    Button {
                        engine.cycleRepeatMode()
                    } label: {
                        Image(systemName: engine.repeatMode == .one ? "repeat.1" : "repeat")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.75) : appState.palette.accent)
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Repeat")
                }

                // Scrubber with tabular timestamps
                VStack(spacing: 4) {
                    let dur = max(1.0, engine.duration)
                    let displayedPos = isDraggingSeek ? dragPosition : engine.position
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
                        Text(engine.duration > 0 ? formatTimeDuration(engine.duration) : "--:--")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.72))
                }
                .frame(minWidth: 180, maxWidth: .infinity)

                // Utility & Volume Chrome
                HStack(spacing: 8) {
                    Button {
                        showAudioControlsPopover.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(showAudioControlsPopover ? .white : .white.opacity(0.75))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Audio Quality & Crossfade")
                    .popover(isPresented: $showAudioControlsPopover) {
                        AudioQuickControlsPopover()
                            .environment(appState)
                    }

                    Button {
                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                            appState.toggleSidePanel(.lyrics)
                        }
                    } label: {
                        Image(systemName: appState.sidePanel == .lyrics ? "quote.bubble.fill" : "quote.bubble")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(appState.sidePanel == .lyrics ? appState.palette.accent : .white.opacity(0.75))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Toggle Lyrics Side Panel")

                    Button {
                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                            appState.toggleSidePanel(.queue)
                        }
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(appState.sidePanel == .queue ? appState.palette.accent : .white.opacity(0.75))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Toggle Queue Side Panel")

                    HStack(spacing: 6) {
                        Button {
                            engine.volume = engine.volume > 0 ? 0 : 0.85
                        } label: {
                            Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Slider(
                            value: Binding(
                                get: { Double(engine.volume) },
                                set: { engine.volume = Float($0) }
                            ),
                            in: 0...1
                        )
                        .tint(.white)
                        .frame(width: 78)
                        .controlSize(.small)
                    }
                    .padding(.leading, 2)

                    Button {
                        guard engine.currentTrack != nil else { return }
                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                            appState.isNowPlayingExpanded = true
                        }
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.82))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(RushPressStyle())
                    .disabled(engine.currentTrack == nil)
                    .help("Expand Now Playing (Cmd+L)")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            // Hit-shield background absorbs stray clicks inside the bar so nothing behind can ever be clicked
            .background {
                barShape
                    .fill(Color.black.opacity(0.001))
                    .contentShape(barShape)
                    .onTapGesture {}
            }
            .contentShape(barShape)
            .rushChromeGlass(
                in: barShape,
                tint: engine.currentTrack != nil ? appState.palette.subtleGlassTint : nil,
                interactive: true,
                reduceTransparency: reduceTransparency
            )
            .glassEffectID("playerSurface", in: namespace)
            .shadow(color: .black.opacity(0.26), radius: 14, y: 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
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
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 6) {
                Text("Streaming Quality")
                    .font(.system(size: 11, weight: .semibold))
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
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(engine.crossfadeSeconds < 1.0 ? "Gapless" : "\(Int(engine.crossfadeSeconds))s")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
                Slider(value: $engine.crossfadeSeconds, in: 0...12, step: 1)
                    .tint(appState.palette.accent)
                    .controlSize(.small)
            }

            Toggle(isOn: $engine.loudnessNormalization) {
                Text("Loudness Normalization (-14 LUFS)")
                    .font(.system(size: 12, weight: .medium))
            }
            .toggleStyle(.switch)
            .tint(appState.palette.accent)
            .controlSize(.small)

            if let asset = engine.currentAsset {
                RushHairline()
                HStack {
                    Text("Active Stream")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.72))
                    Spacer()
                    Text("\(asset.clientName) • \(asset.bitrateKbps) kbps")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .frame(width: 290)
        .rushChromeGlass(
            in: RoundedRectangle(cornerRadius: 16, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            reduceTransparency: reduceTransparency
        )
    }
}

private extension AudioQuality {
    var shortLabel: String {
        switch self {
        case .high: return "High"
        case .medium: return "Medium"
        case .low: return "Data Saver"
        }
    }
}

/// Shared Queue View styled for Liquid Glass panels (side panel & Immersive Now Playing).
struct QueuePanelView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let engine = appState.engine

        VStack(alignment: .leading, spacing: 0) {
            if engine.queue.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "Queue Empty",
                    systemImage: "music.note.list",
                    description: Text("Play a song or album to fill Up Next.")
                )
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if let current = engine.currentTrack {
                            sectionHeader("Now Playing")
                            QueueTrackRow(
                                track: current,
                                isCurrent: true,
                                accent: appState.palette.accent,
                                glassTint: appState.palette.glassTint,
                                isPlaying: engine.isPlaying,
                                reduceTransparency: reduceTransparency
                            ) {
                                engine.play(track: current, inQueue: engine.queue)
                            }
                        }

                        let upcomingStart = engine.currentIndex + 1
                        if upcomingStart < engine.queue.count {
                            sectionHeader("Up Next")
                                .padding(.top, 10)
                            ForEach(upcomingStart..<engine.queue.count, id: \.self) { idx in
                                let track = engine.queue[idx]
                                QueueTrackRow(
                                    track: track,
                                    isCurrent: false,
                                    accent: appState.palette.accent,
                                    glassTint: appState.palette.subtleGlassTint,
                                    isPlaying: false,
                                    reduceTransparency: reduceTransparency
                                ) {
                                    engine.play(track: track, inQueue: engine.queue)
                                }
                            }
                        }

                        if engine.currentIndex > 0 {
                            sectionHeader("Previously Played")
                                .padding(.top, 10)
                            ForEach(0..<engine.currentIndex, id: \.self) { idx in
                                let track = engine.queue[idx]
                                QueueTrackRow(
                                    track: track,
                                    isCurrent: false,
                                    accent: appState.palette.accent,
                                    glassTint: appState.palette.subtleGlassTint,
                                    isPlaying: false,
                                    reduceTransparency: reduceTransparency
                                ) {
                                    engine.play(track: track, inQueue: engine.queue)
                                }
                                .opacity(0.68)
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.68))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
    }
}

private struct QueueTrackRow: View {
    let track: Track
    let isCurrent: Bool
    let accent: Color
    let glassTint: Color
    let isPlaying: Bool
    let reduceTransparency: Bool
    let onSelect: () -> Void

    @Environment(AppState.self) private var appState
    @State private var isHovering = false

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        Button(action: onSelect) {
            HStack(spacing: 11) {
                ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 84)
                    .frame(width: 42, height: 42)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: RushTheme.strongHairline)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: isCurrent ? .bold : .medium))
                        .foregroundStyle(isCurrent ? .white : .white.opacity(0.92))
                        .lineLimit(1)
                    Text(track.artistDisplay)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.white.opacity(0.64))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                if isCurrent && isPlaying {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                } else {
                    Text(formatTimeDuration(track.durationSeconds))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.60))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(rowShape)
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .background {
            if isCurrent {
                Color.clear
                    .rushChromeGlass(
                        in: rowShape,
                        tint: glassTint,
                        reduceTransparency: reduceTransparency
                    )
            } else if isHovering {
                rowShape
                    .fill(Color.white.opacity(0.08))
                    .rushHairlineBorder(rowShape)
            }
        }
        .onHover { hovering in
            withAnimation(RushMotion.hover) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: appState.engine.queue)
        }
    }
}
