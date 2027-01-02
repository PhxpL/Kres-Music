import SwiftUI

/// What a finger and a phone's text size need. On a Mac everything here changes nothing.
enum TouchDesign {
    /// Apple's text style nearest to a Mac size, a step bigger for a screen held in the hand.
    static func textStyle(forMacSize size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<11: .caption2
        case ..<12: .caption
        case ..<13: .footnote
        case ..<14: .subheadline
        case ..<15: .callout
        case ..<18: .body
        case ..<21: .title3
        case ..<25: .title2
        case ..<31: .title
        default: .largeTitle
        }
    }

    /// The side of a cover in a row of cards.
    static func coverSide(isTouch: Bool = SystemDevice.isTouch, isWide: Bool) -> CGFloat {
        isTouch && isWide ? 200 : 160
    }

    static let fingerSize: CGFloat = 44
}

extension Font {
    /// The app's text: snapped to the canonical 7-step integer scale (11pt floor) on a Mac,
    /// and a Dynamic Type style on touch devices.
    static func kres(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let normalized = RushTheme.snappedFontSize(size)
        return SystemDevice.isTouch
            ? .system(TouchDesign.textStyle(forMacSize: normalized), design: design, weight: weight)
            : .system(size: normalized, weight: weight, design: design)
    }
}

/// At least 44 by 44 points around the middle of a control, however small it is drawn.
struct FingerArea: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(
            dx: min(0, (rect.width - TouchDesign.fingerSize) / 2),
            dy: min(0, (rect.height - TouchDesign.fingerSize) / 2)
        ))
    }
}

extension View {
    /// Lets a finger hit a small control. The control looks the same and takes no more room.
    @ViewBuilder
    func fingerSized() -> some View {
        if SystemDevice.isTouch {
            contentShape(.interaction, FingerArea())
        } else {
            self
        }
    }
}

extension View {
    /// The player, the side menu and the panels have a fixed place, so their text stops growing earlier than a page's.
    @ViewBuilder
    func chromeTextSize() -> some View {
        if SystemDevice.isTouch { dynamicTypeSize(...DynamicTypeSize.xLarge) } else { self }
    }

    /// Past this size a song's name no longer fits beside its cover.
    @ViewBuilder
    func pageTextSize() -> some View {
        if SystemDevice.isTouch { dynamicTypeSize(...DynamicTypeSize.accessibility2) } else { self }
    }
}

/// What is typed into a field, which chooses the keyboard on a touch screen.
enum TypedText {
    case plain, number, address
}

extension View {
    /// No capital letters and no corrections, for cookies, keys, names and addresses.
    @ViewBuilder
    func typed(_ kind: TypedText) -> some View {
        #if os(iOS)
        keyboardType(kind == .number ? .numberPad : kind == .address ? .URL : .default)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        self
        #endif
    }
}

/// A name with its control beside it, or below it where the name would be squeezed.
struct SideOrBelow: Layout {
    var minimumText: CGFloat = 130
    var spacing: CGFloat = 16
    var rowSpacing: CGFloat = 10

    static func fitsBeside(control: CGFloat, width: CGFloat, spacing: CGFloat = 16, minimumText: CGFloat) -> Bool {
        width - control - spacing >= minimumText
    }

    private struct Frames {
        var text: CGRect
        var control: CGRect
        var size: CGSize
    }

    private func frames(width: CGFloat, subviews: Subviews) -> Frames {
        guard subviews.count == 2 else {
            // A row whose control is not there, as before any lyrics have loaded, is its name alone.
            let text = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
            let size = CGSize(width: width, height: text.height)
            return Frames(text: CGRect(origin: .zero, size: size), control: .zero, size: size)
        }
        let ideal = subviews[1].sizeThatFits(.unspecified)
        if Self.fitsBeside(control: ideal.width, width: width, spacing: spacing, minimumText: minimumText) {
            let room = width - ideal.width - spacing
            let text = subviews[0].sizeThatFits(ProposedViewSize(width: room, height: nil))
            let height = max(text.height, ideal.height)
            return Frames(
                text: CGRect(x: 0, y: (height - text.height) / 2, width: room, height: text.height),
                control: CGRect(x: width - ideal.width, y: (height - ideal.height) / 2, width: ideal.width, height: ideal.height),
                size: CGSize(width: width, height: height)
            )
        }
        let text = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let control = subviews[1].sizeThatFits(ProposedViewSize(width: min(width, ideal.width), height: nil))
        let gap = control.height > 0 ? rowSpacing : 0
        return Frames(
            text: CGRect(x: 0, y: 0, width: width, height: text.height),
            control: CGRect(x: 0, y: text.height + gap, width: min(width, control.width), height: control.height),
            size: CGSize(width: width, height: text.height + gap + control.height)
        )
    }

    private func width(for proposal: ProposedViewSize, subviews: Subviews) -> CGFloat {
        if let width = proposal.width, width.isFinite { return width }
        return subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(0, +) + spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(width: width(for: proposal, subviews: subviews), subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = frames(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, [frames.text, frames.control]) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// Fields side by side, or under each other on a phone.
struct FieldRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let isNarrow = SystemDevice.isTouch && sizeClass == .compact
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout { content }
    }
}

/// A title that is too long moves slowly past, so all of it can be read. With less motion it is cut.
struct ScrollingTitle: View {
    let text: String
    let reduceMotion: Bool

    @State private var textWidth: CGFloat = 0
    @State private var room: CGFloat = 0
    @State private var offset: CGFloat = 0

    private static let gap: CGFloat = 36
    private static let pointsPerSecond: CGFloat = 28
    private var isTooLong: Bool { !reduceMotion && room > 0 && textWidth > room + 1 }

    var body: some View {
        // Cut text gives the height and the width; the moving copies lie over it.
        Text(text)
            .lineLimit(1)
            .opacity(isTooLong ? 0 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .background {
                Text(text)
                    .lineLimit(1)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                    .hidden()
            }
            .overlay(alignment: .leading) {
                if isTooLong {
                    HStack(spacing: Self.gap) {
                        Text(text)
                        Text(text)
                    }
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: offset)
                    .accessibilityHidden(true)
                }
            }
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, isTooLong ? .clear : .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 14)
                }
                // Room for marks above and below the letters, as in Thai.
                .padding(.vertical, -6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .task(id: "\(text)|\(textWidth)|\(isTooLong)") {
                offset = 0
                guard isTooLong else { return }
                let distance = textWidth + Self.gap
                let seconds = Double(distance / Self.pointsPerSecond)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2.5))
                    guard !Task.isCancelled else { return }
                    withAnimation(.linear(duration: seconds)) { offset = -distance }
                    try? await Task.sleep(for: .seconds(seconds))
                    guard !Task.isCancelled else { return }
                    offset = 0
                }
            }
    }
}
