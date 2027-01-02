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

    // MARK: - Shared Card & Shelf Metrics

    /// Standard media card corner radius (albums, playlists, tracks).
    static let cardRadius: CGFloat = radiusMD
    /// Featured editorial / hero card corner radius (Top Picks, Moods, Stations).
    /// Paired with `heroCardPadding` (12pt), nested concentric badges resolve cleanly to `radiusSM` (8pt).
    static let heroCardRadius: CGFloat = radiusXL
    static let heroCardPadding: CGFloat = spaceMD
    static let shelfItemSpacing: CGFloat = spaceLG

    // MARK: - Canonical Typography Scale (11pt floor, integer steps)

    static let typeScale: [CGFloat] = [11, 12, 13, 15, 17, 20, 28]

    /// Snaps UI font sizes (`<= 30pt`) onto the canonical 7-step integer scale with an 11pt floor.
    /// Larger display numerals (e.g. Lock Screen clocks) keep their exact requested size.
    nonisolated static func snappedFontSize(_ size: CGFloat) -> CGFloat {
        guard size <= 30 else { return size }
        if size <= typeScale[0] { return typeScale[0] }
        var best = typeScale[0]
        var bestDistance = abs(size - best)
        for candidate in typeScale.dropFirst() {
            let distance = abs(size - candidate)
            if distance <= bestDistance {
                best = candidate
                bestDistance = distance
            }
        }
        return best
    }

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

    /// System keyboard focus indicator color.
    static var focusIndicatorColor: Color {
        #if os(macOS)
        Color(nsColor: .keyboardFocusIndicatorColor)
        #else
        playingAccent
        #endif
    }

    /// Adjusts an accent color by mixing 25% toward white (dark mode) or black (light mode)
    /// when Increase Contrast is enabled.
    static func resolvedAccent(
        _ color: Color,
        colorScheme: ColorScheme = .dark,
        contrast: ColorSchemeContrast,
        environment: EnvironmentValues = EnvironmentValues()
    ) -> Color {
        guard contrast == .increased else { return color }
        let base = color.resolve(in: environment)
        let target: Float = colorScheme == .dark ? 1.0 : 0.0
        let mix: Float = 0.25
        return Color(
            .sRGB,
            red: Double(base.red + (target - base.red) * mix),
            green: Double(base.green + (target - base.green) * mix),
            blue: Double(base.blue + (target - base.blue) * mix),
            opacity: Double(base.opacity)
        )
    }

    /// Semantic mood card palettes (consolidating raw inline RGB literals).
    enum MoodPalette {
        static let energy = (
            top: Color(red: 0.72, green: 0.22, blue: 0.28),
            bottom: Color(red: 0.32, green: 0.09, blue: 0.14)
        )
        static let chill = (
            top: Color(red: 0.14, green: 0.34, blue: 0.44),
            bottom: Color(red: 0.07, green: 0.15, blue: 0.23)
        )
        static let focus = (
            top: Color(red: 0.24, green: 0.22, blue: 0.56),
            bottom: Color(red: 0.10, green: 0.09, blue: 0.26)
        )
        static let lateNight = (
            top: Color(red: 0.22, green: 0.14, blue: 0.34),
            bottom: Color(red: 0.08, green: 0.06, blue: 0.14)
        )
        static let workout = (
            top: Color(red: 0.64, green: 0.16, blue: 0.22),
            bottom: Color(red: 0.22, green: 0.07, blue: 0.12)
        )
        static let feelGood = (
            top: Color(red: 0.12, green: 0.40, blue: 0.34),
            bottom: Color(red: 0.06, green: 0.17, blue: 0.16)
        )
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

    static let cardTitle = Font.kres(.body, weight: .semibold)
    static let cardSubtitle = Font.kres(.caption)
    static let rowTitle = Font.kres(.body, weight: .medium)
    static let rowTitleActive = Font.kres(.body, weight: .semibold)
    static let rowSubtitle = Font.kres(.caption)
}

// MARK: - Canonical 7-Step Typography Scale

/// Canonical 7-step macOS typography scale (`11, 12, 13, 15, 17, 22, 26pt`).
public enum KresType: Sendable, CaseIterable, Equatable {
    case micro
    case caption
    case body
    case subhead
    case title3
    case title2
    case title1

    public var size: CGFloat {
        switch self {
        case .micro: 11
        case .caption: 12
        case .body: 13
        case .subhead: 15
        case .title3: 17
        case .title2: 22
        case .title1: 26
        }
    }

    public var defaultWeight: Font.Weight {
        switch self {
        case .micro: .medium
        case .caption: .regular
        case .body: .regular
        case .subhead: .semibold
        case .title3: .semibold
        case .title2: .bold
        case .title1: .bold
        }
    }
}

public extension Font {
    /// Returns a font on the canonical 7-step `KresType` scale.
    static func kres(
        _ style: KresType,
        weight: Font.Weight? = nil,
        design: Font.Design = .default
    ) -> Font {
        .system(size: style.size, weight: weight ?? style.defaultWeight, design: design)
    }
}

// MARK: - Two-Layer Material Discipline (Opaque Content Surfaces)

/// Opaque solid surfaces and crisp strokes for scrollable content regions.
/// Enforces Two-Layer Material Discipline: Liquid Glass belongs strictly on functional chrome;
/// content cards, rows, pills, and canvases stay opaque for legibility and frame stability.
public enum KresSurface {
    /// Primary content canvas (`#0B0B0D`)
    public static let canvas = Color(red: 11.0 / 255.0, green: 11.0 / 255.0, blue: 13.0 / 255.0)

    /// Standard opaque card / list container (`#16161A`)
    public static let card = Color(red: 22.0 / 255.0, green: 22.0 / 255.0, blue: 26.0 / 255.0)

    /// Elevated opaque panel / inset surface (`#1C1C21`)
    public static let elevated = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 33.0 / 255.0)

    /// Opaque hover state for interactive content rows and cards (`#222228`)
    public static let hover = Color(red: 34.0 / 255.0, green: 34.0 / 255.0, blue: 40.0 / 255.0)

    /// Opaque selected state for active content rows and chips (`#282830`)
    public static let selected = Color(red: 40.0 / 255.0, green: 40.0 / 255.0, blue: 48.0 / 255.0)

    /// Subtle 0.5pt hairline border for opaque content surfaces
    public static let stroke = Color.white.opacity(0.10)

    /// Higher-contrast 0.5pt border for focused/selected content cards
    public static let strokeStrong = Color.white.opacity(0.18)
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
    func rushElevatedCard(cornerRadius: CGFloat = RushTheme.cardRadius, fill: Color = RushTheme.elevatedSurface) -> some View {
        self
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
            }
    }

    /// Standard non-glass surface for inline controls inside scrollable content regions.
    func rushContentControlSurface<S: InsettableShape>(in shape: S) -> some View {
        background(RushTheme.surfaceCard, in: shape)
            .rushHairlineBorder(shape, color: RushTheme.hairline)
    }

    /// Opaque content surface with hairline border (Two-Layer Material Discipline — never Liquid Glass on content).
    func kresContentSurface<S: InsettableShape>(
        _ fill: Color = KresSurface.card,
        in shape: S,
        stroke: Color = KresSurface.stroke
    ) -> some View {
        background(fill, in: shape)
            .rushHairlineBorder(shape, color: stroke)
    }

    /// Content surface that stays crisp and opaque in Solid mode, and blends softly with the
    /// reactive backdrop in Chrome Glass / Full Window modes without adding Liquid Glass.
    func kresAdaptiveContentSurface<S: InsettableShape>(
        in shape: S,
        stroke: Color? = nil
    ) -> some View {
        modifier(AdaptiveContentSurfaceModifier(shape: shape, stroke: stroke))
    }

    /// Exterior macOS keyboard focus ring for interactive cards and tiles,
    /// preserving native button click, hover, Space, Return, and VoiceOver handling.
    func rushCardFocusRing<S: InsettableShape>(shape: S) -> some View {
        modifier(RushCardFocusRingModifier(shape: shape))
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

private struct RushCardFocusRingModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusEffectDisabled()
            .focused($isFocused)
            .overlay {
                if isFocused {
                    shape
                        .strokeBorder(RushTheme.focusIndicatorColor, lineWidth: 2)
                        .padding(-2)
                        .allowsHitTesting(false)
                }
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

private struct AdaptiveContentSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let stroke: Color?

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    func body(content: Content) -> some View {
        let reduceTransparency = sysReduceTransparency || appState.reduceTransparencyOverride
        let effectiveMode = appState.effectiveWindowMaterialMode(reduceTransparency: reduceTransparency)
        let hasSongColor = appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled

        switch effectiveMode {
        case .solid:
            content
                .background(KresSurface.card, in: shape)
                .rushHairlineBorder(shape, color: stroke ?? KresSurface.stroke)
        case .chromeGlass, .fullWindow:
            let baseOpacity = effectiveMode == .fullWindow ? 0.055 : 0.07
            let tintOpacity = effectiveMode == .fullWindow ? 0.55 : 0.35
            let borderColor = stroke ?? Color.white.opacity(effectiveMode == .fullWindow ? 0.13 : 0.11)
            content
                .background {
                    ZStack {
                        shape.fill(Color.white.opacity(baseOpacity))
                        if hasSongColor {
                            shape.fill(appState.palette.subtleGlassTint.opacity(tintOpacity))
                        }
                    }
                }
                .overlay {
                    shape.strokeBorder(borderColor, lineWidth: 0.75)
                }
        }
    }
}
