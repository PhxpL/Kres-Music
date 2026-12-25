#if os(iOS)
import SwiftUI

/// What the trackpad, the scroll wheel and the space bar do on a Mac. Touch has its own gestures.
extension View {
    func trackpadSwipeSkip(
        enabled: Bool = true,
        reduceMotion: Bool = false,
        onNext: @escaping () -> Void,
        onPrevious: @escaping () -> Void
    ) -> some View {
        self
    }

    func trackpadRowSwipe(
        offset: Binding<CGFloat>,
        onDrag: @escaping (CGFloat) -> Void,
        onEnd: @escaping (CGFloat) -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        self
    }

    func scrollWheelVolume(volume: Binding<Float>, sensitivity: Float = 0.0045) -> some View {
        self
    }

    func scrollWheelScratch(isEnabled: Bool, onScroll: @escaping @MainActor (ScratchScroll) -> Void) -> some View {
        self
    }

    func spacebarPlayPause(onToggle: @escaping () -> Void) -> some View {
        self
    }

    func trackpadSwipeNavigate(
        canGoBack: Bool,
        canGoForward: Bool,
        reduceMotion: Bool = false,
        onBack: @escaping () -> Void,
        onForward: @escaping () -> Void
    ) -> some View {
        self
    }
}
#endif
