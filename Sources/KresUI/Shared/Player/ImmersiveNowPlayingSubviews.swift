import RushCore
import SwiftUI

/// Large enough for a finger, and as it was for a pointer.
private func side(_ size: CGFloat) -> CGFloat { SystemDevice.isTouch ? max(44, size) : size }

// MARK: - Top Liquid Glass Chrome Bar

struct ImmersiveTopChromeBar: View {
    let engine: DualDeckAudioEngine
    let rustCore: RustCoreBridge
    let showsOnlyCover: Bool
    let compactChrome: Bool
    let hasMovingCover: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    @Binding var showAudioPopover: Bool
    @Binding var showStatsPopover: Bool
    @Environment(AppState.self) private var appState

    private var chromePadding: CGFloat { compactChrome ? 18 : 32 }
    private var hasLyrics: Bool { !(appState.currentLyrics?.lines.isEmpty ?? true) }

    private var chromeTint: Color { appState.palette.subtleGlassTint }
    private var barSpacing: CGFloat { compactChrome ? 8 : 12 }

    var body: some View {
        GlassEffectContainer(spacing: barSpacing) {
            HStack(spacing: barSpacing) {
                minimizeButton

                // Understated audio quality indicator (isolated so live codec/rate changes don't re-render the full player).
                if !showsOnlyCover, !compactChrome, let asset = engine.currentAsset {
                    AudioQualityPillView(
                        appState: appState,
                        engine: engine,
                        rustCore: rustCore,
                        asset: asset,
                        chromeTint: chromeTint,
                        reduceTransparency: reduceTransparency,
                        hasMovingCover: hasMovingCover,
                        showStatsPopover: $showStatsPopover,
                        displaySource: Self.displaySource(for:)
                    )
                }

                Spacer(minLength: 4)

                shareMiniFullScreenCapsule

                if !showsOnlyCover, SystemDevice.isTouch && !compactChrome {
                    karaokeButton
                }

                outputAndAudioLabsCapsule
            }
            .frame(height: side(38))
            .padding(.horizontal, chromePadding)
            .padding(.top, SystemDevice.isTouch ? 8 : 36) // Clears macOS window traffic lights cleanly
            .padding(.bottom, 8)
        }
    }

    private var minimizeButton: some View {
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
    }

    // Share Lyrics, Mini Player, and Full Screen (always visible in top-right)
    private var shareMiniFullScreenCapsule: some View {
        HStack(spacing: 2) {
            RustGlassInnerButton(
                kind: .subtle,
                shape: .circle,
                help: "Share Lyrics as a Card or Clip"
            ) {
                appState.shareLyrics(line: appState.activeLyricLineIndex)
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(hasLyrics ? 0.86 : 0.36))
                    .frame(width: side(28), height: side(28))
                    .contentShape(Circle())
            }
            .disabled(!hasLyrics)

            if AppFeature.miniPlayer.isAvailable() {
                RustGlassInnerButton(
                    kind: appState.isMiniPlayerVisible ? .filled : .subtle,
                    shape: .circle,
                    help: appState.isMiniPlayerVisible ? "Hide Mini Player" : "Mini Player"
                ) {
                    appState.toggleMiniPlayer()
                } label: {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(appState.isMiniPlayerVisible ? 1.0 : 0.86))
                        .frame(width: side(28), height: side(28))
                        .contentShape(Circle())
                }
            }

            RustGlassInnerButton(
                kind: appState.isCoverLyricsFullScreen ? .filled : .subtle,
                shape: .circle,
                help: "Full Screen (Cover & Lyrics) · Press Esc to exit"
            ) {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                    appState.enterCoverLyricsFullScreen()
                }
                RushHaptics.alignment()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(appState.isCoverLyricsFullScreen ? 1.0 : 0.86))
                    .frame(width: side(28), height: side(28))
                    .contentShape(Circle())
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, SystemDevice.isTouch ? 0 : 3)
        .fixedSize(horizontal: true, vertical: false)
        .rustGlassMaterial(
            .regular,
            in: Capsule(),
            tint: chromeTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
    }

    // Only an iPad has room for it here. Elsewhere it is in the song's menu.
    private var karaokeButton: some View {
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

    // Unified Output & Audio Labs pill (always visible on every page)
    private var outputAndAudioLabsCapsule: some View {
        HStack(spacing: 4) {
            TrackMomentsButton()
            QueueSnapshotsButton()

            Rectangle()
                .fill(Color.white.opacity(0.16))
                .frame(width: 0.75, height: 14)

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
                    if SystemDevice.isTouch && !compactChrome {
                        Text("Audio Labs")
                            .font(.kres(12, weight: .medium))
                    }
                }
                .foregroundStyle(
                    engine.dspSettings.isAnyProcessingActive
                        ? appState.accent
                        : .white.opacity(showAudioPopover ? 1.0 : 0.86)
                )
                .padding(.horizontal, compactChrome ? 8 : 10)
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
        .fixedSize(horizontal: true, vertical: false)
        .rustGlassMaterial(
            .regular,
            in: Capsule(),
            tint: chromeTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
    }

    private static func displaySource(for clientName: String) -> String {
        switch clientName.uppercased() {
        case "VISIONOS", "IOS", "ANDROID_VR", "WEB_REMIX", "TVHTML5":
            return "YouTube Music"
        default:
            return clientName
        }
    }
}

// MARK: - Compact Stacked Header (Narrow Windows < 740pt)

struct ImmersiveCompactHeader: View {
    let namespace: Namespace.ID
    let engine: DualDeckAudioEngine
    let showsOnlyCover: Bool
    let compactChrome: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    @Binding var isDraggingSeek: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
        let hasTrack = engine.currentTrack != nil

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ArtworkImage(
                    url: engine.currentTrack?.mediumArtworkURL ?? engine.currentTrack?.highResArtworkURL,
                    cornerRadius: 12,
                    targetSize: 72
                )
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
                        ImmersiveLikeButton(track: track, reduceTransparency: reduceTransparency)
                        ImmersiveMoreMenu(
                            track: track,
                            engine: engine,
                            showsOnlyCover: showsOnlyCover,
                            compactChrome: compactChrome,
                            reduceMotion: reduceMotion,
                            reduceTransparency: reduceTransparency
                        )
                    }
                } else {
                    HStack(spacing: 6) {
                        RushHoldSeekButton(
                            helpText: "Previous (Hold to Rewind)",
                            onTap: { engine.previous() },
                            onHoldStep: { engine.seekBy(-4) },
                            label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .contentShape(Circle())
                            }
                        )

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
                            onHoldStep: { engine.seekBy(4) },
                            label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .contentShape(Circle())
                            }
                        )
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
                ImmersiveTransportControls(
                    namespace: namespace,
                    engine: engine,
                    reduceTransparency: reduceTransparency
                )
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
}

// MARK: - Track Actions & Transport

struct ImmersiveLikeButton: View {
    let track: Track
    let reduceTransparency: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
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
}

struct ImmersiveMoreMenu: View {
    let track: Track
    let engine: DualDeckAudioEngine
    let showsOnlyCover: Bool
    let compactChrome: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    var onEnterMinimalFullScreen: (() -> Void)? = nil
    @Environment(AppState.self) private var appState

    var body: some View {
        Menu {
            TrackContextMenu(track: track, queue: engine.queue)
            // What the top row has no room for.
            if showsOnlyCover || compactChrome || !SystemDevice.isTouch {
                Divider()
                Button("Start Karaoke", systemImage: "music.microphone") {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.startKaraoke() }
                }
                Button("Audio Labs", systemImage: "slider.horizontal.3") {
                    appState.showAudioLabsSheet = true
                }
                #if os(macOS)
                if let onEnterMinimalFullScreen {
                    Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                        onEnterMinimalFullScreen()
                    }
                }
                #endif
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
}

struct ImmersiveTransportControls: View {
    let namespace: Namespace.ID
    let engine: DualDeckAudioEngine
    let reduceTransparency: Bool
    @Environment(AppState.self) private var appState

    /// On a touch screen the colour is behind the icon, on a Mac in it.
    private var switchedOn: Color { SystemDevice.isTouch ? appState.onAccent : appState.accent }

    var body: some View {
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
                    onHoldStep: { engine.seekBy(-4) },
                    label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                )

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
                    onHoldStep: { engine.seekBy(4) },
                    label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                )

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
}

// MARK: - Scrubber Cluster

/// Isolated scrubber child view so 4Hz `engine.position` ticks never invalidate
/// `ImmersiveNowPlayingView`, `ArtworkMeshBackdrop` (`MeshGradient`), or the lyrics/queue pane.
struct ImmersiveScrubberCluster: View {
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

// MARK: - Queue Pane

struct ImmersiveQueuePane: View {
    let reduceTransparency: Bool
    @Environment(AppState.self) private var appState

    var body: some View {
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
