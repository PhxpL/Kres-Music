import AVKit
import SwiftUI

struct AirPlayRoutePickerView: NSViewRepresentable {
    var activeTintColor: NSColor = .systemPink
    var buttonTintColor: NSColor = NSColor.white.withAlphaComponent(0.82)

    final class Coordinator {
        var lastActiveTint: NSColor?
        var lastButtonTint: NSColor?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(buttonTintColor, for: .normal)
        picker.setRoutePickerButtonColor(.white, for: .normalHighlighted)
        picker.setRoutePickerButtonColor(activeTintColor, for: .active)
        picker.setRoutePickerButtonColor(activeTintColor, for: .activeHighlighted)
        context.coordinator.lastActiveTint = activeTintColor
        context.coordinator.lastButtonTint = buttonTintColor
        return picker
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        if context.coordinator.lastButtonTint != buttonTintColor {
            nsView.setRoutePickerButtonColor(buttonTintColor, for: .normal)
            context.coordinator.lastButtonTint = buttonTintColor
        }
        if context.coordinator.lastActiveTint != activeTintColor {
            nsView.setRoutePickerButtonColor(activeTintColor, for: .active)
            nsView.setRoutePickerButtonColor(activeTintColor, for: .activeHighlighted)
            context.coordinator.lastActiveTint = activeTintColor
        }
    }
}
