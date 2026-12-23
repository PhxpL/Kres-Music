#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// Closes Settings, which covers the main screen.
@MainActor
enum AppWindow {
    fileprivate static var closeSettings: (() -> Void)?

    static func show() { closeSettings?() }
}

/// A phone shares files instead of asking where they go.
@MainActor
enum FilePanel {
    static let isAvailable = false

    static func openFile(type: UTType) -> URL? { nil }
    static func openFolder(prompt: String) -> URL? { nil }
    static func save(name: String, type: UTType) -> URL? { nil }
    static func reveal(_ file: URL) {}
    static func show(_ error: any Error) {}
}

/// There is nothing behind the app to show through.
struct WindowBackdrop: View {
    let isTranslucent: Bool

    var body: some View {
        RushTheme.baseBackground.ignoresSafeArea()
    }
}

/// Shortcuts that work in every app exist only on a Mac, so Settings never lists this page.
struct ShortcutSettings: View {
    var body: some View { EmptyView() }
}

extension View {
    /// Nothing here. The menu button is in the sidebar, and a swipe from the left edge goes back.
    func mainWindowChrome(isHidden: Bool, @ViewBuilder buttons: () -> some View) -> some View {
        self
    }

    func appSettingsAccess() -> some View {
        modifier(SettingsSheetAccess())
    }

    /// The Mac's size where it fits, as on an iPad. A phone is narrower, so there a sheet fills the width.
    func sheetSize(width: CGFloat, height: CGFloat? = nil) -> some View {
        frame(idealWidth: width, maxWidth: .infinity, idealHeight: height, maxHeight: .infinity)
            .presentationSizing(.fitted)
    }

    func sheetSize(minWidth: CGFloat, minHeight: CGFloat) -> some View {
        sheetSize(width: minWidth, height: minHeight)
    }

    func fillsScreenWhileShown() -> some View {
        self
    }

    func arrowKeyMoves(_ move: @escaping (Int) -> Void) -> some View {
        self
    }
}

private struct SettingsSheetAccess: ViewModifier {
    @Environment(AppState.self) private var appState
    @State private var isShown = false
    @State private var opener = SettingsOpener()

    func body(content: Content) -> some View {
        content
            .environment(\.showAppSettings, opener)
            .onAppear {
                opener.action = { isShown = true }
                AppWindow.closeSettings = { isShown = false }
            }
            .sheet(isPresented: $isShown) {
                SettingsView()
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            }
    }
}
#endif
