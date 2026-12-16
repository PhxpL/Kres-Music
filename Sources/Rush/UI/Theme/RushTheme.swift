import SwiftUI

/// Solid dark Apple surfaces, 0.5pt hairlines, SF Pro typography,
/// critically damped / momentum springs, and Liquid Glass chrome helpers.
/// Zero gradient backgrounds anywhere — content layer stays solid; glass lives strictly on chrome.
enum RushTheme {
    // MARK: - Solid Dark Surfaces (No Gradients)

    /// Primary receding window/page base (#0B0B0D)
    static let baseBackground = Color(red: 11.0 / 255.0, green: 11.0 / 255.0, blue: 13.0 / 255.0)

    /// Elevated card/row/panel surface (#161619)
    static let elevatedSurface = Color(red: 22.0 / 255.0, green: 22.0 / 255.0, blue: 25.0 / 255.0)

    /// Subtle interactive hover/raised surface (#1E1E22)
    static let elevatedHover = Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 34.0 / 255.0)

    /// Subtle nested inset fill inside elevated cards
    static let insetFill = Color.white.opacity(0.06)

    /// Subtle zebra stripe for dense track tables
    static let zebraStripe = Color.white.opacity(0.03)

    /// Crisp 0.5pt hairline at 12% white
    static let hairline = Color.white.opacity(0.12)

    /// Stronger pill/thumbnail edge
    static let strongHairline = Color.white.opacity(0.18)

    /// Modal backdrop scrim (solid translucent black, no gradient)
    static let modalScrim = Color.black.opacity(0.55)

    // MARK: - Text & Semantic Colors

    static let primaryText = Color.white
    static let secondaryText = Color(red: 142.0 / 255.0, green: 142.0 / 255.0, blue: 147.0 / 255.0)
    static let tertiaryText = Color.white.opacity(0.45)

    /// Apple Music / BitChord playing rose accent (#FB4A62)
    static let playingAccent = Color(red: 251.0 / 255.0, green: 74.0 / 255.0, blue: 98.0 / 255.0)

    /// Destructive action role (#FF453A)
    static let destructive = Color(red: 1.0, green: 69.0 / 255.0, blue: 58.0 / 255.0)

    // MARK: - Layout Metrics

    static let pageGutter: CGFloat = 24
    static let hairlineWidth: CGFloat = 0.5
    static let sidebarWidth: CGFloat = 224
    static let sidePanelWidth: CGFloat = 356
    static let floatingBarHeight: CGFloat = 68

    // MARK: - Typography (Regular, Medium, Semibold, Bold, Heavy — never Light/Ultralight/Thin)

    static func pageTitle(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .bold)
    }

    static func sectionTitle(_ size: CGFloat = 20) -> Font {
        .system(size: size, weight: .bold)
    }

    static let cardTitle = Font.system(size: 13, weight: .semibold)
    static let cardSubtitle = Font.system(size: 12, weight: .regular)
    static let rowTitle = Font.system(size: 14, weight: .medium)
    static let rowTitleActive = Font.system(size: 14, weight: .semibold)
    static let rowSubtitle = Font.system(size: 12, weight: .regular)
    static let metadata = Font.system(size: 11, weight: .medium)
}

// MARK: - Apple Fluid Motion & Accessibility Springs

enum RushMotion {
    /// Default UI spring: critically damped (response 0.35, bounce 0)
    static func ui(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.35, dampingFraction: 1.0)
    }

    /// Momentum / sheet / flick spring: slight bounce (~0.18)
    static func momentum(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.38, dampingFraction: 0.82)
    }

    /// Instant pointer-down press feedback spring
    static func press(reduceMotion: Bool) -> Animation {
        reduceMotion ? .linear(duration: 0.08) : .spring(response: 0.22, dampingFraction: 1.0)
    }

    /// Subtle hover feedback
    static let hover: Animation = .easeOut(duration: 0.12)
}

// MARK: - Instant Pointer-Down Press ButtonStyles

/// Instant press feedback (scale 0.97 on pointer-down) for cards, rows, and custom controls.
struct RushPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    var pressedOpacity: Double = 0.92
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(RushMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Interactive card hover + instant press state (scale 0.97 on press, subtle elevation on hover).
struct RushInteractiveCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(RushMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Hairline & Surface Helpers

struct RushHairline: View {
    var vertical: Bool = false

    var body: some View {
        Rectangle()
            .fill(RushTheme.hairline)
            .frame(width: vertical ? RushTheme.hairlineWidth : nil, height: vertical ? nil : RushTheme.hairlineWidth)
    }
}

extension View {
    /// Solid elevated content card with 0.5pt hairline border (never frosted glass on content!).
    func rushElevatedCard(cornerRadius: CGFloat = 12, fill: Color = RushTheme.elevatedSurface) -> some View {
        self
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
            }
    }

    /// Applies macOS 26 Liquid Glass strictly for functional chrome, with Reduce Transparency fallback.
    @ViewBuilder
    func rushChromeGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        reduceTransparency: Bool = false
    ) -> some View {
        if reduceTransparency {
            self
                .background(RushTheme.elevatedSurface, in: shape)
                .overlay {
                    shape.strokeBorder(RushTheme.strongHairline, lineWidth: RushTheme.hairlineWidth)
                }
        } else {
            let baseGlass: Glass = {
                var g = Glass.regular
                if let tint {
                    g = g.tint(tint)
                }
                if interactive {
                    g = g.interactive()
                }
                return g
            }()
            self.glassEffect(baseGlass, in: shape)
        }
    }

    /// Hairline stroke border helper.
    func rushHairlineBorder<S: InsettableShape>(_ shape: S, color: Color = RushTheme.hairline) -> some View {
        overlay {
            shape.strokeBorder(color, lineWidth: RushTheme.hairlineWidth)
        }
    }
}

// MARK: - Formatting Helpers

func formatTimeDuration(_ seconds: TimeInterval?) -> String {
    guard let seconds, seconds.isFinite, seconds > 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    let hours = total / 3600
    let mins = (total % 3600) / 60
    let secs = total % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, mins, secs)
    }
    return String(format: "%d:%02d", mins, secs)
}
