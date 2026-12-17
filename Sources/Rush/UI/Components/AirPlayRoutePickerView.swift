import AVKit
import SwiftUI

struct AirPlayRoutePickerView: NSViewRepresentable {
    var activeTintColor: NSColor = .systemPink
    var buttonTintColor: NSColor = NSColor.white.withAlphaComponent(0.82)

    func makeNSView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.isRoutePickerButtonBordered = false
        picker.setRoutePickerButtonColor(buttonTintColor, for: .normal)
        picker.setRoutePickerButtonColor(.white, for: .normalHighlighted)
        picker.setRoutePickerButtonColor(activeTintColor, for: .active)
        picker.setRoutePickerButtonColor(activeTintColor, for: .activeHighlighted)
        return picker
    }

    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {
        nsView.setRoutePickerButtonColor(buttonTintColor, for: .normal)
        nsView.setRoutePickerButtonColor(activeTintColor, for: .active)
    }
}
