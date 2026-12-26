#if os(macOS)
import AppKit
import SwiftUI

/// Holds the big screen of a party, on a display other than the one with the player when there is one.
@MainActor
final class PartyStageWindow: NSObject, NSWindowDelegate {
    static let shared = PartyStageWindow()

    private var window: NSWindow?
    private weak var appState: AppState?

    func update(appState: AppState) {
        self.appState = appState
        guard appState.isPartyStageOpen else { return close() }
        if let window { return window.makeKeyAndOrderFront(nil) }

        let home = MainWindow.current?.screen ?? NSScreen.main
        let other = NSScreen.screens.first { $0 != home }
        let place = (other ?? home)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)
        let window = NSWindow(
            contentRect: other == nil ? place.insetBy(dx: place.width * 0.1, dy: place.height * 0.1) : place,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.title = String(localized: "Party Karaoke")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.fullScreenPrimary]
        window.minSize = NSSize(width: 800, height: 450)
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: PartyStage()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .preferredColorScheme(.dark)
        )
        self.window = window
        window.makeKeyAndOrderFront(nil)
        // On the only display it stays a window, or the host could not reach the player.
        if other != nil { window.toggleFullScreen(nil) }
    }

    private func close() {
        guard let window else { return }
        self.window = nil
        if window.styleMask.contains(.fullScreen) {
            // Closed while full screen, it would leave a black display behind.
            window.toggleFullScreen(nil)
            leaving = window
        } else {
            window.delegate = nil
            window.contentView = nil
            window.close()
        }
    }

    /// On its way out of full screen.
    private var leaving: NSWindow?

    func windowDidExitFullScreen(_ notification: Notification) {
        guard let leaving, notification.object as? NSWindow === leaving else { return }
        self.leaving = nil
        leaving.delegate = nil
        leaving.contentView = nil
        leaving.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        window?.contentView = nil
        window = nil
        appState?.closePartyStage()
    }
}
#endif
