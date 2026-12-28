#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Pure-black Dynamic Island / Notch player anchored to the MacBook camera housing (or centered under
/// the menu bar on external displays). Shows word-synced lyrics at rest and expands on hover.
@MainActor
final class NotchPlayerWindowController {
    static let shared = NotchPlayerWindowController()

    private var panel: NSPanel?
    private weak var appState: AppState?
    private var screenObserver: NSObjectProtocol?
    private var appObserver: NSObjectProtocol?
    private var fullScreenTimer: Timer?

    private(set) var isHovering = false
    private var isHiddenForFullScreen = false
    private var cachedTrackId: String?
    private var cachedWidth: CGFloat = NotchWidthCalculator.compactWidth
    private var currentMetrics: NotchScreenMetrics?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func start(appState: AppState) {
        self.appState = appState
        installObservers()
        update(appState: appState)
    }

    func toggle(appState: AppState) {
        appState.isNotchPlayerEnabled.toggle()
        update(appState: appState)
    }

    func update(appState: AppState) {
        self.appState = appState
        guard appState.isNotchPlayerEnabled else {
            tearDownPanel()
            return
        }

        recalculateSongWidthIfNeeded(appState: appState)

        if panel == nil {
            panel = makePanel(appState: appState)
        }
        refreshFullScreenState()
        applyGeometry(animated: false)
    }

    func setHovering(_ hovering: Bool) {
        guard isHovering != hovering else { return }
        isHovering = hovering
        applyGeometry(animated: !(appState?.reduceMotionOverride ?? false))
    }

    private func recalculateSongWidthIfNeeded(appState: AppState) {
        let trackId = appState.engine.currentTrack?.id
        let doc = appState.currentLyrics
        let screenWidth = targetScreen()?.frame.width ?? 1440

        if appState.notchShowsLyrics, let doc, doc.isSynced, !doc.lines.isEmpty {
            let cacheKey = "\(trackId ?? "none"):\(doc.lines.count)"
            if cachedTrackId != cacheKey {
                cachedTrackId = cacheKey
                cachedWidth = NotchWidthCalculator.fixedWidth(
                    forLines: doc.lines.map(\.text),
                    screenWidth: screenWidth
                )
            }
        } else {
            cachedTrackId = trackId
            cachedWidth = NotchWidthCalculator.compactWidth
        }
    }

    private func makePanel(appState: AppState) -> NSPanel {
        let contentView = NotchPlayerRootView(
            onHoverChanged: { [weak self] hovering in
                self?.setHovering(hovering)
            }
        )
        .environment(appState)
        .preferredColorScheme(.dark)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: cachedWidth, height: 42),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: contentView)
        return panel
    }

    private func tearDownPanel() {
        panel?.contentView = nil
        panel?.close()
        panel = nil
        isHovering = false
    }

    private func targetScreen() -> NSScreen? {
        // Prefer the built-in notch display if available; otherwise the main screen.
        if let notchScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notchScreen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func applyGeometry(animated: Bool) {
        guard let panel, let screen = targetScreen() else { return }
        let metrics = NotchScreenMetrics.from(screen)
        currentMetrics = metrics

        if isHiddenForFullScreen {
            panel.orderOut(nil)
            return
        }

        let targetWidth: CGFloat = isHovering ? max(cachedWidth, 356) : cachedWidth
        let targetHeight: CGFloat = isHovering ? 104 : 38
        let frame = metrics.panelFrame(pillWidth: targetWidth, pillHeight: targetHeight)

        if abs(panel.frame.width - frame.width) > 0.5
            || abs(panel.frame.height - frame.height) > 0.5
            || abs(panel.frame.origin.x - frame.origin.x) > 0.5
            || abs(panel.frame.origin.y - frame.origin.y) > 0.5 {
            panel.setFrame(frame, display: true, animate: animated)
        }
        panel.orderFrontRegardless()
    }

    private func installObservers() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.applyGeometry(animated: false)
            }
        }

        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFullScreenState()
            }
        }

        fullScreenTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFullScreenState()
            }
        }
    }

    private func refreshFullScreenState() {
        guard let appState, appState.isNotchPlayerEnabled else { return }
        guard appState.notchHideInFullScreen else {
            if isHiddenForFullScreen {
                isHiddenForFullScreen = false
                applyGeometry(animated: false)
            }
            return
        }

        let menuBarHidden = !NSMenu.menuBarVisible()
        let mouseAtTop: Bool = {
            guard let screen = targetScreen() else { return false }
            return NSEvent.mouseLocation.y >= screen.frame.maxY - 12
        }()
        let shouldHide = menuBarHidden && !mouseAtTop && !isHovering
        if shouldHide != isHiddenForFullScreen {
            isHiddenForFullScreen = shouldHide
            applyGeometry(animated: false)
        }
    }
}

private struct NotchPlayerRootView: View {
    @Environment(AppState.self) private var appState
    let onHoverChanged: (Bool) -> Void

    var body: some View {
        NotchPlayerContentView(onHoverChanged: onHoverChanged)
            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
    }
}

private struct NotchPlayerContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    let onHoverChanged: (Bool) -> Void

    @State private var isHovering = false
    @State private var activeLineIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var hasNotchDisplay: Bool {
        NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
    }

    private var topSafeInset: CGFloat {
        NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })?.safeAreaInsets.top ?? 0
    }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        ZStack(alignment: .bottom) {
            pillShape
                .fill(Color.black)

            VStack(spacing: 0) {
                if hasNotchDisplay {
                    Spacer(minLength: topSafeInset)
                }

                if isHovering {
                    expandedControls(engine: engine, hasTrack: hasTrack)
                        .transition(.opacity)
                } else {
                    restingStrip(engine: engine, hasTrack: hasTrack)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .padding(.top, hasNotchDisplay ? 2 : 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(pillShape)
        .onHover { hovering in
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
                isHovering = hovering
            }
            onHoverChanged(hovering)
        }
        .trackpadSwipeSkip(
            enabled: hasTrack,
            reduceMotion: reduceMotion,
            onNext: { engine.next() },
            onPrevious: { engine.previous() }
        )
        .scrollWheelVolume(
            volume: Binding(
                get: { engine.volume },
                set: { engine.volume = $0 }
            )
        )
    }

    private var pillShape: UnevenRoundedRectangle {
        let topRadius: CGFloat = hasNotchDisplay ? 0 : 14
        return UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: 16,
            bottomTrailingRadius: 16,
            topTrailingRadius: topRadius,
            style: .continuous
        )
    }

    // MARK: - Idle / Resting Strip

    @ViewBuilder
    private func restingStrip(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        HStack(spacing: 10) {
            if appState.notchShowsArtwork {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 5, targetSize: 22)
                    .frame(width: 22, height: 22)
            }

            restingText(engine: engine)
                .frame(maxWidth: .infinity, alignment: .leading)

            if appState.notchShowsEqualizer {
                NotchMiniEqualizer(
                    isPlaying: engine.isPlaying && hasTrack,
                    primaryColor: appState.palette.accent,
                    secondaryColor: appState.palette.secondaryAccent,
                    reduceMotion: reduceMotion
                )
                .frame(width: 16, height: 14)
            }
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private func restingText(engine: DualDeckAudioEngine) -> some View {
        if appState.notchShowsLyrics,
           let doc = appState.currentLyrics,
           doc.isSynced,
           !doc.lines.isEmpty {
            Group {
                if let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                    LiveLyricLine(
                        line: doc.lines[activeLineIndex],
                        engine: engine,
                        offsetSeconds: appState.lyricsOffsetSeconds,
                        isPlaying: engine.isPlaying,
                        fontSize: 13.5,
                        alignment: .leading,
                        reduceMotion: reduceMotion
                    )
                    .lineLimit(1)
                    .id(activeLineIndex)
                } else {
                    fallbackTitle(engine: engine)
                }
            }
            .trackingActiveLine(of: doc, appState: appState, index: $activeLineIndex)
        } else {
            fallbackTitle(engine: engine)
        }
    }

    private func fallbackTitle(engine: DualDeckAudioEngine) -> some View {
        HStack(spacing: 5) {
            Text(engine.currentTrack?.title ?? "KresMusic")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            if engine.currentTrack?.isExplicit == true {
                ExplicitBadge(style: .compact)
            }
            if let artist = engine.currentTrack?.artistDisplay {
                Text("· \(artist)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Expanded Hover Controls

    @ViewBuilder
    private func expandedControls(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 9, targetSize: 42)
                    .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if engine.currentTrack?.isExplicit == true {
                            ExplicitBadge(style: .compact)
                        }
                    }
                    Text(engine.currentTrack?.artistDisplay ?? "KresMusic")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    notchIconButton("backward.fill", help: "Previous") { engine.previous() }
                    notchIconButton(engine.isPlaying ? "pause.fill" : "play.fill", help: engine.isPlaying ? "Pause" : "Play", prominent: true) {
                        engine.togglePlayPause()
                    }
                    notchIconButton("forward.fill", help: "Next") { engine.next() }
                }
                .environment(\.layoutDirection, .leftToRight)
            }

            HStack(spacing: 8) {
                if let track = engine.currentTrack {
                    let liked = appState.isTrackLiked(track.id)
                    Button {
                        appState.toggleLike(track: track)
                        RushHaptics.alignment()
                    } label: {
                        Image(systemName: liked ? "heart.fill" : "heart")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(liked ? appState.accent : .white.opacity(0.68))
                    }
                    .buttonStyle(.plain)
                    .help(liked ? "Unlike" : "Like")
                }

                // Slim progress bar
                GeometryReader { geo in
                    let progress = engine.duration > 0 ? min(max(engine.position / engine.duration, 0), 1) : 0
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule()
                            .fill(hasTrack ? appState.palette.accent : Color.white.opacity(0.45))
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 3)

                PlayerRemainingTimeButton(
                    position: engine.position,
                    duration: engine.duration,
                    playbackRate: Double(engine.playbackRate),
                    font: .system(size: 10, weight: .medium),
                    foregroundColor: .white.opacity(0.62)
                )

                Button {
                    MainWindow.show()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                }
                .buttonStyle(.plain)
                .help("Open KresMusic")
            }
        }
    }

    private func notchIconButton(_ symbol: String, help: LocalizedStringKey, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 13 : 11.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: prominent ? 28 : 24, height: prominent ? 28 : 24)
                .background(
                    prominent ? Color.white.opacity(0.20) : Color.white.opacity(0.08),
                    in: Circle()
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Three-bar song-colored equalizer driven by `MusicPulse` (same Dynamic Island feel as iOS).
private struct NotchMiniEqualizer: View {
    let isPlaying: Bool
    let primaryColor: Color
    let secondaryColor: Color
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isPlaying || reduceMotion)) { context in
            let moment = isPlaying ? MusicPulse.shared.moment(at: context.date) : .silence
            let levels: [CGFloat] = isPlaying
                ? [
                    max(0.22, min(1.0, CGFloat(moment.bass) * 1.15 + 0.18)),
                    max(0.26, min(1.0, CGFloat(moment.mid) * 1.25 + 0.22)),
                    max(0.20, min(1.0, CGFloat(moment.treble) * 1.20 + 0.16))
                ]
                : [0.24, 0.24, 0.24]

            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [primaryColor, secondaryColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 3, height: max(3.5, 14 * levels[index]))
                }
            }
        }
        .listensToSong(isPlaying)
        .accessibilityHidden(true)
    }
}
#endif
