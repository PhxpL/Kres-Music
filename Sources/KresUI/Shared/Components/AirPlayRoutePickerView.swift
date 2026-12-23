import AVKit
import SwiftUI

@MainActor
struct AirPlayRoutePickerView {
    let activeTint: Color
    let buttonTint: Color

    final class Coordinator {
        var lastActiveTint: Color?
        var lastButtonTint: Color?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
}

#if os(macOS)
extension AirPlayRoutePickerView: NSViewRepresentable {
    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(.white, for: .normalHighlighted)
        updateNSView(picker, context: context)
        return picker
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        if context.coordinator.lastButtonTint != buttonTint {
            nsView.setRoutePickerButtonColor(NSColor(buttonTint), for: .normal)
            context.coordinator.lastButtonTint = buttonTint
        }
        if context.coordinator.lastActiveTint != activeTint {
            nsView.setRoutePickerButtonColor(NSColor(activeTint), for: .active)
            nsView.setRoutePickerButtonColor(NSColor(activeTint), for: .activeHighlighted)
            context.coordinator.lastActiveTint = activeTint
        }
    }
}
#else
extension AirPlayRoutePickerView: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        updateUIView(picker, context: context)
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        if context.coordinator.lastButtonTint != buttonTint {
            uiView.tintColor = UIColor(buttonTint)
            context.coordinator.lastButtonTint = buttonTint
        }
        if context.coordinator.lastActiveTint != activeTint {
            uiView.activeTintColor = UIColor(activeTint)
            context.coordinator.lastActiveTint = activeTint
        }
    }
}
#endif
