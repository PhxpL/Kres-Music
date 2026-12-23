#if os(macOS)
import AppKit

/// The window with the code guests scan. Closing it does not end the party.
@MainActor
enum PartyWindow {
    static let id = "party"
    /// Set by `MainWindowCommands`.
    static var open: (() -> Void)?

    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        open?()
    }
}
#endif
