import SwiftUI

/// The one look for the app's buttons: a soft glass capsule, filled with the accent for the main
/// action, and a circle for icons. Destructive buttons turn red by their role.
///
/// Set only the size with `.controlSize`; fonts, padding and colours belong here.
struct RushButtonStyle: ButtonStyle {
    enum Kind {
        case standard, prominent, icon
    }

    var kind: Kind = .standard

    func makeBody(configuration: Configuration) -> some View {
        RushButtonBody(kind: kind, configuration: configuration)
    }
}

extension ButtonStyle where Self == RushButtonStyle {
    static var rush: RushButtonStyle { RushButtonStyle() }
    static var rushProminent: RushButtonStyle { RushButtonStyle(kind: .prominent) }
    static var rushIcon: RushButtonStyle { RushButtonStyle(kind: .icon) }

    /// For a choice among several: the chosen one is filled with the accent.
    static func rush(isSelected: Bool) -> RushButtonStyle {
        RushButtonStyle(kind: isSelected ? .prominent : .standard)
    }
}

private struct RushButtonBody: View {
    let kind: RushButtonStyle.Kind
    let configuration: ButtonStyleConfiguration

    @State private var isHovered = false
    @ScaledMetric(relativeTo: .subheadline) private var textPercent: CGFloat = 100
    private var textScale: CGFloat { textPercent / 100 }
    @Environment(AppState.self) private var appState: AppState?
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    var body: some View {
        let pressed = configuration.isPressed
        let shape: RustGlassInnerShape = kind == .icon ? .circle : .capsule

        configuration.label
            .font(.kres(metrics.font, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(SystemDevice.isTouch ? 0.6 : 1)
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .icon ? 0 : metrics.padding)
            .frame(width: kind == .icon ? height : nil, height: height)
            .background {
                RustGlassInnerSurface(kind: surface, shapeStyle: shape, isHovered: isHovered && isEnabled, isPressed: pressed)
            }
            .contentShape(Capsule())
            .fingerSized()
            .opacity(isEnabled ? 1 : 0.42)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(
                pressed ? RustGlassTuning.pressDown(reduceMotion: reduceMotion) : RustGlassTuning.pressRelease(reduceMotion: reduceMotion),
                value: pressed
            )
            .onHover { hovering in
                withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) { isHovered = hovering }
            }
    }

    private var isDestructive: Bool { configuration.role == .destructive }

    private var surface: RustGlassInnerKind {
        guard kind == .prominent else { return .filled }
        return .prominent(isDestructive ? RushTheme.destructiveFill : (appState?.accentFill ?? ArtworkPalette.default.accentFill))
    }

    private var foreground: Color {
        switch kind {
        case .prominent: isDestructive ? .white : (appState?.onAccent ?? .white)
        case .standard, .icon: isDestructive ? RushTheme.destructive : .white
        }
    }

    /// Room for its text at every text size.
    private var height: CGFloat { (metrics.height * textScale).rounded() }

    private struct ButtonMetrics {
        let height: CGFloat
        let padding: CGFloat
        let font: CGFloat
    }

    private var metrics: ButtonMetrics {
        // On a touch screen a little bigger, as the text is.
        if SystemDevice.isTouch {
            return switch controlSize {
            case .mini: ButtonMetrics(height: 26, padding: 10, font: 11)
            case .small: ButtonMetrics(height: 32, padding: 12, font: 12)
            case .large, .extraLarge: ButtonMetrics(height: 44, padding: 20, font: 14)
            default: ButtonMetrics(height: 36, padding: 15, font: 13)
            }
        }
        return switch controlSize {
        case .mini: ButtonMetrics(height: 22, padding: 9, font: 11)
        case .small: ButtonMetrics(height: 26, padding: 11, font: 12)
        case .large, .extraLarge: ButtonMetrics(height: 40, padding: 20, font: 14)
        default: ButtonMetrics(height: 32, padding: 15, font: 13)
        }
    }
}
