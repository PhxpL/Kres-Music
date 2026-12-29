import SwiftUI

// MARK: - Droplet Lens Slider (`rust-glass-0.4.0/src/widgets/slider.rs` & `thumb.rs`)

/// Slider whose opaque resting knob lifts into a clear refractive Liquid Glass lens while dragged,
/// keeping the end of the filled track visible through the droplet and stretching with drag velocity.
struct RustGlassDropletSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    var scale: CGFloat = 1.0
    var accent: Color = .white
    var reduceTransparencyOverride: Bool = false
    var reduceMotionOverride: Bool = false
    var onEditingChanged: ((Bool) -> Void)?
    /// What VoiceOver reads as the value. A percentage without it.
    var valueText: ((Double) -> String)?

    @State private var isHeld = false
    @State private var grabOffset: CGFloat?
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
            .fingerSized()
            .gesture(
                sliderDragGesture(
                    span: span,
                    x0: x0,
                    x1: x1,
                    thumbCenterX: thumbCenterX,
                    liftedWidth: liftedSize.width
                )
            )
        }
        .frame(height: controlHeight)
        // Drags are measured from the left edge, so the slider fills from there in every language.
        .environment(\.layoutDirection, .leftToRight)
        .animation(
            isHeld
                ? RustGlassTuning.lensLift(reduceMotion: reduceMotion)
                : RustGlassTuning.lensSettle(reduceMotion: reduceMotion),
            value: isHeld
        )
        // Reached with Tab and moved with the arrow keys, like the system's own slider.
        .focusable(interactions: .activate)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            adjust(by: press.key == .rightArrow ? 1 : -1)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(accessibleValueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                adjust(by: 1)
            case .decrement:
                adjust(by: -1)
            @unknown default:
                break
            }
        }
    }

    private var accessibleValueText: String {
        if let valueText {
            return valueText(value)
        }
        let span = max(range.upperBound - range.lowerBound, 1e-6)
        let pct = ((value - range.lowerBound) / span * 100).rounded()
        return "\(Int(pct))%"
    }

    private func sliderDragGesture(
        span: Double,
        x0: CGFloat,
        x1: CGFloat,
        thumbCenterX: CGFloat,
        liftedWidth: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let now = Date.timeIntervalSinceReferenceDate
                if !isHeld {
                    isHeld = true
                    onEditingChanged?(true)
                    // Preserve exact grab offset if user grabbed the thumb (`slider.rs:95-98`)
                    let dist = drag.startLocation.x - thumbCenterX
                    grabOffset = abs(dist) < liftedWidth * 0.65 ? dist : 0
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
    }

    private func adjust(by steps: Double) {
        let span = max(range.upperBound - range.lowerBound, 1e-6)
        let increment = step ?? (span * 0.05)
        onEditingChanged?(true)
        value = min(max(value + increment * steps, range.lowerBound), range.upperBound)
        onEditingChanged?(false)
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

extension View {
    /// The tooltip of a button that is only an icon, which is also what VoiceOver reads.
    /// Without it, VoiceOver reads the symbol's own name, such as "bubble".
    func iconHelp(_ text: LocalizedStringKey) -> some View {
        help(text).accessibilityLabel(text)
    }
}
