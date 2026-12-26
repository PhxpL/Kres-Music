#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Fills the locked screen with the song that is playing. Nothing here runs until the Mac locks with the
/// setting on, or someone asks for the preview.
@MainActor
final class LockScreenWallpaper {
    static let shared = LockScreenWallpaper()

    private enum Kind { case lock, preview }

    private struct Pane {
        let window: LockScreenWindow
        /// Where its playback buttons are, from the top left of the window.
        var buttons = CGRect.null
    }

    private static let previewLasts: TimeInterval = 60

    private var appState: AppState?
    private var observers: [NSObjectProtocol] = []

    private var kind: Kind?
    private var rule = LockScreenRule()
    private var phase = LockScreenRule.Phase.hidden
    private var panes: [Pane] = []
    private var stage = LockScreenStage()
    private var watch: Task<Void, Never>?
    private var startedAt: TimeInterval = 0
    /// macOS can report the lock a little after it says so.
    private var hasSeenLock = false
    private var lastClick: TimeInterval = 0
    private var lastClickElsewhere: TimeInterval = -.infinity
    private var displayActivity: (any NSObjectProtocol)?

    func start(appState: AppState) {
        guard observers.isEmpty else { return }
        self.appState = appState
        func observe(
            _ center: NotificationCenter, _ name: Notification.Name,
            _ action: @escaping @MainActor (LockScreenWallpaper) -> Void
        ) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { action(.shared) }
            })
        }
        let system = DistributedNotificationCenter.default()
        observe(system, Notification.Name("com.apple.screenIsLocked")) { $0.locked() }
        observe(system, Notification.Name("com.apple.screenIsUnlocked")) { if $0.kind == .lock { $0.end() } }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.screensDidSleepNotification) { $0.pauseWatching() }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { $0.resumeWatching() }
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
    }

    private func locked() {
        guard let appState, appState.lockScreenWallpaper, LockScreenSpace.isAvailable else { return }
        if kind == .preview { end() }
        begin(.lock)
    }

    /// The same picture over the desktop, until a key is pressed.
    func preview(appState: AppState) {
        guard kind == nil, appState.engine.currentTrack != nil, !appState.isPrivateSession else { return }
        self.appState = appState
        begin(.preview)
    }

    // MARK: - From lock to unlock

    private func begin(_ kind: Kind) {
        guard self.kind == nil else { return }
        self.kind = kind
        rule = LockScreenRule(startsPaused: kind == .preview)
        phase = .hidden
        startedAt = Self.now
        lastClick = startedAt
        lastClickElsewhere = -.infinity
        hasSeenLock = false
        resumeWatching()
    }

    private func end() {
        watch?.cancel()
        watch = nil
        kind = nil
        phase = .hidden
        keepDisplayOn(false)
        closePanes()
    }

    /// Nobody sees a display that is off, so the video and the watching stop with it.
    private func pauseWatching() {
        watch?.cancel()
        watch = nil
        stage.isSeen = false
        keepDisplayOn(false)
    }

    private func resumeWatching() {
        guard kind != nil, watch == nil else { return }
        if case .shown = phase { stage.isSeen = true }
        watch = Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    private func screensChanged() {
        guard kind != nil, !panes.isEmpty else { return }
        closePanes()
        phase = .hidden
    }

    private func look() {
        guard let kind, let appState else { return }
        if kind == .lock {
            let isLocked = Self.isScreenLocked
            // The word that the Mac is unlocked can come late, and the picture must not outstay the lock.
            if hasSeenLock && !isLocked { return end() }
            hasSeenLock = hasSeenLock || isLocked
        } else if Self.now - startedAt > Self.previewLasts {
            return end()
        }

        noticeClick()
        let engine = appState.engine
        let next = rule.phase(at: LockScreenRule.Moment(
            isLocked: (kind == .preview || appState.lockScreenWallpaper) && appState.proAccess.isOpen,
            hasSong: engine.currentTrack != nil,
            isPlaying: engine.isPlaying,
            // A locked screen is there for everyone in the room to read.
            isPrivate: appState.isPrivateSession,
            sinceLock: Self.now - startedAt,
            sinceKey: min(Self.since(.keyDown), Self.since(.flagsChanged)),
            sinceClick: Self.now - lastClickElsewhere,
            sinceMove: min(Self.since(.mouseMoved), Self.since(.leftMouseDown))
        ))
        if next != phase { change(to: next) }
        if case .shown = phase, kind == .lock {
            keepDisplayOn(appState.lockScreenStaysOn && engine.isPlaying)
        } else {
            keepDisplayOn(false)
        }
    }

    private func change(to next: LockScreenRule.Phase) {
        phase = next
        switch next {
        case .hidden:
            if kind == .preview { end() } else { closePanes() }
        case .aside:
            guard kind == .lock else { return end() }
            stage.isSeen = false
            for pane in panes {
                // Clicks have to reach the lock screen from the first moment, not after the fade.
                pane.window.ignoresMouseEvents = true
                Self.fade(pane.window, to: 0, seconds: 0.18)
            }
        case .shown(let controls):
            stage.showsControls = controls
            stage.isSeen = true
            guard panes.isEmpty else {
                for pane in panes {
                    pane.window.ignoresMouseEvents = false
                    Self.fade(pane.window, to: 1, seconds: 0.5)
                }
                return
            }
            openPanes()
        }
    }

    // MARK: - Windows

    private func openPanes() {
        guard let kind, let appState else { return }
        let screens = kind == .lock ? NSScreen.screens : [NSApp.keyWindow?.screen ?? NSScreen.main].compactMap { $0 }
        for (index, screen) in screens.enumerated() {
            let window = LockScreenWindow(over: screen, isPreview: kind == .preview)
            panes.append(Pane(window: window))
            let pane = LockScreenPane(stage: stage, isPreview: kind == .preview) { [weak self] frame in
                guard let self, self.panes.indices.contains(index) else { return }
                self.panes[index].buttons = frame
            }
            window.contentView = LockScreenHostingView(rootView: pane.environment(appState))
            window.alphaValue = 0
            if kind == .preview {
                window.makeKeyAndOrderFront(nil)
            } else {
                window.orderFrontRegardless()
                guard LockScreenSpace.raise(window) else {
                    return closePanes()
                }
                // Changing the layer can move the window.
                window.setFrame(screen.frame, display: true)
            }
            Self.fade(window, to: 1, seconds: 0.6)
        }
    }

    private func closePanes() {
        let windows = panes.map(\.window)
        panes = []
        stage.isSeen = false
        // The next lock starts with a stage of its own, so this one can fade out in peace.
        stage = LockScreenStage()
        for window in windows {
            window.ignoresMouseEvents = true
            Self.fade(window, to: 0, seconds: 0.25)
        }
        guard !windows.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            for window in windows {
                window.orderOut(nil)
                // Stops the video and everything else that was drawn.
                window.contentView = nil
                window.close()
            }
        }
    }

    private static func fade(_ window: NSWindow, to alpha: CGFloat, seconds: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = seconds
            window.animator().alphaValue = alpha
        }
    }

    // MARK: - What the person does

    /// How long ago, and nothing more: which key it was stays unknown, and no permission is needed.
    private static func since(_ event: CGEventType) -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: event)
    }

    private func noticeClick() {
        let click = Self.now - Self.since(.leftMouseDown)
        guard click > lastClick + 0.05 else { return }
        lastClick = click
        let point = NSEvent.mouseLocation
        let isOnButton = stage.showsControls && panes.contains { pane in
            guard !pane.buttons.isNull, !pane.window.ignoresMouseEvents else { return false }
            let frame = pane.window.frame
            return CGRect(
                x: frame.minX + pane.buttons.minX, y: frame.maxY - pane.buttons.maxY,
                width: pane.buttons.width, height: pane.buttons.height
            ).insetBy(dx: -14, dy: -14).contains(point)
        }
        if !isOnButton { lastClickElsewhere = click }
    }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private static var isScreenLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func keepDisplayOn(_ isOn: Bool) {
        let allowKeepAwake = isOn && !ProcessInfo.processInfo.isLowPowerModeEnabled
        if allowKeepAwake, displayActivity == nil {
            displayActivity = ProcessInfo.processInfo.beginActivity(
                options: .idleDisplaySleepDisabled, reason: "Showing the song on the lock screen"
            )
        } else if !allowKeepAwake, let displayActivity {
            ProcessInfo.processInfo.endActivity(displayActivity)
            self.displayActivity = nil
        }
    }
}

/// What the windows on every screen have in common.
@MainActor
@Observable
final class LockScreenStage {
    var showsControls = false
    var isSeen = false
}

private struct LockScreenPane: View {
    @Environment(AppState.self) private var appState
    let stage: LockScreenStage
    let isPreview: Bool
    let onButtonsMove: @MainActor (CGRect) -> Void

    var body: some View {
        LockScreenScene(
            showsControls: stage.showsControls,
            isSeen: stage.isSeen,
            hint: isPreview ? "Press any key to close" : "Press any key to unlock",
            onButtonsMove: onButtonsMove
        )
        .environment(\.rustGlassTintLevel, appState.glassTintLevel)
        .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        .preferredColorScheme(.dark)
    }
}

private final class LockScreenWindow: NSPanel {
    private let isPreview: Bool

    init(over screen: NSScreen, isPreview: Bool) {
        self.isPreview = isPreview
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        level = isPreview ? .screenSaver : NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        canBecomeVisibleWithoutLogin = !isPreview
        setFrame(screen.frame, display: false)
    }

    /// Never on the lock screen: what is typed there is a password.
    override var canBecomeKey: Bool { isPreview }
    override var canBecomeMain: Bool { false }

    /// The key that closes the preview does nothing else.
    override func keyDown(with event: NSEvent) {}

    /// Under the menu bar and around the notch too.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class LockScreenHostingView<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        // The window has the size of the screen, whatever is in it.
        sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// The app is not in front while the Mac is locked, and the first click has to work.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
#endif
