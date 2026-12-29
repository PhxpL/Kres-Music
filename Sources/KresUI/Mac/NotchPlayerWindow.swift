#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Fixed-size transparent hosting view that passes clicks outside the visible notch rect
/// straight through to the menu bar and windows beneath it — giving pure 120Hz SwiftUI
/// spring animations without AppKit `NSWindow.setFrame` jitter.
private final class NotchPassthroughHostingView<Content: View>: NSHostingView<Content> {
    var activeHitRect: CGRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        let effectiveRect: CGRect = isFlipped
            ? activeHitRect
            : CGRect(
                x: activeHitRect.origin.x,
                y: bounds.height - activeHitRect.origin.y - activeHitRect.height,
                width: activeHitRect.width,
                height: activeHitRect.height
            )
        guard effectiveRect.contains(local) else { return nil }
        return super.hitTest(point)
    }
}

/// Dynamic Island / Notch Playback Live Activity anchored flush to the MacBook camera housing
/// (or floating cleanly beneath the menu bar on external displays).
@MainActor
final class NotchPlayerWindowController {
    static let shared = NotchPlayerWindowController()

    private var panel: NSPanel?
    private var hostingView: NotchPassthroughHostingView<AnyView>?
    private weak var appState: AppState?
    private var screenObserver: NSObjectProtocol?
    private var appObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var topEdgeMouseMonitor: Any?
    private var hoverExitTask: Task<Void, Never>?

    private(set) var isHovering = false
    private(set) var isPinnedExpanded = false
    private var isHiddenForFullScreen = false
    private var cachedTrackId: String?
    private var cachedRestingWidth: CGFloat = NotchWidthCalculator.compactWidth

    private static let envelopePaddingX: CGFloat = 36
    private static let envelopeBottomPad: CGFloat = 28

    var isExpanded: Bool { isHovering || isPinnedExpanded }
    var isVisible: Bool { panel?.isVisible ?? false }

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
        recalculateRestingWidth(appState: appState)
        if panel == nil { makePanel(appState: appState) }
        refreshFullScreenState()
        positionStaticEnvelope()
    }

    func updateHitRect(_ rect: CGRect) {
        hostingView?.activeHitRect = rect
    }

    func setHovering(_ hovering: Bool) {
        guard let appState else { return }
        hoverExitTask?.cancel()
        hoverExitTask = nil
        guard appState.customization.notchExpandOnHover else {
            if isHovering { isHovering = false }
            return
        }
        if hovering {
            isHovering = true
        } else {
            hoverExitTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard !Task.isCancelled, let self else { return }
                self.isHovering = false
            }
        }
    }

    func setPinnedExpanded(_ pinned: Bool) {
        hoverExitTask?.cancel()
        hoverExitTask = nil
        isPinnedExpanded = pinned
    }

    private func currentMetrics(appState: AppState) -> NotchScreenMetrics? {
        let mode = appState.customization.notchDisplayMode
        guard let screen = targetScreen(mode: mode) else { return nil }
        var metrics = NotchScreenMetrics.from(screen)
        if mode == .alwaysUnderMenuBar {
            metrics = NotchScreenMetrics(
                frame: metrics.frame,
                visibleFrame: metrics.visibleFrame,
                safeAreaTop: 0,
                auxLeftWidth: 0,
                auxRightWidth: 0
            )
        }
        return metrics
    }

    private func recalculateRestingWidth(appState: AppState) {
        let custom = appState.customization
        let metrics = currentMetrics(appState: appState)
        let screenWidth = metrics?.frame.width ?? 1440
        let hasNotch = metrics?.hasNotch ?? false
        let notchWidth = metrics?.hardwareNotchWidth ?? 0
        let flankingBase = hasNotch ? notchWidth + 84 : NotchWidthCalculator.compactWidth

        switch custom.notchWidthMode {
        case .compact:
            cachedTrackId = nil
            cachedRestingWidth = flankingBase
            return
        case .wide:
            cachedTrackId = nil
            cachedRestingWidth = min(460, screenWidth - 140)
            return
        case .custom:
            cachedTrackId = nil
            cachedRestingWidth = min(max(CGFloat(custom.notchCustomWidth), flankingBase), screenWidth - 100)
            return
        case .autoFitPerSong:
            break
        }

        if custom.notchRestingStyle == .minimalEqualizer {
            cachedTrackId = nil
            cachedRestingWidth = hasNotch ? notchWidth + 80 : 204
            return
        }

        let trackId = appState.engine.currentTrack?.id
        let doc = appState.currentLyrics
        if appState.notchShowsLyrics, custom.notchRestingStyle == .lyricsAndArtwork,
           let doc, doc.isSynced, !doc.lines.isEmpty {
            let key = "\(trackId ?? "none"):\(doc.lines.count):\(Int(notchWidth))"
            if cachedTrackId != key {
                cachedTrackId = key
                let measured = NotchWidthCalculator.fixedWidth(forLines: doc.lines.map(\.text), screenWidth: screenWidth)
                cachedRestingWidth = max(flankingBase, min(measured, 460))
            }
        } else {
            cachedTrackId = trackId
            cachedRestingWidth = flankingBase
        }
    }

    private func makePanel(appState: AppState) {
        let root = AnyView(
            NotchPlayerRootView(
                restingWidthProvider: { [weak self] in self?.cachedRestingWidth ?? NotchWidthCalculator.compactWidth },
                metricsProvider: { [weak self] in
                    guard let self, let appState = self.appState else { return nil }
                    return self.currentMetrics(appState: appState)
                },
                onHitRectChanged: { [weak self] in self?.updateHitRect($0) },
                onHoverChanged: { [weak self] in self?.setHovering($0) },
                onPinnedChanged: { [weak self] in self?.setPinnedExpanded($0) }
            )
            .environment(appState)
            .preferredColorScheme(.dark)
        )

        let hosting = NotchPassthroughHostingView(rootView: root)
        hosting.sizingOptions = []

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 220),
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
        panel.contentView = hosting

        self.hostingView = hosting
        self.panel = panel
    }

    private func tearDownPanel() {
        hoverExitTask?.cancel()
        hoverExitTask = nil
        removeTopEdgeMouseMonitor()
        hostingView = nil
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
            return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main
                ?? NSScreen.screens.first
        }
    }

    private func positionStaticEnvelope() {
        guard let panel, let appState, let metrics = currentMetrics(appState: appState) else { return }
        if isHiddenForFullScreen {
            panel.orderOut(nil)
            return
        }
        let contentMaxW = max(cachedRestingWidth, max(CGFloat(appState.customization.notchExpandedWidth), 420))
        let envelopeW = min(contentMaxW + Self.envelopePaddingX * 2, metrics.frame.width - 16)
        let expandedH = max(CGFloat(appState.customization.notchExpandedHeight), 124)
        let belowNotchMaxH: CGFloat = expandedH + 24 + Self.envelopeBottomPad
        let frame: CGRect
        if metrics.hasNotch {
            let totalH = metrics.safeAreaTop + belowNotchMaxH
            frame = CGRect(x: metrics.frame.midX - envelopeW / 2, y: metrics.frame.maxY - totalH, width: envelopeW, height: totalH)
        } else {
            let totalH: CGFloat = expandedH + 34 + Self.envelopeBottomPad
            frame = CGRect(
                x: metrics.frame.midX - envelopeW / 2,
                y: metrics.visibleFrame.maxY - totalH - 4,
                width: envelopeW,
                height: totalH
            )
        }

        if abs(panel.frame.width - frame.width) > 0.5
            || abs(panel.frame.height - frame.height) > 0.5
            || abs(panel.frame.origin.x - frame.origin.x) > 0.5
            || abs(panel.frame.origin.y - frame.origin.y) > 0.5 {
            panel.setFrame(frame, display: true, animate: false)
        }
        panel.orderFrontRegardless()
    }

    private func installObservers() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addMainObserver(NSApplication.didChangeScreenParametersNotification) { [weak self] in
            self?.positionStaticEnvelope()
        }
        appObserver = NSWorkspace.shared.notificationCenter.addMainObserver(NSWorkspace.didActivateApplicationNotification) { [weak self] in
            self?.refreshFullScreenState()
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addMainObserver(NSWorkspace.activeSpaceDidChangeNotification) { [weak self] in
            self?.refreshFullScreenState()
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
                positionStaticEnvelope()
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
            positionStaticEnvelope()
        }
    }

    private func installTopEdgeMouseMonitorIfNeeded() {
        guard topEdgeMouseMonitor == nil else { return }
        topEdgeMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            Task { @MainActor in self?.refreshFullScreenState() }
        }
    }

    private func removeTopEdgeMouseMonitor() {
        if let topEdgeMouseMonitor {
            NSEvent.removeMonitor(topEdgeMouseMonitor)
            self.topEdgeMouseMonitor = nil
        }
    }
}

private extension NotificationCenter {
    func addMainObserver(_ name: Notification.Name, handler: @escaping @MainActor () -> Void) -> NSObjectProtocol {
        addObserver(forName: name, object: nil, queue: .main) { _ in
            Task { @MainActor in handler() }
        }
    }
}

// MARK: - Root & Content Views

private struct NotchPlayerRootView: View {
    @Environment(AppState.self) private var appState
    let restingWidthProvider: () -> CGFloat
    let metricsProvider: () -> NotchScreenMetrics?
    let onHitRectChanged: (CGRect) -> Void
    let onHoverChanged: (Bool) -> Void
    let onPinnedChanged: (Bool) -> Void

    var body: some View {
        NotchPlayerContentView(
            restingWidthProvider: restingWidthProvider,
            metricsProvider: metricsProvider,
            onHitRectChanged: onHitRectChanged,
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
    @Namespace private var artNamespace

    let restingWidthProvider: () -> CGFloat
    let metricsProvider: () -> NotchScreenMetrics?
    let onHitRectChanged: (CGRect) -> Void
    let onHoverChanged: (Bool) -> Void
    let onPinnedChanged: (Bool) -> Void

    @State private var isHovering = false
    @State private var isPinnedExpanded = false
    @State private var hoverExitTask: Task<Void, Never>?
    @State private var activeLineIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var custom: FeatureCustomizationStore { appState.customization }
    private var isOpen: Bool { isPinnedExpanded || (isHovering && custom.notchExpandOnHover) }
    private var accentColor: Color { custom.notchAccentColorMode.resolvedColor(albumAccent: appState.palette.accent) }
    private var secondaryAccentColor: Color {
        custom.notchAccentColorMode == .albumAdaptive ? appState.palette.secondaryAccent : accentColor.opacity(0.72)
    }
    private var openSpring: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: custom.notchSpringResponse, dampingFraction: custom.notchSpringDamping)
    }
    private var closeSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .spring(response: max(0.16, custom.notchSpringResponse * 0.84), dampingFraction: min(1.0, custom.notchSpringDamping + 0.08))
    }

    private var metrics: NotchScreenMetrics? { metricsProvider() }
    private var hasNotch: Bool { metrics?.hasNotch ?? false }
    private var topSafeInset: CGFloat { metrics?.contentTopInset ?? 0 }
    private var hardwareNotchWidth: CGFloat { metrics?.hardwareNotchWidth ?? 0 }
    private var showsLyricsChin: Bool {
        custom.notchRestingStyle == .lyricsAndArtwork
            && appState.notchShowsLyrics
            && appState.currentLyrics?.isSynced == true
            && !(appState.currentLyrics?.lines.isEmpty ?? true)
    }
    private var isPlayingNow: Bool { appState.engine.isPlaying && appState.engine.currentTrack != nil }
    private var isCollapsedIdle: Bool { !isOpen && !isPlayingNow }
    private var earRadius: CGFloat { (hasNotch && !isCollapsedIdle) ? (isOpen ? 16 : 6) : 0 }
    private var bottomRadius: CGFloat {
        let userRadius = CGFloat(custom.notchCornerRadius)
        if isOpen { return max(22, min(28, userRadius + 6)) }
        if isCollapsedIdle { return hasNotch ? 10 : 6 }
        return hasNotch ? min(14, max(10, userRadius)) : min(18, max(14, userRadius))
    }
    private var resolvedRestingWidth: CGFloat {
        _ = (
            custom.notchWidthMode, custom.notchCustomWidth, custom.notchRestingStyle,
            custom.notchDisplayMode, appState.notchShowsLyrics, appState.currentLyrics?.lines.count, appState.engine.currentTrack?.id
        )
        return restingWidthProvider()
    }
    private var islandWidth: CGFloat {
        let resting = resolvedRestingWidth
        if isOpen { return max(resting, CGFloat(custom.notchExpandedWidth)) + (earRadius * 2) }
        if isCollapsedIdle { return hasNotch ? hardwareNotchWidth : 160 }
        return resting + (earRadius * 2)
    }
    private var islandHeight: CGFloat {
        if isOpen {
            let artExtra = max(0, CGFloat(custom.notchArtworkSize) - 48)
            return (hasNotch ? topSafeInset : 8) + CGFloat(custom.notchExpandedHeight) + artExtra
        }
        if isCollapsedIdle { return hasNotch ? topSafeInset : 8 }
        let extraTrans: CGFloat = (showsLyricsChin && custom.notchShowsTranslation) ? 14 : 0
        if hasNotch { return topSafeInset + (showsLyricsChin ? (24 + extraTrans) : 0) }
        return showsLyricsChin ? (44 + extraTrans) : 34
    }
    private var notchShape: KresNotchSilhouette { KresNotchSilhouette(earRadius: earRadius, bottomRadius: bottomRadius) }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        GeometryReader { envelope in
            let restingWidth = resolvedRestingWidth
            let targetWidth = min(islandWidth, envelope.size.width - 8)
            let targetHeight = min(islandHeight, envelope.size.height - 4)
            let hitX = (envelope.size.width - targetWidth) / 2
            let hitRect = CGRect(x: hitX, y: 0, width: targetWidth, height: targetHeight)

            ZStack(alignment: .top) {
                Color.clear
                islandContainer(engine: engine, hasTrack: hasTrack, width: targetWidth, height: targetHeight)
            }
            .frame(width: envelope.size.width, height: envelope.size.height, alignment: .top)
            .animation(closeSpring, value: restingWidth)
            .onChange(of: hitRect, initial: true) { _, newRect in onHitRectChanged(newRect) }
        }
        .animation(isOpen ? openSpring : closeSpring, value: isOpen)
        .animation(isPlayingNow ? openSpring : closeSpring, value: isPlayingNow)
        .animation(closeSpring, value: showsLyricsChin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch Player")
        .accessibilityAction(named: Text("Play or Pause")) { engine.togglePlayPause() }
        .accessibilityAction(named: Text("Next Song")) { engine.next() }
        .accessibilityAction(named: Text("Previous Song")) { engine.previous() }
        .accessibilityAction(named: Text(isOpen ? "Collapse Controls" : "Expand Controls")) { setPinned(!isPinnedExpanded) }
    }

    private func islandContainer(engine: DualDeckAudioEngine, hasTrack: Bool, width: CGFloat, height: CGFloat) -> some View {
        islandBody
            .frame(width: width, height: height, alignment: .top)
            .background(
                NotchBackgroundSurface(
                    surfaceStyle: custom.notchSurfaceStyle,
                    notchShape: notchShape,
                    glassTint: appState.palette.subtleGlassTint,
                    reduceTransparency: reduceTransparency,
                    isOpen: isOpen,
                    hasTrack: hasTrack,
                    isPlaying: engine.isPlaying,
                    glowIntensity: custom.notchGlowIntensity,
                    accentColor: accentColor,
                    secondaryAccentColor: secondaryAccentColor
                )
            )
            .clipShape(notchShape)
            .opacity(isCollapsedIdle && !hasNotch ? 0.01 : 1.0)
            .overlay(alignment: .top) {
                if hasNotch && custom.notchSurfaceStyle == .pureBlack {
                    Rectangle().fill(Color.black).frame(height: 1).padding(.horizontal, earRadius)
                }
            }
            .shadow(
                color: Color.black.opacity(isOpen ? 0.58 : (hasNotch || isCollapsedIdle ? 0.0 : 0.34)),
                radius: isOpen ? 16 : 8,
                x: 0,
                y: isOpen ? 8 : 3
            )
            .compositingGroup()
            .contentShape(Rectangle())
            .onTapGesture { if !isOpen { setPinned(true) } }
            .onHover { handleHover($0) }
            .trackpadSwipeSkip(
                enabled: hasTrack && custom.notchSwipeToSkip,
                reduceMotion: reduceMotion,
                onNext: { engine.next() },
                onPrevious: { engine.previous() }
            )
            .scrollWheelVolume(
                volume: Binding(get: { engine.volume }, set: { if custom.notchScrollForVolume { engine.volume = $0 } })
            )
    }

    @ViewBuilder
    private var islandBody: some View {
        if isOpen {
            NotchExpandedPlaybackView(
                accentColor: accentColor,
                secondaryAccentColor: secondaryAccentColor,
                reduceMotion: reduceMotion,
                artNamespace: artNamespace,
                activeLineIndex: $activeLineIndex
            )
            .padding(.top, hasNotch ? topSafeInset + 2 : 10)
            .padding(.horizontal, earRadius + 18)
            .padding(.bottom, 12)
            .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else if isCollapsedIdle {
            Color.clear.transition(.opacity)
        } else {
            NotchRestingPlaybackView(
                hasNotch: hasNotch,
                topSafeInset: topSafeInset,
                hardwareNotchWidth: hardwareNotchWidth,
                showsLyricsChin: showsLyricsChin,
                accentColor: accentColor,
                secondaryAccentColor: secondaryAccentColor,
                reduceMotion: reduceMotion,
                artNamespace: artNamespace,
                activeLineIndex: $activeLineIndex
            )
            .padding(.horizontal, earRadius + 11)
            .transition(.opacity)
        }
    }

    private func handleHover(_ hovering: Bool) {
        hoverExitTask?.cancel()
        hoverExitTask = nil
        if hovering {
            isHovering = true
            onHoverChanged(true)
        } else {
            hoverExitTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard !Task.isCancelled else { return }
                isHovering = false
                onHoverChanged(false)
            }
        }
    }

    private func setPinned(_ pinned: Bool) {
        hoverExitTask?.cancel()
        hoverExitTask = nil
        isPinnedExpanded = pinned
        onPinnedChanged(pinned)
    }
}
#endif
