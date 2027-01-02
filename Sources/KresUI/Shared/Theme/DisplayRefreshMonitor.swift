import Foundation
import Observation
#if os(macOS)
import AppKit
#endif

/// Tracks the current display's maximum refresh rate so continuous animations adapt automatically:
/// - 60 Hz display: caps at 60 fps (`1/60`) to avoid redundant work.
/// - 120 Hz / 144 Hz (ProMotion / high-refresh) display: unlocks native display cadence (`nil`).
/// - Battery Saver: throttles to 30 fps (`1/30`).
/// - Reduce Motion: throttles to 15 fps (`1/15`).
@MainActor
@Observable
public final class DisplayRefreshMonitor {
    public static let shared = DisplayRefreshMonitor()

    public private(set) var maxRefreshRate: Int

    /// True when the active window is on a display faster than 60 Hz (e.g. 120 Hz ProMotion or 144 Hz external).
    public var isHighRefreshRate: Bool { maxRefreshRate > 60 }

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    public init(initialRefreshRate: Int? = nil) {
        if let initialRefreshRate {
            self.maxRefreshRate = max(1, initialRefreshRate)
            return
        }
        self.maxRefreshRate = Self.currentScreenRefreshRate()
        #if os(macOS)
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didChangeScreenNotification,
            NSWindow.didBecomeKeyNotification,
            NSApplication.didChangeScreenParametersNotification,
        ]
        for name in names {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                    let window = notification.object as? NSWindow
                    Task { @MainActor [weak self, weak window] in
                        self?.refresh(using: window?.screen)
                    }
                }
            )
        }
        #endif
    }

    public func refresh() {
        #if os(macOS)
        refresh(using: nil)
        #endif
    }

    #if os(macOS)
    private func refresh(using preferredScreen: NSScreen?) {
        let rate = Self.currentScreenRefreshRate(preferredScreen: preferredScreen)
        if maxRefreshRate != rate {
            maxRefreshRate = rate
        }
    }

    private static func currentScreenRefreshRate(preferredScreen: NSScreen? = nil) -> Int {
        let screen = preferredScreen ?? NSApp?.keyWindow?.screen ?? NSScreen.main
        return max(1, screen?.maximumFramesPerSecond ?? 60)
    }
    #else
    private static func currentScreenRefreshRate() -> Int { 60 }
    #endif

    /// Computes the optimal `TimelineView(.animation(minimumInterval:))` interval for the current display and power state.
    /// Returns `nil` to follow the full native cadence on high-refresh (>60 Hz) displays.
    public func preferredFrameInterval(reduceMotion: Bool, batterySaver: Bool = false) -> Double? {
        Self.preferredFrameInterval(
            maxRefreshRate: maxRefreshRate,
            reduceMotion: reduceMotion,
            batterySaver: batterySaver
        )
    }

    public static func preferredFrameInterval(
        maxRefreshRate: Int,
        reduceMotion: Bool,
        batterySaver: Bool
    ) -> Double? {
        if reduceMotion { return 1.0 / 15.0 }
        if batterySaver { return 1.0 / 30.0 }
        if maxRefreshRate <= 60 { return 1.0 / 60.0 }
        return nil
    }
}
