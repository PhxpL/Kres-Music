#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Fixed-size transparent hosting view that passes clicks outside the visible notch rect
/// straight through to the menu bar and windows beneath it — giving pure 120Hz SwiftUI
/// spring animations without AppKit `NSWindow.setFrame` jitter.
private final class NotchPassthroughHostingView<Content: View>: NSHostingView<Content> {
    /// Hit-test rect in SwiftUI top-left coordinates (`y == 0` at the top edge).
    var activeHitRect: CGRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        // `point` is in superview coordinates; convert to local view bounds.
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
/// Uses a fixed-size transparent `NSPanel` so every open/close transition runs purely as a
/// 120Hz SwiftUI spring with concave top "ears" melting seamlessly into the physical bezel.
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

    // Generous static envelope so shadow, concave ears, and expanded layout never clip or resize NSWindow.
    private static let envelopePaddingX: CGFloat = 36
    private static let envelopeBottomPad: CGFloat = 28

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

        recalculateRestingWidth(appState: appState)

        if panel == nil {
            makePanel(appState: appState)
        }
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

        // On notched MacBooks, resting width hugs the physical notch symmetrically with compact art & EQ ears.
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
                let measured = NotchWidthCalculator.fixedWidth(
                    forLines: doc.lines.map(\.text),
                    screenWidth: screenWidth
                )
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
                onHitRectChanged: { [weak self] rect in
                    self?.updateHitRect(rect)
                },
                onHoverChanged: { [weak self] hovering in
                    self?.setHovering(hovering)
                },
                onPinnedChanged: { [weak self] pinned in
                    self?.setPinnedExpanded(pinned)
                }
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
            return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        }
    }

    /// Positions the static transparent envelope once (or when screen changes). Never animates
    /// `NSWindow.setFrame` on hover/open so SwiftUI drives 100% of the spring motion smoothly.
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
            frame = CGRect(x: metrics.frame.midX - envelopeW / 2, y: metrics.visibleFrame.maxY - totalH - 4, width: envelopeW, height: totalH)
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
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.positionStaticEnvelope()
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

// MARK: - Concave Dynamic Island Silhouette (Original MIT Geometry)

private struct KresNotchSilhouette: InsettableShape {
    var earRadius: CGFloat
    var bottomRadius: CGFloat
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(earRadius, bottomRadius) }
        set {
            earRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func inset(by amount: CGFloat) -> KresNotchSilhouette {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rawRect: CGRect) -> Path {
        let rect = rawRect.insetBy(dx: insetAmount, dy: insetAmount)
        let ear = max(0, min(earRadius, rect.width / 4, rect.height / 2))
        let bot = max(0, min(bottomRadius - insetAmount, (rect.width - ear * 2) / 2, rect.height - ear))

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bot))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear + bot, y: rect.maxY),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear - bot, y: rect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bot),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )
        p.closeSubpath()
        return p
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

    private var accentColor: Color {
        custom.notchAccentColorMode.resolvedColor(albumAccent: appState.palette.accent)
    }

    private var secondaryAccentColor: Color {
        custom.notchAccentColorMode == .albumAdaptive ? appState.palette.secondaryAccent : accentColor.opacity(0.72)
    }

    private var openSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .spring(response: custom.notchSpringResponse, dampingFraction: custom.notchSpringDamping)
    }

    private var closeSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .spring(
                response: max(0.16, custom.notchSpringResponse * 0.84),
                dampingFraction: min(1.0, custom.notchSpringDamping + 0.08)
            )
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

    private var isPlayingNow: Bool {
        appState.engine.isPlaying && appState.engine.currentTrack != nil
    }

    /// True when the notch should collapse completely into the hardware bezel (or disappear on non-notch screens).
    private var isCollapsedIdle: Bool {
        !isOpen && !isPlayingNow
    }

    private var earRadius: CGFloat {
        guard hasNotch else { return 0 }
        if isCollapsedIdle { return 0 }
        return isOpen ? 16 : 6
    }

    private var bottomRadius: CGFloat {
        let userRadius = CGFloat(custom.notchCornerRadius)
        if isOpen {
            return max(22, min(28, userRadius + 6))
        }
        if isCollapsedIdle { return hasNotch ? 10 : 6 }
        return hasNotch ? min(14, max(10, userRadius)) : min(18, max(14, userRadius))
    }

    /// Touches observed width/lyric inputs so SwiftUI reactively re-reads `cachedRestingWidth`
    /// whenever the user changes width mode, custom width, or resting style.
    private var resolvedRestingWidth: CGFloat {
        let _ = (
            custom.notchWidthMode,
            custom.notchCustomWidth,
            custom.notchRestingStyle,
            custom.notchDisplayMode,
            appState.notchShowsLyrics,
            appState.currentLyrics?.lines.count,
            appState.engine.currentTrack?.id
        )
        return restingWidthProvider()
    }

    private var islandWidth: CGFloat {
        let resting = resolvedRestingWidth
        if isOpen {
            return max(resting, CGFloat(custom.notchExpandedWidth)) + (earRadius * 2)
        }
        if isCollapsedIdle {
            return hasNotch ? hardwareNotchWidth : 160
        }
        return resting + (earRadius * 2)
    }

    private var islandHeight: CGFloat {
        if isOpen {
            let artExtra = max(0, CGFloat(custom.notchArtworkSize) - 48)
            return (hasNotch ? topSafeInset : 8) + CGFloat(custom.notchExpandedHeight) + artExtra
        }
        if isCollapsedIdle {
            return hasNotch ? topSafeInset : 8
        }
        if hasNotch {
            let extraTrans: CGFloat = (showsLyricsChin && custom.notchShowsTranslation) ? 14 : 0
            return topSafeInset + (showsLyricsChin ? (24 + extraTrans) : 0)
        }
        let extraTrans: CGFloat = (showsLyricsChin && custom.notchShowsTranslation) ? 14 : 0
        return showsLyricsChin ? (44 + extraTrans) : 34
    }

    private var notchShape: KresNotchSilhouette {
        KresNotchSilhouette(earRadius: earRadius, bottomRadius: bottomRadius)
    }

    var body: some View {
        let engine = appState.engine
        let hasTrack = engine.currentTrack != nil

        GeometryReader { envelope in
            let restingWidth = resolvedRestingWidth
            let w = min(islandWidth, envelope.size.width - 8)
            let h = min(islandHeight, envelope.size.height - 4)
            let hitX = (envelope.size.width - w) / 2
            // Store in SwiftUI top-left coordinates; NotchPassthroughHostingView adapts for `isFlipped`.
            let hitRect = CGRect(x: hitX, y: 0, width: w, height: h)

            ZStack(alignment: .top) {
                Color.clear

                islandBody(engine: engine, hasTrack: hasTrack)
                    .frame(width: w, height: h, alignment: .top)
                    .background(backgroundSurface(hasTrack: hasTrack))
                    .clipShape(notchShape)
                    .opacity(isCollapsedIdle && !hasNotch ? 0.01 : 1.0)
                    .overlay(alignment: .top) {
                        // Seamless 1pt top bridge hides subpixel anti-aliasing against the MacBook bezel.
                        if hasNotch && custom.notchSurfaceStyle == .pureBlack {
                            Rectangle()
                                .fill(Color.black)
                                .frame(height: 1)
                                .padding(.horizontal, earRadius)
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
                    .onTapGesture {
                        if !isOpen {
                            setPinned(true)
                        }
                    }
                    .onHover { hovering in
                        handleHover(hovering)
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
            .frame(width: envelope.size.width, height: envelope.size.height, alignment: .top)
            .animation(closeSpring, value: restingWidth)
            .onChange(of: hitRect, initial: true) { _, newRect in
                onHitRectChanged(newRect)
            }
        }
        .animation(isOpen ? openSpring : closeSpring, value: isOpen)
        .animation(isPlayingNow ? openSpring : closeSpring, value: isPlayingNow)
        .animation(closeSpring, value: showsLyricsChin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch Player")
        .accessibilityAction(named: Text("Play or Pause")) { engine.togglePlayPause() }
        .accessibilityAction(named: Text("Next Song")) { engine.next() }
        .accessibilityAction(named: Text("Previous Song")) { engine.previous() }
        .accessibilityAction(named: Text(isOpen ? "Collapse Controls" : "Expand Controls")) {
            setPinned(!isPinnedExpanded)
        }
    }

    // MARK: - Surface

    @ViewBuilder
    private func backgroundSurface(hasTrack: Bool) -> some View {
        ZStack {
            switch custom.notchSurfaceStyle {
            case .pureBlack:
                Color.black
            case .liquidGlass:
                Color.black.opacity(reduceTransparency ? 0.96 : 0.88)
                    .overlay {
                        Color.clear.rustGlassMaterial(
                            .regular,
                            in: notchShape,
                            tint: appState.palette.subtleGlassTint,
                            interactive: false,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                        .opacity(0.45)
                    }
            }

            if isOpen, hasTrack, !reduceTransparency, custom.notchGlowIntensity > 0.01 {
                let glowOpacity = appState.engine.isPlaying
                    ? custom.notchGlowIntensity
                    : custom.notchGlowIntensity * 0.4
                RadialGradient(
                    colors: [
                        accentColor.opacity(0.65),
                        secondaryAccentColor.opacity(0.28),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.16, y: 0.58),
                    startRadius: 4,
                    endRadius: 150
                )
                .opacity(glowOpacity)
                .drawingGroup()
                .animation(.easeInOut(duration: 0.45), value: appState.engine.isPlaying)
                .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Content Switching

    @ViewBuilder
    private func islandBody(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        if isOpen {
            expandedPlaybackView(engine: engine, hasTrack: hasTrack)
                .padding(.top, hasNotch ? topSafeInset + 2 : 10)
                .padding(.horizontal, earRadius + 18)
                .padding(.bottom, 12)
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else if isCollapsedIdle {
            Color.clear
                .transition(.opacity)
        } else {
            restingPlaybackView(engine: engine, hasTrack: hasTrack)
                .padding(.horizontal, earRadius + 11)
                .transition(.opacity)
        }
    }

    // MARK: - Resting Playback Live Activity

    @ViewBuilder
    private func restingPlaybackView(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        if hasNotch {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if appState.notchShowsArtwork {
                        ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 5, targetSize: 22)
                            .frame(width: 21, height: 21)
                            .scaleEffect(engine.isPlaying || !hasTrack ? 1.0 : 0.85)
                            .matchedGeometryEffect(id: "notchArt", in: artNamespace)
                            .animation(.spring(response: 0.32, dampingFraction: 0.78), value: engine.isPlaying)
                    } else {
                        Color.clear.frame(width: 21, height: 21)
                    }

                    Spacer(minLength: hardwareNotchWidth)

                    if appState.notchShowsEqualizer {
                        NotchSpectrumBars(
                            isPlaying: engine.isPlaying && hasTrack,
                            primaryColor: accentColor,
                            secondaryColor: secondaryAccentColor,
                            reduceMotion: reduceMotion
                        )
                        .frame(width: 22, height: 14)
                    } else {
                        Color.clear.frame(width: 22, height: 14)
                    }
                }
                .frame(height: max(30, topSafeInset))

                if showsLyricsChin {
                    restingLyricLine(engine: engine)
                        .padding(.bottom, 5)
                }
            }
        } else {
            HStack(spacing: 10) {
                if appState.notchShowsArtwork {
                    ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 5, targetSize: 22)
                        .frame(width: 21, height: 21)
                        .scaleEffect(engine.isPlaying || !hasTrack ? 1.0 : 0.85)
                        .matchedGeometryEffect(id: "notchArt", in: artNamespace)
                }

                if custom.notchRestingStyle == .minimalEqualizer {
                    Spacer(minLength: 8)
                } else if showsLyricsChin {
                    restingLyricLine(engine: engine)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    fallbackTitle(engine: engine)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if appState.notchShowsEqualizer {
                    NotchSpectrumBars(
                        isPlaying: engine.isPlaying && hasTrack,
                        primaryColor: accentColor,
                        secondaryColor: secondaryAccentColor,
                        reduceMotion: reduceMotion
                    )
                    .frame(width: 22, height: 14)
                }
            }
            .frame(minHeight: 34)
            .padding(.vertical, showsLyricsChin ? 4 : 0)
        }
    }

    @ViewBuilder
    private func restingLyricLine(engine: DualDeckAudioEngine) -> some View {
        if let doc = appState.currentLyrics, doc.isSynced, !doc.lines.isEmpty {
            VStack(alignment: hasNotch ? .center : .leading, spacing: 1) {
                if let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                    LiveLyricLine(
                        line: doc.lines[activeLineIndex],
                        engine: engine,
                        offsetSeconds: appState.lyricsOffsetSeconds,
                        isPlaying: engine.isPlaying,
                        fontSize: 12,
                        alignment: hasNotch ? .center : .leading,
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
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.60))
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
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            if engine.currentTrack?.isExplicit == true {
                ExplicitBadge(style: .compact)
            }
            if let artist = engine.currentTrack?.artistDisplay {
                Text("· \(artist)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
        }
    }

    // MARK: - Expanded Playback Live Activity (Tight Compact Proportions)

    @ViewBuilder
    private func expandedPlaybackView(engine: DualDeckAudioEngine, hasTrack: Bool) -> some View {
        let artSize = CGFloat(custom.notchArtworkSize)
        VStack(spacing: 8) {
            // Header row: Artwork + Title/Artist + Visualizer centered over trailing time label.
            HStack(alignment: .center, spacing: 11) {
                Button {
                    MainWindow.show()
                } label: {
                    HStack(alignment: .center, spacing: 11) {
                        ArtworkImage(
                            url: engine.currentTrack?.mediumArtworkURL,
                            cornerRadius: max(9, artSize * 0.22),
                            targetSize: artSize
                        )
                        .frame(width: artSize, height: artSize)
                        .overlay {
                            RoundedRectangle(cornerRadius: max(9, artSize * 0.22), style: .continuous)
                                .fill(Color.black.opacity(engine.isPlaying || !hasTrack ? 0 : 0.34))
                        }
                        .scaleEffect(engine.isPlaying || !hasTrack ? 1.0 : 0.88)
                        .matchedGeometryEffect(id: "notchArt", in: artNamespace)
                        .animation(
                            .spring(response: custom.notchSpringResponse, dampingFraction: custom.notchSpringDamping),
                            value: engine.isPlaying
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if engine.currentTrack?.isExplicit == true {
                                    ExplicitBadge(style: .compact)
                                }
                            }

                            Text(engine.currentTrack?.artistDisplay ?? "KresMusic")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(hasTrack ? accentColor : .white.opacity(0.58))
                                .lineLimit(1)

                            if let doc = appState.currentLyrics, doc.isSynced,
                               let activeLineIndex, doc.lines.indices.contains(activeLineIndex) {
                                Text(doc.lines[activeLineIndex].text)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.52))
                                    .lineLimit(1)
                                    .transition(.opacity)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open KresMusic")
                .accessibilityValue(
                    engine.currentTrack.map { "\($0.title), \($0.artistDisplay)" } ?? String(localized: "Not Playing")
                )

                if appState.notchShowsEqualizer {
                    NotchSpectrumBars(
                        isPlaying: engine.isPlaying && hasTrack,
                        primaryColor: accentColor,
                        secondaryColor: secondaryAccentColor,
                        reduceMotion: reduceMotion
                    )
                    .frame(width: 24, height: 16)
                    .frame(width: 40) // Matches trailing time label width so bars align cleanly above it.
                }
            }
            .frame(height: artSize)

            // Slim interactive progress scrubber (isolated so 4 Hz position updates don't re-render the Notch subtree).
            if custom.notchShowProgressOnHover {
                NotchScrubberView(
                    engine: engine,
                    hasTrack: hasTrack,
                    accentColor: accentColor
                )
            }

            // Tight centered transport controls
            HStack(spacing: 20) {
                if custom.notchShowLikeOnHover, let track = engine.currentTrack {
                    let liked = appState.isTrackLiked(track.id)
                    NotchTransportButton(
                        symbol: liked ? "heart.fill" : "heart",
                        size: 13.5,
                        tint: liked ? accentColor : .white.opacity(0.68),
                        help: liked ? "Unlike" : "Like"
                    ) {
                        appState.toggleLike(track: track)
                        RushHaptics.alignment()
                    }
                } else {
                    Color.clear.frame(width: 26, height: 26)
                }

                NotchTransportButton(symbol: "backward.fill", size: 15, help: "Previous") {
                    engine.previous()
                }

                NotchTransportButton(
                    symbol: engine.isPlaying ? "pause.fill" : "play.fill",
                    size: 18,
                    prominent: true,
                    help: engine.isPlaying ? "Pause" : "Play"
                ) {
                    engine.togglePlayPause()
                }

                NotchTransportButton(symbol: "forward.fill", size: 15, help: "Next") {
                    engine.next()
                }

                NotchTransportButton(
                    symbol: "arrow.up.left.and.arrow.down.right",
                    size: 11.5,
                    tint: .white.opacity(0.58),
                    help: "Open KresMusic"
                ) {
                    MainWindow.show()
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .trackingOptionalActiveLine(of: appState.currentLyrics, appState: appState, index: $activeLineIndex)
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

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct NotchScrubberView: View {
    let engine: DualDeckAudioEngine
    let hasTrack: Bool
    let accentColor: Color

    @State private var isScrubbing = false
    @State private var scrubFraction: Double = 0

    var body: some View {
        HStack(spacing: 8) {
            Text(formatTime(isScrubbing ? scrubFraction * engine.duration : engine.position))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: 36, alignment: .leading)

            GeometryReader { geo in
                let liveFraction = engine.duration > 0 ? min(max(engine.position / engine.duration, 0), 1) : 0
                let fraction = isScrubbing ? scrubFraction : liveFraction
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 4)
                        .scaleEffect(y: isScrubbing ? 1.5 : 1.0)
                    Capsule()
                        .fill(hasTrack ? accentColor : Color.white.opacity(0.45))
                        .frame(width: max(0, geo.size.width * fraction), height: 4)
                        .scaleEffect(y: isScrubbing ? 1.5 : 1.0)
                }
                .animation(.easeOut(duration: 0.14), value: isScrubbing)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard hasTrack, engine.duration > 0 else { return }
                            isScrubbing = true
                            scrubFraction = min(max(Double(value.location.x / max(1, geo.size.width)), 0), 1)
                        }
                        .onEnded { value in
                            guard hasTrack, engine.duration > 0 else { return }
                            let target = min(max(Double(value.location.x / max(1, geo.size.width)), 0), 1) * engine.duration
                            engine.seek(to: target)
                            isScrubbing = false
                        }
                )
            }
            .frame(height: 12)

            PlayerRemainingTimeButton(
                position: isScrubbing ? scrubFraction * engine.duration : engine.position,
                duration: engine.duration,
                playbackRate: Double(engine.playbackRate),
                font: .system(size: 11, weight: .medium).monospacedDigit(),
                foregroundColor: .white.opacity(0.62)
            )
            .frame(width: 40, alignment: .trailing)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct NotchTransportButton: View {
    let symbol: String
    let size: CGFloat
    var prominent: Bool = false
    var tint: Color = .white
    let help: LocalizedStringKey
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride
    @State private var hovering = false

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: prominent ? 34 : 26, height: prominent ? 34 : 26)
                .background(
                    prominent
                        ? Color.white.opacity(hovering ? 0.22 : 0.14)
                        : Color.white.opacity(hovering ? 0.12 : 0.0),
                    in: Circle()
                )
                .scaleEffect(hovering ? (reduceMotion ? 1.0 : 1.04) : 1.0)
                .animation(RustGlassTuning.snap(reduceMotion: reduceMotion), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

private struct NotchSpectrumBars: View {
    let isPlaying: Bool
    let primaryColor: Color
    let secondaryColor: Color
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: !isPlaying || reduceMotion)) { context in
            let moment = isPlaying ? MusicPulse.shared.moment(at: context.date) : .silence
            let bass = CGFloat(moment.bass)
            let mid = CGFloat(moment.mid)
            let treble = CGFloat(moment.treble)
            let levels: [CGFloat] = isPlaying
                ? [
                    max(0.20, min(0.95, bass * 0.90 + 0.14)),
                    max(0.28, min(1.00, bass * 0.65 + mid * 0.55 + 0.18)),
                    max(0.32, min(1.00, mid * 1.15 + 0.22)),
                    max(0.24, min(0.96, mid * 0.55 + treble * 0.65 + 0.16)),
                    max(0.18, min(0.90, treble * 0.95 + 0.14)),
                ]
                : [0.22, 0.22, 0.22, 0.22, 0.22]

            HStack(alignment: .center, spacing: 2.0) {
                ForEach(0..<5, id: \.self) { index in
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [primaryColor, secondaryColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 2.4, height: max(2.6, 14 * levels[index]))
                }
            }
        }
        .listensToSong(isPlaying)
        .accessibilityHidden(true)
    }
}

private extension View {
    @ViewBuilder
    func trackingOptionalActiveLine(of document: LyricDocument?, appState: AppState, index: Binding<Int?>) -> some View {
        if let document {
            self.trackingActiveLine(of: document, appState: appState, index: index)
        } else {
            self
        }
    }
}
#endif
