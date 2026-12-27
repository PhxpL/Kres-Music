#if os(macOS)
import AppKit
import RushCore

/// Delegates Song Recognition straight into the unified Spotlight Quick Search capsule
/// so Quick Search and ShazamKit listening share a single seamless interface.
@MainActor
final class SongRecognitionWindowController {
    static let shared = SongRecognitionWindowController()

    var isVisible: Bool {
        QuickSearchWindowController.shared.isVisible && QuickSearchWindowController.shared.isListening
    }

    func toggle(appState: AppState) {
        QuickSearchWindowController.shared.toggleListening(appState: appState)
    }

    func showAndListen(appState: AppState) {
        QuickSearchWindowController.shared.show(appState: appState, startRecognition: true)
    }

    func hide(resumePreviousPlayback: Bool = false) {
        QuickSearchWindowController.shared.stopListening(resumePreviousPlayback: resumePreviousPlayback)
    }
}
#endif
