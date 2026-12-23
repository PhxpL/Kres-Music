#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A light tap in the trackpad or the phone.
enum RushHaptics {
    @MainActor
    static func alignment() {
        #if os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        #else
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    @MainActor
    static func levelChange() {
        #if os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        #else
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    @MainActor
    static func generic() {
        #if os(macOS)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        #else
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    /// Fires an `.alignment` haptic tick when `value` crosses or lands on any detent in `detents`.
    @MainActor
    static func fireIfCrossedDetent(
        from oldValue: Double,
        to newValue: Double,
        detents: [Double],
        tolerance: Double = 0.015
    ) {
        for detent in detents {
            let wasNear = abs(oldValue - detent) <= tolerance
            let isNear = abs(newValue - detent) <= tolerance
            let crossed = (oldValue < detent && newValue > detent) || (oldValue > detent && newValue < detent)
            if (isNear && !wasNear) || crossed {
                alignment()
                return
            }
        }
    }
}
