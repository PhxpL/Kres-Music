import SwiftUI

// MARK: - Environment Keys (rust-glass Theme::glass_tint)

private struct RustGlassTintLevelKey: EnvironmentKey {
    /// Matches `Theme::DEFAULT_GLASS_TINT = 0.35` from `rust-glass-0.4.0/src/theme.rs`
    static let defaultValue: Double = 0.35
}

private struct RushReduceMotionOverrideKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var rustGlassTintLevel: Double {
        get { self[RustGlassTintLevelKey.self] }
        set { self[RustGlassTintLevelKey.self] = newValue }
    }

    var rushReduceMotionOverride: Bool {
        get { self[RushReduceMotionOverrideKey.self] }
        set { self[RushReduceMotionOverrideKey.self] = newValue }
    }
}

// MARK: - Spring Tunings & Rubber-Band Physics (`rust-glass-0.4.0/src/animation.rs` & `press.rs`)

enum RustGlassTuning {
    /// `Tuning::SNAP` (0.22, 1.0) — Fast and without overshoot, for color, hover, and opacity.
    static func snap(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .linear(duration: 0.10) : .spring(response: 0.22, dampingFraction: 1.0)
    }

    /// `Tuning::SMOOTH` (0.38, 0.86) — Default for position and size transitions.
    static func smooth(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.38, dampingFraction: 0.86)
    }

    /// `press.rs` press-down tuning (0.24, 0.78).
    static func pressDown(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .linear(duration: 0.08) : .spring(response: 0.24, dampingFraction: 0.78)
    }

    /// `press.rs` release settle tuning (0.40, 0.80) — single soft give without label shake.
    static func pressRelease(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.40, dampingFraction: 0.80)
    }

    /// `Tuning::BOUNCY` (0.48, 0.68) — Menus, popovers, and liquid drops.
    static func bouncy(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.48, dampingFraction: 0.68)
    }

    /// `thumb.rs` droplet lift tuning (0.27, 0.72).
    static func lensLift(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.27, dampingFraction: 0.72)
    }

    /// `ThumbFlex::THUMB.settle` (0.36, 0.76) — Droplet sinking back into resting knob.
    static func lensSettle(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.36, dampingFraction: 0.76)
    }

    /// `ThumbFlex::BLOB.settle` (0.20, 0.95) — Tab/segment blob settling without wobble.
    static func blobSettle(reduceMotion: Bool = false) -> Animation {
        reduceMotion ? .easeOut(duration: 0.14) : .spring(response: 0.20, dampingFraction: 0.95)
    }

    /// Exact elastic boundary curve from `rust-glass-0.4.0/src/widgets/press.rs:11-14`.
    /// Approaches `limit` asymptotically and never exceeds it.
    static func rubberBand(_ distance: CGFloat, limit: CGFloat) -> CGFloat {
        guard limit > 0.001 else { return 0 }
        let a = abs(distance) * 0.55
        let sign: CGFloat = distance >= 0 ? 1.0 : -1.0
        return sign * (1.0 - 1.0 / (a / limit + 1.0)) * limit
    }
}

// MARK: - Optical Material Presets (`rust-glass-0.4.0/src/material.rs` & `gpu/glass.wgsl`)

struct RustGlassMaterial: Sendable, Equatable {
    let prefersClearBackdrop: Bool
    let darkRangeLo: Double
    let darkRangeHi: Double
    let rim: Double
    let rimWidth: CGFloat
    let rimBase: Double
    let darkEdge: Double
    let innerGlow: Double
    let innerShadow: Double
    let shadow: Double
    let shadowRadius: CGFloat
    let shadowY: CGFloat
    let shadowTint: Double
    let glassTintResponse: Double
    let liquidity: Double

    /// `Material::REGULAR` — Controls and bars. Readable over any content.
    static let regular = RustGlassMaterial(
        prefersClearBackdrop: false,
        darkRangeLo: 0.06,
        darkRangeHi: 0.52,
        rim: 0.75,
        rimWidth: 0.85,
        rimBase: 0.34,
        darkEdge: 0.22,
        innerGlow: 0.16,
        innerShadow: 0.05,
        shadow: 0.18,
        shadowRadius: 16.0,
        shadowY: 6.0,
        shadowTint: 0.35,
        glassTintResponse: 1.0,
        liquidity: 0.5
    )

    /// `Material::CLEAR` — High-clarity refractive glass for controls over album art and media.
    static let clear = RustGlassMaterial(
        prefersClearBackdrop: true,
        darkRangeLo: 0.04,
        darkRangeHi: 0.92,
        rim: 0.85,
        rimWidth: 0.90,
        rimBase: 0.34,
        darkEdge: 0.24,
        innerGlow: 0.14,
        innerShadow: 0.07,
        shadow: 0.18,
        shadowRadius: 16.0,
        shadowY: 6.0,
        shadowTint: 0.45,
        glassTintResponse: 0.75,
        liquidity: 0.5
    )

    /// `Material::THICK` — Menus, sheets, popovers, and side panels: deeper shadow and softer light.
    static let thick = RustGlassMaterial(
        prefersClearBackdrop: false,
        darkRangeLo: 0.09,
        darkRangeHi: 0.44,
        rim: 0.75,
        rimWidth: 0.95,
        rimBase: 0.34,
        darkEdge: 0.24,
        innerGlow: 0.10,
        innerShadow: 0.06,
        shadow: 0.28,
        shadowRadius: 30.0,
        shadowY: 12.0,
        shadowTint: 0.38,
        glassTintResponse: 1.0,
        liquidity: 0.5
    )

    /// `Material::LENS` — Lifted slider or switch droplet: zero blur, strong specular rim & dark inner edge.
    static let lens = RustGlassMaterial(
        prefersClearBackdrop: true,
        darkRangeLo: 0.06,
        darkRangeHi: 1.0,
        rim: 1.0,
        rimWidth: 0.90,
        rimBase: 0.08,
        darkEdge: 0.92,
        innerGlow: 0.20,
        innerShadow: 0.09,
        shadow: 0.20,
        shadowRadius: 9.0,
        shadowY: 5.0,
        shadowTint: 0.95,
        glassTintResponse: 0.0,
        liquidity: 0.5
    )

    /// `Material::BLOB` — Lifted segmented/tab selection lens.
    static let blob = RustGlassMaterial(
        prefersClearBackdrop: true,
        darkRangeLo: 0.0,
        darkRangeHi: 1.0,
        rim: 0.62,
        rimWidth: 0.75,
        rimBase: 0.14,
        darkEdge: 0.12,
        innerGlow: 0.08,
        innerShadow: 0.0,
        shadow: 0.15,
        shadowRadius: 11.0,
        shadowY: 5.0,
        shadowTint: 0.25,
        glassTintResponse: 0.0,
        liquidity: 0.5
    )

    static let defaultGlassTint: Double = 0.35
}

// MARK: - Optical Bevel, Specular Rim, Inner Glow & Tinted Shadow Modifier (`glass.wgsl`)

struct RustGlassOpticalModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let material: RustGlassMaterial
    let tint: Color?
    let interactive: Bool
    let reduceTransparencyOverride: Bool
    let castsShadow: Bool

    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.rustGlassTintLevel) private var glassTintLevel

    private var reduceTransparency: Bool {
        sysReduceTransparency || reduceTransparencyOverride
    }

    private var increaseContrast: Bool {
        contrast == .increased
    }

    /// `Theme::tint_above_default` (`theme.rs:84-90`)
    private var tintAboveDefault: Double {
        if reduceTransparency { return 1.0 }
        return min(max((glassTintLevel - RustGlassMaterial.defaultGlassTint) / (1.0 - RustGlassMaterial.defaultGlassTint), 0.0), 1.0)
    }

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(RushTheme.elevatedSurface, in: shape)
                .overlay {
                    shape.strokeBorder(
                        Color.white.opacity(increaseContrast ? 0.38 : 0.20),
                        lineWidth: increaseContrast ? 1.0 : 0.6
                    )
                    .allowsHitTesting(false)
                }
                .shadow(
                    color: castsShadow ? Color.black.opacity(0.32) : .clear,
                    radius: castsShadow ? 12 : 0,
                    y: castsShadow ? 5 : 0
                )
        } else {
            let response = material.glassTintResponse
            let veil = tintAboveDefault * response
            let useClear = material.prefersClearBackdrop && veil < 0.45

            let baseGlass: Glass = {
                var g: Glass = useClear ? .clear : .regular
                if let tint {
                    g = g.tint(tint)
                } else if veil > 0.04 {
                    g = g.tint(RushTheme.elevatedSurface.opacity(0.48 * veil))
                }
                if interactive {
                    g = g.interactive()
                }
                return g
            }()

            content
                // 35% dark readability veil for CLEAR glass over bright artwork (`dark_range` compression)
                .background {
                    if useClear && material.darkRangeHi < 0.98 {
                        shape
                            .fill(Color.black.opacity(0.18 + 0.22 * veil))
                            .allowsHitTesting(false)
                    }
                }
                .glassEffect(baseGlass, in: shape)
                .overlay {
                    opticalBevelOverlay
                        .allowsHitTesting(false)
                }
                .modifier(
                    RustGlassShadowModifier(
                        enabled: castsShadow && material.shadow > 0.001,
                        opacity: material.shadow,
                        radius: material.shadowRadius,
                        y: material.shadowY,
                        tint: tint,
                        shadowTint: material.shadowTint
                    )
                )
        }
    }

    /// Implements `glass.wgsl` lines 367-403:
    /// 1) Directional inner shade (near top-left) & focused caustic glow (far bottom-right)
    /// 2) Soft dark turn line (`dark_edge`) inset 0.75pt inside the rim
    /// 3) Uneven specular bevel rim (`rim` + `rim_base`) catching light from `(-0.55, -0.83)`
    private var opticalBevelOverlay: some View {
        let contrastBoost = increaseContrast ? 1.35 : 1.0
        let rimPeak = min(1.0, material.rim * 0.56 * contrastBoost)
        let rimSide = min(1.0, material.rim * material.rimBase * 0.44 * contrastBoost)
        let rimFar = min(1.0, material.rim * (material.rimBase + 0.34) * 0.50 * contrastBoost)
        let darkTurn = min(0.65, material.darkEdge * 0.36)
        let causticGlow = min(0.32, material.innerGlow * 0.65)
        let nearShade = min(0.22, material.innerShadow * 0.75)

        return ZStack {
            // Directional caustic inner glow & top-left shade
            if causticGlow > 0.01 || nearShade > 0.01 {
                shape
                    .inset(by: 0.8)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(nearShade), location: 0.0),
                                .init(color: .clear, location: 0.42),
                                .init(color: Color.white.opacity(causticGlow * 0.45), location: 0.78),
                                .init(color: Color.white.opacity(causticGlow), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.6
                    )
            }

            // Dark inner turn line (`dark_edge` just inside the specular rim)
            if darkTurn > 0.01 {
                shape
                    .inset(by: material.rimWidth)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(darkTurn), location: 0.0),
                                .init(color: Color.black.opacity(darkTurn * 0.65), location: 0.55),
                                .init(color: Color.black.opacity(darkTurn * 0.12), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.65
                    )
            }

            // Specular bevel rim (brightest upper-left, soft along sides, secondary focus lower-right)
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(rimPeak), location: 0.0),
                            .init(color: Color.white.opacity(rimSide), location: 0.36),
                            .init(color: Color.white.opacity(rimSide * 0.75), location: 0.66),
                            .init(color: Color.white.opacity(rimFar), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: increaseContrast ? max(1.1, material.rimWidth) : material.rimWidth
                )
        }
    }
}

private struct RustGlassShadowModifier: ViewModifier {
    let enabled: Bool
    let opacity: Double
    let radius: CGFloat
    let y: CGFloat
    let tint: Color?
    let shadowTint: Double

    func body(content: Content) -> some View {
        if enabled {
            let shadowColor: Color = {
                if let tint, shadowTint > 0.05 {
                    return tint.opacity(opacity * (0.45 + 0.55 * shadowTint))
                }
                return Color.black.opacity(opacity * 1.35)
            }()
            content
                // Contact shadow (`glass.wgsl:273`) + light-transmitting drop shadow
                .shadow(color: Color.black.opacity(opacity * 0.45), radius: 1.5, y: 1)
                .shadow(color: shadowColor, radius: radius, y: y)
        } else {
            content
        }
    }
}

extension View {
    func rustGlassMaterial<S: InsettableShape>(
        _ material: RustGlassMaterial = .regular,
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false,
        reduceTransparency: Bool = false,
        castsShadow: Bool = true
    ) -> some View {
        modifier(
            RustGlassOpticalModifier(
                shape: shape,
                material: material,
                tint: tint,
                interactive: interactive,
                reduceTransparencyOverride: reduceTransparency,
                castsShadow: castsShadow
            )
        )
    }
}

// MARK: - Surface::Glass Inner Controls (`button.rs:207`: "Glass on glass muddies both. On a glass surface buttons are fills.")

enum RustGlassInnerKind: Equatable {
    /// Quiet icon/action on glass: transparent at rest, crisp hover & liquid press glow (`player.rs:244-253`).
    case subtle
    /// Visible pill/well on glass (`Surface::fill_color` `white(0.13)`).
    case filled
    /// Active/selected or primary action fill (`accent` with specular rim).
    case prominent(Color)
}

enum RustGlassInnerShape: Equatable {
    case circle
    case capsule
    case rounded(CGFloat)
}

struct RustGlassInnerButton<Label: View>: View {
    let kind: RustGlassInnerKind
    var shape: RustGlassInnerShape
    var helpText: String?
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.rushReduceMotionOverride) private var reduceMotionOverride

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }

    init(
        kind: RustGlassInnerKind = .subtle,
        shape: RustGlassInnerShape = .circle,
        help: String? = nil,
        action: @escaping () -> Void,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.kind = kind
        self.shape = shape
        self.helpText = help
        self.action = action
        self.label = label
    }

    var body: some View {
        let btn = Button(action: action) {
            label()
        }
        .buttonStyle(
            RustGlassInnerButtonStyle(
                kind: kind,
                shapeStyle: shape,
                isHovered: isHovered,
                reduceMotion: reduceMotion
            )
        )
        .onHover { hovering in
            withAnimation(RustGlassTuning.snap(reduceMotion: reduceMotion)) {
                isHovered = hovering
            }
        }

        if let helpText {
            btn.help(helpText)
        } else {
            btn
        }
    }
}

private struct RustGlassInnerButtonStyle: ButtonStyle {
    let kind: RustGlassInnerKind
    let shapeStyle: RustGlassInnerShape
    let isHovered: Bool
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        // `press.rs:103, 115`: controls on glass swell slightly with a soft liquid give on press
        let scale: CGFloat = reduceMotion ? 1.0 : (pressed ? 1.06 : (isHovered ? 1.015 : 1.0))

        configuration.label
            .background {
                surfaceBackground(pressed: pressed)
            }
            .scaleEffect(scale)
            .animation(
                pressed ? RustGlassTuning.pressDown(reduceMotion: reduceMotion) : RustGlassTuning.pressRelease(reduceMotion: reduceMotion),
                value: pressed
            )
    }

    @ViewBuilder
    private func surfaceBackground(pressed: Bool) -> some View {
        let hoverLift = isHovered ? 0.06 : 0.0
        let pressLift = pressed ? 0.11 : 0.0

        switch kind {
        case .subtle:
            let alpha = hoverLift + pressLift
            shapedFill(Color.white.opacity(alpha * 1.4), rimOpacity: pressed ? 0.26 : (isHovered ? 0.14 : 0.0))

        case .filled:
            // `Surface::fill_color` (0.13 white in dark mode) + `0.05 * hover + 0.08 * press` (`button.rs:210`)
            let alpha = 0.12 + hoverLift + pressLift
            shapedFill(Color.white.opacity(alpha), rimOpacity: pressed ? 0.34 : 0.18)

        case .prominent(let accent):
            ZStack {
                shapedFill(accent.opacity(pressed ? 0.96 : (isHovered ? 0.90 : 0.85)), rimOpacity: 0.42)
                if hoverLift + pressLift > 0 {
                    shapedFill(Color.white.opacity(hoverLift + pressLift), rimOpacity: 0)
                }
            }
            .shadow(color: accent.opacity(0.32), radius: pressed ? 12 : 8, y: pressed ? 4 : 3)
        }
    }

    @ViewBuilder
    private func shapedFill(_ color: Color, rimOpacity: Double) -> some View {
        let rimGradient = LinearGradient(
            colors: [
                Color.white.opacity(rimOpacity),
                Color.white.opacity(rimOpacity * 0.32),
                Color.white.opacity(rimOpacity * 0.60)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        switch shapeStyle {
        case .circle:
            Circle()
                .fill(color)
                .overlay {
                    if rimOpacity > 0.01 {
                        Circle().strokeBorder(rimGradient, lineWidth: 0.65)
                    }
                }
        case .capsule:
            Capsule()
                .fill(color)
                .overlay {
                    if rimOpacity > 0.01 {
                        Capsule().strokeBorder(rimGradient, lineWidth: 0.65)
                    }
                }
        case .rounded(let r):
            let rr = RoundedRectangle(cornerRadius: r, style: .continuous)
            rr.fill(color)
                .overlay {
                    if rimOpacity > 0.01 {
                        rr.strokeBorder(rimGradient, lineWidth: 0.65)
                    }
                }
        }
    }
}

// MARK: - Droplet Lens Slider (`rust-glass-0.4.0/src/widgets/slider.rs` & `thumb.rs`)

/// Slider whose opaque resting knob lifts into a clear refractive Liquid Glass lens while dragged,
/// keeping the end of the filled track visible through the droplet and stretching with drag velocity.
struct RustGlassDropletSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var scale: CGFloat = 1.0
    var accent: Color = .white
    var reduceTransparencyOverride: Bool = false
    var reduceMotionOverride: Bool = false
    var onEditingChanged: ((Bool) -> Void)? = nil

    @State private var isHeld = false
    @State private var grabOffset: CGFloat? = nil
    @State private var overscroll: CGFloat = 0
    @State private var stretchFactor: CGFloat = 1.0
    @State private var lastDragX: CGFloat = 0
    @State private var lastDragTime: TimeInterval = 0

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || reduceTransparencyOverride }

    var body: some View {
        let restSize = CGSize(width: 26.0 * scale, height: 17.0 * scale)
        let liftedSize = CGSize(width: 38.0 * scale, height: 25.5 * scale)
        let trackHeight = 6.2 * scale
        let controlHeight = max(24.0 * scale, liftedSize.height + 4.0)

        GeometryReader { geo in
            let width = max(geo.size.width, restSize.width + 4)
            let cy = geo.size.height * 0.5
            let span = max(range.upperBound - range.lowerBound, 1e-6)
            let x0 = restSize.width * 0.5
            let x1 = max(x0 + 1, width - restSize.width * 0.5)
            let normalized = min(max((value - range.lowerBound) / span, 0.0), 1.0)
            let thumbCenterX = x0 + (x1 - x0) * CGFloat(normalized) + overscroll

            let baseW = isHeld ? liftedSize.width : restSize.width
            let baseH = isHeld ? liftedSize.height : restSize.height
            let wStretch = reduceMotion ? 1.0 : stretchFactor
            // Area-conserving liquid droplet flex (`thumb.rs:182`: `size = (base.x * w, base.y / w)`)
            let currentThumbSize = CGSize(width: baseW * wStretch, height: baseH / wStretch)

            ZStack(alignment: .leading) {
                // Empty Track
                Capsule()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: width, height: trackHeight)
                    .position(x: width * 0.5, y: cy)

                // Filled Track (remains visible right underneath the lifted clear lens!)
                let fillWidth = min(width, max(trackHeight, thumbCenterX))
                Capsule()
                    .fill(accent)
                    .frame(width: fillWidth, height: trackHeight)
                    .position(x: fillWidth * 0.5, y: cy)

                // Optional step tick marks (`slider.rs:152-165`)
                if let step, step > 0 {
                    let count = Int((span / step).rounded())
                    if count >= 1 && count <= 12 {
                        ForEach(0...count, id: \.self) { idx in
                            let tickX = x0 + (x1 - x0) * (CGFloat(idx) / CGFloat(count))
                            Circle()
                                .fill(Color.black.opacity(0.28))
                                .frame(width: 2.2 * scale, height: 2.2 * scale)
                                .position(x: tickX, y: cy)
                        }
                    }
                }

                // Droplet Thumb: solid white knob at rest -> Clear Refractive Lens when lifted
                dropletThumb(size: currentThumbSize)
                    .position(x: thumbCenterX, y: cy)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let now = Date.timeIntervalSinceReferenceDate
                        if !isHeld {
                            isHeld = true
                            onEditingChanged?(true)
                            // Preserve exact grab offset if user grabbed the thumb (`slider.rs:95-98`)
                            let dist = drag.startLocation.x - thumbCenterX
                            grabOffset = abs(dist) < liftedSize.width * 0.65 ? dist : 0
                            lastDragX = drag.location.x
                            lastDragTime = now
                        } else {
                            let dt = max(now - lastDragTime, 1.0 / 240.0)
                            let vx = (drag.location.x - lastDragX) / CGFloat(dt)
                            lastDragX = drag.location.x
                            lastDragTime = now
                            if !reduceMotion {
                                // `ThumbFlex::THUMB` (`amount: 0.159`, `tanh` bounded stretch)
                                let flex = 0.155 * CGFloat(tanh(Double(abs(vx)) / 1400.0))
                                stretchFactor = 1.0 + flex
                            }
                        }

                        let rawX = drag.location.x - (grabOffset ?? 0)
                        let clampedX = min(max(rawX, x0), x1)
                        overscroll = reduceMotion ? 0 : RustGlassTuning.rubberBand(rawX - clampedX, limit: 9.0 * scale)

                        var nextValue = range.lowerBound + span * Double((clampedX - x0) / max(x1 - x0, 1))
                        if let step, step > 0 {
                            nextValue = range.lowerBound + ((nextValue - range.lowerBound) / step).rounded() * step
                        }
                        value = min(max(nextValue, range.lowerBound), range.upperBound)
                    }
                    .onEnded { _ in
                        grabOffset = nil
                        withAnimation(RustGlassTuning.lensSettle(reduceMotion: reduceMotion)) {
                            isHeld = false
                            overscroll = 0
                            stretchFactor = 1.0
                        }
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: controlHeight)
        .animation(
            isHeld ? RustGlassTuning.lensLift(reduceMotion: reduceMotion) : RustGlassTuning.lensSettle(reduceMotion: reduceMotion),
            value: isHeld
        )
        .accessibilityElement(children: .ignore)
        .accessibilityValue("\(Int(((value - range.lowerBound) / max(range.upperBound - range.lowerBound, 1e-6) * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            let span = max(range.upperBound - range.lowerBound, 1e-6)
            let increment = step ?? (span * 0.05)
            onEditingChanged?(true)
            switch direction {
            case .increment:
                value = min(range.upperBound, value + increment)
            case .decrement:
                value = max(range.lowerBound, value - increment)
            @unknown default:
                break
            }
            onEditingChanged?(false)
        }
    }

    @ViewBuilder
    private func dropletThumb(size: CGSize) -> some View {
        if isHeld && !reduceTransparency {
            // Lifted `Material::LENS`: clear refractive glass droplet with crisp specular rim & dark inner bevel
            Capsule()
                .fill(Color.white.opacity(0.04))
                .frame(width: size.width, height: size.height)
                .rustGlassMaterial(
                    .lens,
                    in: Capsule(),
                    tint: accent == .white ? nil : accent.opacity(0.10),
                    reduceTransparency: false,
                    castsShadow: true
                )
        } else {
            // Resting `thumb_glass`: solid white knob with 0.6pt rim and soft contact shadow
            Capsule()
                .fill(Color(white: 0.97))
                .frame(width: size.width, height: size.height)
                .overlay {
                    Capsule()
                        .strokeBorder(Color.white, lineWidth: 0.6)
                }
                .shadow(color: .black.opacity(0.24), radius: 5 * scale, y: 2 * scale)
        }
    }
}

// MARK: - Segmented Control with Lifted Lens Thumb (`rust-glass-0.4.0/src/widgets/segmented.rs`)

struct RustGlassSegmentedControl<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    var onGlass: Bool = true
    var tint: Color? = nil
    var height: CGFloat = 33
    var reduceTransparencyOverride: Bool = false
    var reduceMotionOverride: Bool = false
    let title: (Item) -> String
    var icon: ((Item) -> String?)? = nil

    @State private var isDragging = false
    @State private var dragCenterX: CGFloat? = nil
    @State private var hopLift = false

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || reduceTransparencyOverride }

    var body: some View {
        let count = max(items.count, 1)
        let selectedIndex = items.firstIndex(of: selection) ?? 0
        let naturalWidth = items.reduce(CGFloat(0)) { acc, item in
            max(acc, CGFloat(title(item).count) * 7.2 + (icon?(item) != nil ? 38 : 26))
        }
        let totalWidth = naturalWidth * CGFloat(count)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cellW = w / CGFloat(count)
            let firstCenter = cellW * 0.5
            let lastCenter = w - cellW * 0.5
            let restCenter = cellW * (CGFloat(selectedIndex) + 0.5)
            let activeCenter = dragCenterX ?? restCenter

            let lifted = (isDragging || hopLift) && !reduceMotion
            let thumbW = lifted ? (cellW * 1.07 + 4) : max(8, cellW - 4)
            let thumbH = lifted ? (h * 1.26) : max(8, h - 4)

            ZStack {
                // Track
                if onGlass {
                    Capsule()
                        .fill(Color.white.opacity(0.11))
                        .overlay {
                            Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                        }
                } else {
                    Color.clear
                        .rustGlassMaterial(
                            .regular,
                            in: Capsule(),
                            tint: tint,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )
                }

                // Selected Platter / Lifted Clear Lens (`segmented.rs:171-205`)
                Group {
                    if lifted && !reduceTransparency {
                        Capsule()
                            .fill(Color.white.opacity(0.06))
                            .frame(width: thumbW, height: thumbH)
                            .rustGlassMaterial(
                                .blob,
                                in: Capsule(),
                                tint: tint,
                                reduceTransparency: false,
                                castsShadow: true
                            )
                    } else {
                        Capsule()
                            .fill(tint?.opacity(0.45) ?? Color.white.opacity(0.22))
                            .frame(width: thumbW, height: thumbH)
                            .overlay {
                                Capsule()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(0.44), Color.white.opacity(0.12), Color.white.opacity(0.26)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 0.65
                                    )
                            }
                            .shadow(color: .black.opacity(0.18), radius: 4, y: 1.5)
                    }
                }
                .position(x: activeCenter, y: h * 0.5)
                .animation(
                    isDragging ? .spring(response: 0.13, dampingFraction: 0.90) : RustGlassTuning.smooth(reduceMotion: reduceMotion),
                    value: activeCenter
                )
                .animation(
                    lifted ? RustGlassTuning.lensLift(reduceMotion: reduceMotion) : RustGlassTuning.blobSettle(reduceMotion: reduceMotion),
                    value: lifted
                )

                // Segment Labels
                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        let isSelected = idx == selectedIndex
                        HStack(spacing: 5) {
                            if let iconName = icon?(item) {
                                Image(systemName: iconName)
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(title(item))
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.70))
                        .scaleEffect(isSelected && lifted ? 1.05 : 1.0)
                        .frame(width: cellW, height: h)
                    }
                }
            }
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let moved = abs(drag.location.x - drag.startLocation.x) > 4
                        if moved {
                            isDragging = true
                            let clamped = min(max(drag.location.x, firstCenter), lastCenter)
                            let over = reduceMotion ? 0 : RustGlassTuning.rubberBand(drag.location.x - clamped, limit: 7.0)
                            dragCenterX = clamped + over
                            let nearest = min(max(Int((clamped / max(cellW, 1)).rounded(.down)), 0), count - 1)
                            if items[nearest] != selection {
                                selection = items[nearest]
                            }
                        }
                    }
                    .onEnded { drag in
                        let targetIdx = min(max(Int((drag.location.x / max(cellW, 1)).rounded(.down)), 0), count - 1)
                        let changed = items[targetIdx] != selection
                        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                            selection = items[targetIdx]
                            isDragging = false
                            dragCenterX = nil
                        }
                        if changed && !reduceMotion {
                            // `segmented.rs:155-158`: A tap hops briefly into the lens for the trip
                            hopLift = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(180))
                                withAnimation(RustGlassTuning.blobSettle(reduceMotion: false)) {
                                    hopLift = false
                                }
                            }
                        }
                    }
            )
        }
        .frame(width: totalWidth, height: height)
    }
}
