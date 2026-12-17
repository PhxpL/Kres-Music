import AppKit
import RushCore
import SwiftUI
import UniformTypeIdentifiers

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
                    HStack(spacing: 4) {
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

                        Menu {
                            TrackContextMenu(track: track, queue: engine.queue)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.78))
                                .frame(width: 30, height: 30)
                                .contentShape(Circle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 30, height: 30)
                        .help("More Track Options (Cmd+I for Info)")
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

                    RushHoldSeekButton(
                        helpText: "Previous (Hold to Rewind · Opt+Cmd+Left)",
                        onTap: { engine.previous() },
                        onHoldStep: { engine.seekBy(-4) }
                    ) {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }

                    RustGlassInnerButton(
                        kind: .prominent(hasTrack ? appState.palette.accent : Color.white.opacity(0.22)),
                        shape: .rounded(13),
                        help: "Play / Pause (Space)"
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

                    RushHoldSeekButton(
                        helpText: "Next (Hold to Fast-Forward · Opt+Cmd+Right)",
                        onTap: { engine.next() },
                        onHoldStep: { engine.seekBy(4) }
                    ) {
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
                            RushHaptics.alignment()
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
                        .frame(width: 78)
                    }
                    .padding(.leading, 2)
                    .scrollWheelVolume(
                        volume: Binding(
                            get: { engine.volume },
                            set: { engine.volume = $0 }
                        )
                    )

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
            .trackpadSwipeSkip(
                enabled: hasTrack,
                reduceMotion: reduceMotion,
                onNext: { engine.next() },
                onPrevious: { engine.previous() }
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
/// Supports drag-and-drop reordering of Up Next items and horizontal swipe actions (Play Next / Remove).
struct QueuePanelView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var draggedIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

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
                                isDraggable: false,
                                accent: appState.palette.accent,
                                isPlaying: engine.isPlaying
                            ) {
                                engine.play(track: current, inQueue: engine.queue)
                            }
                        }

                        let upcomingStart = engine.currentIndex + 1
                        HStack(spacing: 8) {
                            sectionHeader("Up Next")
                            Spacer()
                            RustGlassInnerButton(
                                kind: engine.isAutoPlayEnabled ? .filled : .subtle,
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
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .foregroundStyle(engine.isAutoPlayEnabled ? appState.palette.accent : .white.opacity(0.66))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .contentShape(Capsule())
                            }

                            if upcomingStart < engine.queue.count {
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
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.72))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .contentShape(Capsule())
                                }
                            }
                        }
                        .padding(.top, 10)
                        .padding(.trailing, 6)

                        if upcomingStart < engine.queue.count {

                            ForEach(upcomingStart..<engine.queue.count, id: \.self) { idx in
                                let track = engine.queue[idx]
                                RushSwipeActionRow(
                                    leading: RushSwipeActionConfig(
                                        title: "Play Next",
                                        systemImage: "text.insert",
                                        tint: appState.palette.accent
                                    ) {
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
                                        accent: appState.palette.accent,
                                        isPlaying: false
                                    ) {
                                        engine.play(track: track, inQueue: engine.queue)
                                    }
                                    .opacity(draggedIndex == idx ? 0.45 : 1.0)
                                    .onDrag {
                                        draggedIndex = idx
                                        RushHaptics.alignment()
                                        return NSItemProvider(object: "\(idx)" as NSString)
                                    }
                                    .onDrop(
                                        of: [.text],
                                        delegate: QueueReorderDropDelegate(
                                            targetIndex: idx,
                                            draggedIndex: $draggedIndex,
                                            reduceMotion: reduceMotion,
                                            engine: engine
                                        )
                                    )
                                }
                            }
                        }

                        if engine.currentIndex > 0 {
                            sectionHeader("Previously Played")
                                .padding(.top, 10)
                            ForEach(0..<engine.currentIndex, id: \.self) { idx in
                                let track = engine.queue[idx]
                                RushSwipeActionRow(
                                    leading: RushSwipeActionConfig(
                                        title: "Play Next",
                                        systemImage: "text.insert",
                                        tint: appState.palette.accent
                                    ) {
                                        engine.playNext(track)
                                    },
                                    trailing: RushSwipeActionConfig(
                                        title: "Remove",
                                        systemImage: "trash.fill",
                                        tint: RushTheme.destructive
                                    ) {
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
                                        accent: appState.palette.accent,
                                        isPlaying: false
                                    ) {
                                        engine.play(track: track, inQueue: engine.queue)
                                    }
                                    .opacity(0.68)
                                }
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

private struct QueueReorderDropDelegate: DropDelegate {
    let targetIndex: Int
    @Binding var draggedIndex: Int?
    let reduceMotion: Bool
    let engine: DualDeckAudioEngine

    func dropEntered(info: DropInfo) {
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
        return true
    }
}

private struct QueueTrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isDraggable: Bool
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
                } else if isDraggable && isHovering {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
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
