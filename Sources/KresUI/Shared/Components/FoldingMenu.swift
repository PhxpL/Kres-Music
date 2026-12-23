import SwiftUI

/// The menu on a touch screen. Folded it is one round button with three lines. Open, a capsule of
/// icons has dropped down out of that button.
struct FoldingMenu<Icons: View>: View {
    static var width: CGFloat { 56 }
    static var gap: CGFloat { 10 }
    /// From the top of the screen's safe area to the end of the button.
    static var room: CGFloat { width + 8 }

    let isOpen: Bool
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let toggle: () -> Void
    @ViewBuilder let icons: () -> Icons

    @State private var iconsHeight: CGFloat = 0

    static func height(isOpen: Bool, icons: CGFloat, room: CGFloat = .infinity, reduceMotion: Bool) -> CGFloat {
        isOpen || reduceMotion ? min(icons, room) : width
    }

    var body: some View {
        GeometryReader { area in
            let below = max(0, area.size.height - Self.width - Self.gap - 16)
            let height = Self.height(isOpen: isOpen, icons: iconsHeight, room: below, reduceMotion: reduceMotion)

            VStack(spacing: Self.gap) {
                button

                ScrollView(showsIndicators: false) {
                    icons()
                        .frame(width: Self.width)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { iconsHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: Self.width, height: height)
                // Dark enough that the page's words do not mix with the icons.
                .background(Color.black.opacity(0.72))
                .clipShape(Capsule())
                .modifier(MenuGlass(shape: Capsule(), reduceTransparency: reduceTransparency))
                // Folded, it sits inside the button.
                .offset(y: isOpen || reduceMotion ? 0 : -(Self.width + Self.gap))
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
            }
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var button: some View {
        Button(action: toggle) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: Self.width, height: Self.width)
                .contentShape(Circle())
        }
        .buttonStyle(RushPressStyle())
        .modifier(MenuGlass(shape: Circle(), reduceTransparency: reduceTransparency))
        .iconHelp(isOpen ? "Collapse Sidebar" : "Expand Sidebar")
        .zIndex(1)
    }
}

/// Which pages a touch screen keeps in the folding menu, and which have a button of their own beside it.
enum TouchMenuPages {
    static let corner: [SidebarDestination] = [.explore, .search]
    static var folded: [SidebarDestination] { [.home] + SidebarDestination.libraryPages() }
    static let buttonSpacing: CGFloat = 16

    /// Reading down the page, only Search stays in the top right corner.
    static func isTuckedAway(_ page: SidebarDestination, isScrolledDown: Bool) -> Bool {
        isScrolledDown && page == .explore
    }
}

/// A round button in the top row, like the menu's own.
struct TopRowButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let tint: Color
    let reduceTransparency: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: FoldingMenu<EmptyView>.width, height: FoldingMenu<EmptyView>.width)
                .contentShape(Circle())
        }
        .buttonStyle(RushPressStyle())
        .modifier(MenuGlass(shape: Circle(), reduceTransparency: reduceTransparency))
        .accessibilityLabel(title)
    }
}

private struct MenuGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let reduceTransparency: Bool

    func body(content: Content) -> some View {
        content.rustGlassMaterial(
            .regular, in: shape, tint: nil, interactive: false,
            reduceTransparency: reduceTransparency, castsShadow: true
        )
    }
}
