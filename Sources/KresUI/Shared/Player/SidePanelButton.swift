import SwiftUI

/// Opens and closes lyrics or the queue beside the page.
struct SidePanelButton: View {
    let mode: SidePanelMode
    let iconSize: CGFloat
    let size: CGFloat
    var opacity = 0.78
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var center: CGPoint?

    var body: some View {
        let isOpen = appState.sidePanel == mode
        RustGlassInnerButton(kind: isOpen ? .filled : .subtle, shape: .circle, help: LocalizedStringKey(mode.rawValue)) {
            withAnimation(RustGlassTuning.smooth(reduceMotion: sysReduceMotion || appState.reduceMotionOverride)) {
                appState.toggleSidePanel(mode, from: center)
            }
        } label: {
            Image(systemName: mode == .queue ? "list.bullet" : isOpen ? "quote.bubble.fill" : "quote.bubble")
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundStyle(isOpen ? appState.accent : .white.opacity(opacity))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .onGeometryChange(for: CGPoint.self) { proxy in
            let frame = proxy.frame(in: .global)
            return CGPoint(x: frame.midX, y: frame.midY)
        } action: { center = $0 }
    }
}
