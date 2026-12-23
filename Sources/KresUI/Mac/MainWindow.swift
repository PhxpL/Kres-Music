#if os(macOS)
import AppKit
import SwiftUI

/// The window with the sidebar and pages, as opposed to Settings and the floating panels.
@MainActor
enum MainWindow {
    static let id = "main"
    fileprivate static var openNew: (() -> Void)?

    static var current: NSWindow? {
        // SwiftUI names a window after its scene, as in "main-AppWindow-1".
        NSApp.windows.first { window in
            window.identifier?.rawValue.hasPrefix(id) == true && (window.isVisible || window.isMiniaturized)
        }
    }

    /// Brings the window to the front, or opens it again after it was closed.
    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        guard let window = current else { openNew?(); return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

/// Lends SwiftUI's way of opening a window to the parts of the app that are not views.
struct MainWindowCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        let _ = MainWindow.openNew = { openWindow(id: MainWindow.id) }
        let _ = PartyWindow.open = { openWindow(id: PartyWindow.id) }
        CommandGroup(replacing: .newItem) {}
        // The way back to a main window that was closed.
        CommandGroup(before: .windowList) {
            Button {
                MainWindow.show()
            } label: {
                Text(verbatim: "KresMusic")
            }
            .keyboardShortcut("0", modifiers: .command)
        }
    }
}

/// A click on the Dock icon. macOS brings back a closed window only when no other window is showing,
/// and it counts desktop lyrics and the mini player as windows.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard hasVisibleWindows, MainWindow.current == nil else { return true }
        MainWindow.show()
        return false
    }
}
#endif
