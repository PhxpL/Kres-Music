import RushCore
import SwiftUI

enum LockScreenStyle: String, CaseIterable, Identifiable {
    case fullScreen, centered, sideBySide, corner

    var id: String { rawValue }

    init(saved: String?) { self = saved.flatMap(Self.init) ?? .fullScreen }

    var name: LocalizedStringKey {
        switch self {
        case .fullScreen: "Full Screen"
        case .centered: "Centered"
        case .sideBySide: "Side by Side"
        case .corner: "Corner"
        }
    }
}

/// The song as a wallpaper: its cover, moving when the album has a moving one, with the time and the song's name.
struct LockScreenScene: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    let showsControls: Bool
    /// False while something else is in front, so that nothing moves for nobody.
    let isSeen: Bool
    var hint: LocalizedStringKey?
    /// The small picture in Settings asks no one for a moving cover.
    var findsMovingCover = true
    var onButtonsMove: @MainActor (CGRect) -> Void = { _ in }

    @AppStorage("rush.station.ambientVideo") private var stationAmbientVideoEnabled = true
    @State private var loop: URL?

    private var track: Track? { appState.engine.currentTrack }
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var isMoving: Bool { isSeen && appState.engine.isPlaying && !reduceMotion && !appState.isBatterySaverActive }
    private var isLiveStation: Bool { appState.engine.currentAsset?.isLive == true }
    private var shouldShowStationAmbientVideo: Bool {
        findsMovingCover && isSeen && isLiveStation && stationAmbientVideoEnabled && !reduceMotion && !appState.isBatterySaverActive
    }

    private var loopKey: String? {
        guard findsMovingCover, appState.showsMovingCovers, !reduceMotion else { return nil }
        return track.map(MovingCoverStore.key)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                ArtworkMeshBackdrop(palette: appState.palette, isPlaying: isMoving)
                if shouldShowStationAmbientVideo {
                    StationAmbientVideoView(
                        player: appState.engine.activeDeck,
                        isActive: shouldShowStationAmbientVideo,
                        pausesWhenCovered: false
                    )
                    .transition(.opacity)
                } else if appState.lockScreenStyle == .fullScreen {
                    fullCover(size: size)
                    shade
                }
                if appState.customization.lockScreenDimStrength > 0.01 {
                    Color.black.opacity(appState.customization.lockScreenDimStrength)
                        .accessibilityHidden(true)
                }
                Visualizer(style: appState.extras.lockScreenVisualizer, isSeen: isSeen)
                content(size: size)
                LockScreenLyricOverlay(height: size.height)
                HStack(spacing: 6) {
                    KresBrandLogo(size: 16, variant: .white)
                    Text(verbatim: "KresMusic")
                        .font(.kres(11.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .opacity(0.30)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 28)
                .padding(.bottom, 22)
                if isLiveStation && findsMovingCover {
                    StationLiveBadge()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.trailing, 32)
                        .padding(.top, 28)
                        .transition(.opacity)
                }
            }
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.35),
                value: shouldShowStationAmbientVideo
            )
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .task(id: loopKey) {
            loop = nil
            guard loopKey != nil, let track else { return }
            let file = await MovingCoverStore.shared.file(for: track)
            if !Task.isCancelled { loop = file }
        }
        .onAppear {
            guard findsMovingCover else { return }
            StationAmbientVideoCoordinator.shared.setActive(
                shouldShowStationAmbientVideo,
                for: "lockscreen",
                engine: appState.engine
            )
        }
        .onChange(of: shouldShowStationAmbientVideo) { _, active in
            guard findsMovingCover else { return }
            StationAmbientVideoCoordinator.shared.setActive(
                active,
                for: "lockscreen",
                engine: appState.engine
            )
        }
        .onChange(of: appState.engine.currentAsset?.isLive) { _, _ in
            guard findsMovingCover else { return }
            StationAmbientVideoCoordinator.shared.setActive(
                shouldShowStationAmbientVideo,
                for: "lockscreen",
                engine: appState.engine
            )
        }
        .onDisappear {
            guard findsMovingCover else { return }
            StationAmbientVideoCoordinator.shared.setActive(
                false,
                for: "lockscreen",
                engine: appState.engine
            )
        }
    }

    // MARK: - Picture

    private func fullCover(size: CGSize) -> some View {
        let drifts = isMoving && loop == nil && appState.movingCoversEnabled
        let driftAnimation: Animation? = reduceMotion
            ? nil
            : (drifts ? .easeInOut(duration: 18).repeatForever(autoreverses: true) : .easeOut(duration: 0.8))
        return ArtworkImage(url: track?.highResArtworkURL, cornerRadius: 0, targetSize: max(size.width, size.height))
            .frame(width: size.width, height: size.height)
            // Only the drift repeats, as in the full-screen player.
            .animation(driftAnimation) { cover in
                cover.scaleEffect(drifts ? 1.08 : 1)
            }
            .overlay {
                if let loop {
                    LoopingVideo(file: loop, isPlaying: isMoving, pausesWhenCovered: false, onProgress: { _ in })
                        .id(loop)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: loop)
            .accessibilityHidden(true)
    }

    /// Keeps white text readable on a white cover, and leaves the middle of the picture alone.
    private var shade: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.52), location: 0),
                .init(color: .black.opacity(0.10), location: 0.34),
                .init(color: .black.opacity(0.10), location: 0.56),
                .init(color: .black.opacity(0.68), location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
        .accessibilityHidden(true)
    }

    // MARK: - Words and buttons

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        switch appState.lockScreenStyle {
        case .fullScreen, .centered: column(size: size)
        case .sideBySide: sideBySide(size: size)
        case .corner: corner(size: size)
        }
    }

    private func cover(size: CGFloat) -> some View {
        PlayerCover(
            url: track?.highResArtworkURL,
            loop: loop,
            size: size,
            isMoving: isMoving,
            driftsWhenStill: appState.movingCoversEnabled,
            pausesWhenCovered: false
        )
        .accessibilityHidden(true)
    }

    /// The cover on one side, the time and the song on the other.
    private func sideBySide(size: CGSize) -> some View {
        HStack(spacing: size.width * 0.06) {
            cover(size: min(size.height * 0.56, size.width * 0.38))
            VStack(alignment: .leading, spacing: size.height * 0.05) {
                clock(size: size, alignment: .leading)
                names(size: size, alignment: .leading)
                controls
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 40)
        .frame(width: size.width, height: size.height)
    }

    /// The time large in the middle, the song small in one corner below and the buttons in the other.
    private func corner(size: CGSize) -> some View {
        VStack(spacing: 0) {
            clock(size: size, scale: 1.5)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: size.height * 0.025) {
                cover(size: size.height * 0.2)
                names(size: size, alignment: .leading)
                Spacer(minLength: 0)
                controls
            }
        }
        .foregroundStyle(.white)
        .padding(.top, max(44, size.height * 0.12))
        .padding(.bottom, size.height * 0.06)
        .padding(.horizontal, size.height * 0.07)
        .frame(width: size.width, height: size.height)
    }

    private func column(size: CGSize) -> some View {
        VStack(spacing: 0) {
            clock(size: size)
            Spacer(minLength: 0)
            if appState.lockScreenStyle == .centered {
                cover(size: size.height * 0.5)
                Spacer(minLength: 0)
            }
            names(size: size)
            controls
                .padding(.top, size.height * 0.02)
        }
        .foregroundStyle(.white)
        .padding(.top, max(44, size.height * 0.07))
        .padding(.bottom, size.height * 0.045)
        .padding(.horizontal, 40)
        .frame(width: size.width, height: size.height)
    }

    private func clock(size: CGSize, alignment: HorizontalAlignment = .center, scale: CGFloat = 1) -> some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: alignment, spacing: 0) {
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: max(17, size.height * 0.024), weight: .semibold))
                // Without AM or PM, as macOS shows it here.
                Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                    .font(appState.extras.lockScreenClock.font(size: size.height * 0.12 * scale))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
        }
    }

    private func names(size: CGSize, alignment: HorizontalAlignment = .center) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(verbatim: track?.title ?? "")
                .font(.system(size: max(20, size.height * 0.03), weight: .bold))
            Text(verbatim: track?.artistDisplay ?? "")
                .font(.system(size: max(14, size.height * 0.019), weight: .medium))
                .opacity(0.8)
        }
        .lineLimit(1)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
        .frame(
            maxWidth: min(760, size.width * (alignment == .leading ? 0.45 : 0.8)),
            alignment: Alignment(horizontal: alignment, vertical: .center)
        )
    }

    /// Always takes its place, so the song's name does not jump when the pointer moves.
    private var controls: some View {
        let engine = appState.engine
        return VStack(spacing: 12) {
            if appState.lockScreenButtons {
                HStack(spacing: 14) {
                    Button("Previous", systemImage: "backward.fill") { engine.previous() }
                    Button(engine.isPlaying ? "Pause" : "Play", systemImage: engine.isPlaying ? "pause.fill" : "play.fill") {
                        engine.togglePlayPause()
                    }
                    Button("Next", systemImage: "forward.fill") { engine.next() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.rushIcon)
                .controlSize(.large)
                .environment(\.layoutDirection, .leftToRight)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onButtonsMove($0) }
            }
            if let hint {
                Text(hint)
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.8)
            }
        }
        .opacity(showsControls ? 1 : 0)
        .allowsHitTesting(showsControls)
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: showsControls)
    }
}

/// Isolated lyric overlay so active-line updates never invalidate `LockScreenScene.body`.
private struct LockScreenLyricOverlay: View {
    @Environment(AppState.self) private var appState
    let height: CGFloat
    @State private var activeLineIndex: Int?

    var body: some View {
        Group {
            if appState.customization.lockScreenShowsLyrics,
               let doc = appState.currentLyrics,
               doc.isSynced {
                Color.clear
                    .trackingActiveLine(of: doc, appState: appState, index: $activeLineIndex)
                    .overlay {
                        if let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                            VStack {
                                Spacer()
                                Text(verbatim: doc.lines[activeLineIndex].text)
                                    .font(.system(size: max(18, height * 0.028), weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .shadow(color: .black.opacity(0.65), radius: 8, y: 2)
                                    .padding(.horizontal, 60)
                                    .padding(.bottom, height * 0.08)
                            }
                        }
                    }
                    .allowsHitTesting(false)
            }
        }
    }
}
