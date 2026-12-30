import Foundation
import Observation
#if os(macOS)
import AppKit
#endif

/// Tracks whether KresMusic is the actively focused app so decorative animations
/// and live album previews pause immediately when the user switches to another app.
@MainActor
@Observable
public final class AppFocusObserver {
    public static let shared = AppFocusObserver()

    public private(set) var isAppActive: Bool

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    public init() {
        #if os(macOS)
        self.isAppActive = NSApp?.isActive ?? true
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isAppActive = true
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isAppActive = false
                }
            }
        )
        #else
        self.isAppActive = true
        #endif
    }
}
