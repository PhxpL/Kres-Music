import AppKit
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
        let hasTrack = engine.currentTrack != nil
        let barShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 18) {
                // Track Info (opens Landscape Now Playing)
                Button {
                    guard hasTrack else { return }
                    withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                        appState.isNowPlayingExpanded = true
                    }
                } label: {
                    HStack(spacing: 14) {
                        ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 12, targetSize: 116)
                            .frame(width: 58, height: 58)
                            .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                            .shadow(color: .black.opacity(0.30), radius: 7, y: 3)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(engine.currentTrack?.title ?? "Not Playing")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if appState.isPrivateSession {
                                    Image(systemName: "eye.slash.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.78))
                                        .help("Private Session Active (Discord & Scrobbling paused)")
                                }
                            }
                            Text(engine.currentTrack?.artistDisplay ?? "Select a track to start KresMusic")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(1)
                        }
                        .frame(minWidth: 160, maxWidth: 230, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.985))

                if let track = engine.currentTrack {
                    let liked = appState.isTrackLiked(track.id)
                    RustGlassInnerButton(
                        kind: liked ? .filled : .subtle,
                        shape: .circle,
                        help: liked ? "Unlike Song" : "Like Song"
                    ) {
                        appState.toggleLike(track: track)
                    } label: {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(liked ? appState.palette.accent : .white.opacity(0.78))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                }

                // Transport Controls (`Surface::Glass` inner buttons — zero nested glass passes)
                HStack(spacing: 6) {
                    RustGlassInnerButton(
                        kind: engine.isShuffleEnabled ? .filled : .subtle,
                        shape: .circle,
                        help: "Shuffle"
                    ) {
                        engine.toggleShuffle()
                    } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.isShuffleEnabled ? appState.palette.accent : .white.opacity(0.76))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Previous (Cmd+Left)") {
                        engine.previous()
                    } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(
                        kind: .prominent(hasTrack ? appState.palette.accent : Color.white.opacity(0.22)),
                        shape: .rounded(13),
                        help: "Play / Pause"
                    ) {
                        engine.togglePlayPause()
                    } label: {
                        Group {
                            if engine.isLoading {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 44, height: 38)
                        .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Next (Cmd+Right)") {
                        engine.next()
                    } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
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
                            .foregroundStyle(engine.repeatMode == .off ? .white.opacity(0.76) : appState.palette.accent)
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                }

                // Droplet Lens Scrubber with tabular timestamps (`rust-glass` Slider)
                VStack(spacing: 3) {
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
                        scale: 0.84,
                        accent: hasTrack ? appState.palette.accent : .white.opacity(0.75),
                        reduceTransparencyOverride: appState.reduceTransparencyOverride,
                        reduceMotionOverride: appState.reduceMotionOverride,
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
                        Text(engine.duration > 0 ? formatTimeDuration(engine.duration) : "--:--")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.72))
                }
                .frame(minWidth: 160, maxWidth: .infinity)

                // Utility & Volume Chrome (`Surface::Glass` inner buttons + AirPlay + Mini Player + Droplet Volume Slider)
                HStack(spacing: 6) {
                    AirPlayRoutePickerView(
                        activeTintColor: NSColor(appState.palette.accent),
                        buttonTintColor: NSColor.white.withAlphaComponent(0.80)
                    )
                    .frame(width: 28, height: 28)
                    .help("AirPlay Audio Output")

                    RustGlassInnerButton(
                        kind: (showAudioControlsPopover || engine.dspSettings.isAnyProcessingActive) ? .filled : .subtle,
                        shape: .circle,
                        help: "Audio Labs, EQ, Speed & Quality"
                    ) {
                        showAudioControlsPopover.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(engine.dspSettings.isAnyProcessingActive ? appState.palette.accent : (showAudioControlsPopover ? .white : .white.opacity(0.78)))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .popover(isPresented: $showAudioControlsPopover) {
                        AudioQuickControlsPopover()
                            .environment(appState)
                            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    }

                    RustGlassInnerButton(
                        kind: appState.isMiniPlayerVisible ? .filled : .subtle,
                        shape: .circle,
                        help: "Toggle Mini Player (Cmd+Shift+M)"
                    ) {
                        appState.toggleMiniPlayer()
                    } label: {
                        Image(systemName: "pip")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(appState.isMiniPlayerVisible ? appState.palette.accent : .white.opacity(0.78))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(
                        kind: appState.sidePanel == .lyrics ? .filled : .subtle,
                        shape: .circle,
                        help: "Toggle Lyrics Side Panel"
                    ) {
                        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                            appState.toggleSidePanel(.lyrics)
                        }
                    } label: {
                        Image(systemName: appState.sidePanel == .lyrics ? "quote.bubble.fill" : "quote.bubble")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(appState.sidePanel == .lyrics ? appState.palette.accent : .white.opacity(0.78))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(
                        kind: appState.sidePanel == .queue ? .filled : .subtle,
                        shape: .circle,
                        help: "Toggle Queue Side Panel"
                    ) {
                        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                            appState.toggleSidePanel(.queue)
                        }
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(appState.sidePanel == .queue ? appState.palette.accent : .white.opacity(0.78))
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }

                    HStack(spacing: 6) {
                        Button {
                            engine.volume = engine.volume > 0 ? 0 : 0.85
                        } label: {
                            Image(systemName: engine.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.78))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        RustGlassDropletSlider(
                            value: Binding(
                                get: { Double(engine.volume) },
                                set: { engine.volume = Float($0) }
                            ),
                            range: 0...1,
                            scale: 0.78,
                            accent: .white,
                            reduceTransparencyOverride: appState.reduceTransparencyOverride,
                            reduceMotionOverride: appState.reduceMotionOverride
                        )
                        .frame(width: 78)
                    }
                    .padding(.leading, 2)

                    RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Expand Now Playing (Cmd+L)") {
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
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background {
                barShape
                    .fill(Color.black.opacity(0.001))
                    .contentShape(barShape)
                    .onTapGesture {}
            }
            .contentShape(barShape)
            .rustGlassMaterial(
                hasTrack ? .regular : .clear,
                in: barShape,
                tint: hasTrack ? appState.palette.subtleGlassTint : nil,
                interactive: false,
                reduceTransparency: reduceTransparency,
                castsShadow: true
            )
            .glassEffectID("playerSurface", in: namespace)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .sheet(isPresented: Binding(get: { appState.showAudioLabsSheet }, set: { appState.showAudioLabsSheet = $0 })) {
            AudioLabsSheet()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
        }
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
                RustGlassDropletSlider(
                    value: $engine.crossfadeSeconds,
                    range: 0...12,
                    step: 1,
                    scale: 0.88,
                    accent: appState.palette.accent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Playback Speed")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Text(String(format: "%.2gx", engine.playbackRate))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72))
                }
                RustGlassDropletSlider(
                    value: Binding(get: { Double(engine.playbackRate) }, set: { engine.playbackRate = Float($0) }),
                    range: 0.5...2.0,
                    step: 0.05,
                    scale: 0.88,
                    accent: appState.palette.accent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride
                )
            }

            Toggle(isOn: $engine.loudnessNormalization) {
                Text("Loudness Normalization (-14 LUFS)")
                    .font(.system(size: 12, weight: .medium))
            }
            .toggleStyle(.switch)
            .tint(appState.palette.accent)
            .controlSize(.small)

            Button {
                appState.showAudioLabsSheet = true
            } label: {
                Label(
                    engine.dspSettings.isAnyProcessingActive ? "Audio Labs (DSP Active)" : "Open Audio Labs & EQ",
                    systemImage: "waveform.badge.magnifyingglass"
                )
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)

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
        .frame(width: 296)
        .rustGlassMaterial(
            .thick,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            reduceTransparency: reduceTransparency,
            castsShadow: false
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

/// Shared Queue View styled for `Surface::Glass` (no nested `.glassEffect` inside already-glass panels).
struct QueuePanelView: View {
    @Environment(AppState.self) private var appState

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
                                isPlaying: engine.isPlaying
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
                                    isPlaying: false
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
                                    isPlaying: false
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
    let isPlaying: Bool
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
        .buttonStyle(RushPressStyle(pressedScale: 0.985))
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
            withAnimation(RushMotion.hover) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: appState.engine.queue)
        }
    }
}
