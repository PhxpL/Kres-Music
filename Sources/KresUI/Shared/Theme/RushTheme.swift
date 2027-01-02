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

    /// Subtle guide/stage canvas surface for animated cards & TV previews
    static let stageTop = Color(red: 0.09, green: 0.11, blue: 0.16)
    static let stageBottom = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let stageBackdrop = LinearGradient(
        colors: [stageTop, stageBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Semantic translucent surface fills (consolidates ad-hoc `.white.opacity(...)`)
    static let surfaceSubtle = Color.white.opacity(0.04)
    static let surfaceCard = Color.white.opacity(0.07)
    static let surfaceHover = Color.white.opacity(0.11)

    /// Subtle nested inset fill inside elevated cards
    static let insetFill = Color.white.opacity(0.06)

    /// Subtle zebra stripe for dense track tables
    static let zebraStripe = Color.white.opacity(0.03)

    /// Crisp 0.5pt hairline at 12% white
    static let hairline = Color.white.opacity(0.12)

    /// Stronger pill/thumbnail edge
    static let strongHairline = Color.white.opacity(0.18)

    static func hairline(contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? Color.white.opacity(0.24) : hairline
    }

    // MARK: - Canonical 4pt Spacing Scale

    static let spaceXXS: CGFloat = 2
    static let spaceXS: CGFloat = 4
    static let spaceSM: CGFloat = 8
    static let spaceMD: CGFloat = 12
    static let spaceLG: CGFloat = 16
    static let spaceXL: CGFloat = 24
    static let space2XL: CGFloat = 32

    // MARK: - Canonical Corner Radius Scale

    static let radiusSM: CGFloat = 8
    static let radiusMD: CGFloat = 12
    static let radiusLG: CGFloat = 16
    static let radiusXL: CGFloat = 20
    static let radius2XL: CGFloat = 24

    // MARK: - Text & Semantic Colors

    static let primaryText = Color.white
    // White over whatever is behind it, so it stays readable on a song-colored backdrop.
    static let secondaryText = Color.white.opacity(0.72)
    /// WCAG-safe tertiary label / caption color on dark & song-colored glass surfaces.
    static let tertiaryText = Color.white.opacity(0.62)

    static func secondaryText(contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? Color.white.opacity(0.86) : secondaryText
    }

    static func tertiaryText(contrast: ColorSchemeContrast) -> Color {
        contrast == .increased ? Color.white.opacity(0.78) : tertiaryText
    }

    /// Rose accent for what is playing (#FB4A62)
    static let playingAccent = Color(red: 251.0 / 255.0, green: 74.0 / 255.0, blue: 98.0 / 255.0)

    /// Destructive action role (#FF453A)
    static let destructive = Color(red: 1.0, green: 69.0 / 255.0, blue: 58.0 / 255.0)

    /// Darkened crimson (#C92A22) fill for prominent destructive buttons (~5.6:1 contrast with white text, WCAG AA).
    static let destructiveFill = Color(red: 0.788, green: 0.165, blue: 0.133)

    // MARK: - Layout Metrics

    static let pageGutter: CGFloat = 24
    static let hairlineWidth: CGFloat = 0.5
    static let sidebarWidth: CGFloat = 224
    static let collapsedSidebarWidth: CGFloat = 60
    static let sidePanelWidth: CGFloat = 356

    // MARK: - Typography (Regular, Medium, Semibold, Bold, Heavy — never Light/Ultralight/Thin)

    static func pageTitle(_ size: CGFloat = 28) -> Font {
        .kres(size, weight: .bold)
    }

    static func sectionTitle(_ size: CGFloat = 20) -> Font {
        .kres(size, weight: .bold)
    }

    static let caption2 = Font.kres(11, weight: .medium)
    static let caption = Font.kres(12)
    static let body = Font.kres(13)
    static let bodyStrong = Font.kres(13, weight: .semibold)
    static let headline = Font.kres(15, weight: .semibold)
    static let title = Font.kres(22, weight: .bold)

    static let cardTitle = Font.kres(13, weight: .semibold)
    static let cardSubtitle = Font.kres(12)
    /// Song names are the text people read most, so on a touch screen they get the full reading size.
    static let rowTitle = SystemDevice.isTouch ? Font.body.weight(.medium) : Font.system(size: 14, weight: .medium)
    static let rowTitleActive = SystemDevice.isTouch ? Font.body.weight(.semibold) : Font.system(size: 14, weight: .semibold)
    static let rowSubtitle = SystemDevice.isTouch ? Font.subheadline : Font.system(size: 12, weight: .regular)
}

// MARK: - Apple Fluid Motion & Accessibility Springs

enum RushMotion {
    /// The time between frames of a continuous animation, adapted to the current display refresh rate
    /// (`1/60` on 60 Hz, `nil` to unlock native cadence on 120/144 Hz, `1/30` in Battery Saver, `1/15` in Reduce Motion).
    @MainActor
    static func frameInterval(reduceMotion: Bool, batterySaver: Bool = false) -> Double? {
        DisplayRefreshMonitor.shared.preferredFrameInterval(
            reduceMotion: reduceMotion,
            batterySaver: batterySaver
        )
    }

    /// `RustGlassTuning.smooth` (0.38, 0.86) — default UI motion
    static func ui(reduceMotion: Bool) -> Animation {
        RustGlassTuning.smooth(reduceMotion: reduceMotion)
    }

    /// The full-screen player sliding up or down. No overshoot, which would open a gap at the top.
    static func player(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.46, dampingFraction: 1)
    }

    /// Momentum sheet spring
    static func momentum(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.38, dampingFraction: 0.82)
    }

    /// `RustGlassTuning.pressDown` (0.24, 0.78)
    static func press(reduceMotion: Bool) -> Animation {
        RustGlassTuning.pressDown(reduceMotion: reduceMotion)
    }

    /// `RustGlassTuning.snap` (0.22, 1.0) — fast zero-overshoot hover
    static func hover(reduceMotion: Bool) -> Animation {
        RustGlassTuning.snap(reduceMotion: reduceMotion)
    }
}

// MARK: - Instant Pointer-Down Press ButtonStyles

/// Instant press feedback (scale 0.97 on pointer-down) for cards, rows, and custom controls.
struct RushPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.97
    var pressedOpacity: Double = 0.92
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fingerSized()
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? pressedOpacity : 1.0)
            .animation(RushMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Interactive card hover + instant press state (scale 0.97 on press, subtle elevation on hover).
struct RushInteractiveCardStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(RushMotion.press(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

// MARK: - Hairline & Surface Helpers

struct RushHairline: View {
    var vertical: Bool = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(RushTheme.hairline(contrast: contrast))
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

    /// For a `ContentUnavailableView`: its own grays are hard to read on the dark and song-colored pages.
    func readableNotice() -> some View {
        foregroundStyle(RushTheme.primaryText, RushTheme.secondaryText, RushTheme.secondaryText)
    }

    /// Applies `rust-glass-0.4.0` optical Liquid Glass strictly for functional chrome, with Reduce Transparency fallback.
    func rushChromeGlass<S: InsettableShape>(
        in shape: S,
        material: RustGlassMaterial = .regular,
        tint: Color? = nil,
        interactive: Bool = false,
        reduceTransparency: Bool = false,
        castsShadow: Bool = false
    ) -> some View {
        rustGlassMaterial(
            material,
            in: shape,
            tint: tint,
            interactive: interactive,
            reduceTransparency: reduceTransparency,
            castsShadow: castsShadow
        )
    }

    /// Hairline stroke border helper.
    func rushHairlineBorder<S: InsettableShape>(_ shape: S, color: Color = RushTheme.hairline) -> some View {
        overlay {
            shape.strokeBorder(color, lineWidth: RushTheme.hairlineWidth)
        }
    }
}

// MARK: - Formatting Helpers

/// A song's length, or nothing while it is not known.
func songLength(_ seconds: TimeInterval?) -> String? {
    guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
    return formatTimeDuration(seconds)
}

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
