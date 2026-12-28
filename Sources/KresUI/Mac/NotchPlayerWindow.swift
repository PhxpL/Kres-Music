#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Dynamic Island / Notch player anchored to the MacBook camera housing (or centered under the menu bar
/// on external displays). Fully customizable from Settings › General › Notch Player.
@MainActor
final class NotchPlayerWindowController {
    static let shared = NotchPlayerWindowController()

    private var panel: NSPanel?
    private weak var appState: AppState?
    private var screenObserver: NSObjectProtocol?
    private var appObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var topEdgeMouseMonitor: Any?

    private(set) var isHovering = false
    private(set) var isPinnedExpanded = false
    private var isHiddenForFullScreen = false
    private var cachedTrackId: String?
    private var cachedWidth: CGFloat = NotchWidthCalculator.compactWidth

    var isExpanded: Bool {
        isHovering || isPinnedExpanded
    }

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func start(appState: AppState) {
        self.appState = appState
        appState.customization.onNotchChange = { [weak self, weak appState] in
            guard let self, let appState else { return }
            self.cachedTrackId = nil
            self.update(appState: appState)
        }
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
        guard let appState else { return }
        let effective = appState.customization.notchExpandOnHover ? hovering : false
        guard isHovering != effective else { return }
        isHovering = effective
        applyGeometry(animated: !appState.reduceMotionOverride)
    }

    func setPinnedExpanded(_ pinned: Bool) {
        guard let appState, isPinnedExpanded != pinned else { return }
        isPinnedExpanded = pinned
        applyGeometry(animated: !appState.reduceMotionOverride)
    }

    private func recalculateSongWidthIfNeeded(appState: AppState) {
        let custom = appState.customization
        let screenWidth = targetScreen(mode: custom.notchDisplayMode)?.frame.width ?? 1440

        switch custom.notchWidthMode {
        case .compact:
            cachedWidth = NotchWidthCalculator.compactWidth
            return
        case .wide:
            cachedWidth = min(480, screenWidth - 140)
            return
        case .custom:
            cachedWidth = min(CGFloat(custom.notchCustomWidth), screenWidth - 100)
            return
        case .autoFitPerSong:
            break
        }

        if custom.notchRestingStyle == .minimalEqualizer {
            cachedWidth = 240
            return
        }

        let trackId = appState.engine.currentTrack?.id
        let doc = appState.currentLyrics
        if appState.notchShowsLyrics, custom.notchRestingStyle == .lyricsAndArtwork,
           let doc, doc.isSynced, !doc.lines.isEmpty {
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
            },
            onPinnedChanged: { [weak self] pinned in
                self?.setPinnedExpanded(pinned)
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
        removeTopEdgeMouseMonitor()
        panel?.contentView = nil
        panel?.close()
        panel = nil
        isHovering = false
        isPinnedExpanded = false
    }

    private func targetScreen(mode: NotchDisplayMode) -> NSScreen? {
        switch mode {
        case .auto, .builtInOnly:
            if let notchScreen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
                return notchScreen
            }
            return mode == .builtInOnly ? NSScreen.screens.first : (NSScreen.main ?? NSScreen.screens.first)
        case .alwaysUnderMenuBar:
            return NSScreen.main ?? NSScreen.screens.first
        case .activeScreen:
            let mouse = NSEvent.mouseLocation
            return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        }
    }

    private func applyGeometry(animated: Bool) {
        guard let panel, let appState else { return }
        let custom = appState.customization
        guard let screen = targetScreen(mode: custom.notchDisplayMode) else { return }

        var metrics = NotchScreenMetrics.from(screen)
        if custom.notchDisplayMode == .alwaysUnderMenuBar {
            metrics = NotchScreenMetrics(
                frame: metrics.frame,
                visibleFrame: metrics.visibleFrame,
                safeAreaTop: 0,
                auxLeftWidth: 0,
                auxRightWidth: 0
            )
        }

        if isHiddenForFullScreen {
            panel.orderOut(nil)
            return
        }

        let restingHeight: CGFloat = (custom.notchShowsTranslation && appState.notchShowsLyrics && custom.notchRestingStyle == .lyricsAndArtwork) ? 50 : 38
        let targetWidth: CGFloat = isExpanded ? max(cachedWidth, 356) : cachedWidth
        let targetHeight: CGFloat = isExpanded ? 104 : restingHeight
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

        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFullScreenState()
            }
        }
    }

    private func refreshFullScreenState() {
        guard let appState, appState.isNotchPlayerEnabled else {
            removeTopEdgeMouseMonitor()
            return
        }
        guard appState.notchHideInFullScreen else {
            removeTopEdgeMouseMonitor()
            if isHiddenForFullScreen {
                isHiddenForFullScreen = false
                applyGeometry(animated: false)
            }
            return
        }

        let custom = appState.customization
        let menuBarHidden = !NSMenu.menuBarVisible()
        if menuBarHidden && custom.notchRevealAtTopEdge {
            installTopEdgeMouseMonitorIfNeeded()
        } else {
            removeTopEdgeMouseMonitor()
        }

        let mouseAtTop: Bool = {
            guard custom.notchRevealAtTopEdge, let screen = targetScreen(mode: custom.notchDisplayMode) else { return false }
            return NSEvent.mouseLocation.y >= screen.frame.maxY - 12
        }()
        let shouldHide = menuBarHidden && !mouseAtTop && !isExpanded
        if shouldHide != isHiddenForFullScreen {
            isHiddenForFullScreen = shouldHide
            applyGeometry(animated: false)
        }
    }

    private func installTopEdgeMouseMonitorIfNeeded() {
        guard topEdgeMouseMonitor == nil else { return }
        topEdgeMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFullScreenState()
            }
        }
    }

    private func removeTopEdgeMouseMonitor() {
        if let topEdgeMouseMonitor {
            NSEvent.removeMonitor(topEdgeMouseMonitor)
            self.topEdgeMouseMonitor = nil
        }
    }
}

private struct NotchPlayerRootView: View {
    @Environment(AppState.self) private var appState
    let onHoverChanged: (Bool) -> Void
    let onPinnedChanged: (Bool) -> Void

    var body: some View {
        NotchPlayerContentView(
            onHoverChanged: onHoverChanged,
            onPinnedChanged: onPinnedChanged
        )
        .environment(\.rustGlassTintLevel, appState.glassTintLevel)
        .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
    }
}

private struct NotchPlayerContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    let onHoverChanged: (Bool) -> Void
    let onPinnedChanged: (Bool) -> Void

    @State private var isHovering = false
    @State private var isPinnedExpanded = false
    @State private var activeLineIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var custom: FeatureCustomizationStore { appState.customization }
    private var showingExpandedControls: Bool {
        isPinnedExpanded || (isHovering && custom.notchExpandOnHover)
    }

    private var attachesToHardwareNotch: Bool {
        custom.notchDisplayMode != .alwaysUnderMenuBar && NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
    }

    private var topSafeInset: CGFloat {
        guard attachesToHardwareNotch else { return 0 }
        return NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })?.safeAreaInsets.top ?? 0
    }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        ZStack(alignment: .bottom) {
            backgroundSurface

            VStack(spacing: 0) {
                if attachesToHardwareNotch {
                    Spacer(minLength: topSafeInset)
                }

                if showingExpandedControls {
                    expandedControls(engine: engine, hasTrack: hasTrack)
                        .transition(.opacity)
                } else {
                    restingStrip(engine: engine, hasTrack: hasTrack)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            .padding(.top, attachesToHardwareNotch ? 2 : 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(pillShape)
        .onTapGesture {
            togglePinned()
        }
        .onHover { hovering in
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
                isHovering = hovering
            }
            onHoverChanged(hovering)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch Player")
        .accessibilityAction(named: Text("Play or Pause")) {
            engine.togglePlayPause()
        }
        .accessibilityAction(named: Text("Next Song")) {
            engine.next()
        }
        .accessibilityAction(named: Text("Previous Song")) {
            engine.previous()
        }
        .accessibilityAction(named: Text(showingExpandedControls ? "Collapse Controls" : "Expand Controls")) {
            togglePinned()
        }
        .trackpadSwipeSkip(
            enabled: hasTrack && custom.notchSwipeToSkip,
            reduceMotion: reduceMotion,
            onNext: { engine.next() },
            onPrevious: { engine.previous() }
        )
        .scrollWheelVolume(
            volume: Binding(
                get: { engine.volume },
                set: { if custom.notchScrollForVolume { engine.volume = $0 } }
            )
        )
    }

    @ViewBuilder
    private var backgroundSurface: some View {
        switch custom.notchSurfaceStyle {
        case .pureBlack:
            pillShape.fill(Color.black)
        case .liquidGlass:
            pillShape
                .fill(Color.clear)
                .rustGlassMaterial(
                    .regular,
                    in: pillShape,
                    tint: appState.palette.subtleGlassTint,
                    interactive: false,
                    reduceTransparency: reduceTransparency,
                    castsShadow: false
                )
        }
    }

    private var pillShape: UnevenRoundedRectangle {
        let bottomRadius = CGFloat(custom.notchCornerRadius)
        let topRadius: CGFloat = attachesToHardwareNotch ? 0 : min(14, bottomRadius)
        return UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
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

            if custom.notchRestingStyle != .minimalEqualizer {
                restingText(engine: engine)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 8)
            }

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
        .frame(minHeight: 26)
    }

    @ViewBuilder
    private func restingText(engine: DualDeckAudioEngine) -> some View {
        if custom.notchRestingStyle == .lyricsAndArtwork,
           appState.notchShowsLyrics,
           let doc = appState.currentLyrics,
           doc.isSynced,
           !doc.lines.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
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

                    if custom.notchShowsTranslation {
                        let extraLines = appState.lyricExtras.lines(for: doc)
                        if extraLines.indices.contains(activeLineIndex),
                           let translation = extraLines[activeLineIndex].translation,
                           !translation.isEmpty {
                            Text(verbatim: translation)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.64))
                                .lineLimit(1)
                        }
                    }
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
                    .foregroundStyle(.white.opacity(0.62))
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
                        .foregroundStyle(.white.opacity(0.66))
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

            if custom.notchShowProgressOnHover || custom.notchShowLikeOnHover {
                HStack(spacing: 8) {
                    if custom.notchShowLikeOnHover, let track = engine.currentTrack {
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

                    if custom.notchShowProgressOnHover {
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
                            foregroundColor: .white.opacity(0.64)
                        )
                    } else {
                        Spacer(minLength: 0)
                    }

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
    }

    private func togglePinned() {
        let next = !isPinnedExpanded
        withAnimation(reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22)) {
            isPinnedExpanded = next
        }
        onPinnedChanged(next)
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

/// Three-bar song-colored equalizer driven by `MusicPulse`.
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
