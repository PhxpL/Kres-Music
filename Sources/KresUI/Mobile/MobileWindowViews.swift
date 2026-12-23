#if os(iOS)
import SwiftUI
import UniformTypeIdentifiers

/// Closes Settings, which covers the main screen on a phone.
@MainActor
enum AppWindow {
    fileprivate static var closeSettings: (() -> Void)?

    static func show() { closeSettings?() }
}

/// The party screen, a sheet over whatever is on the phone.
@MainActor
enum PartyWindow {
    fileprivate static var open: (() -> Void)?

    static func show() { open?() }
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
    /// The same buttons at the top left as in the Mac's window.
    func mainWindowChrome(isHidden: Bool, @ViewBuilder buttons: () -> some View) -> some View {
        let buttons = buttons()
        return NavigationStack {
            toolbar(isHidden ? .hidden : .visible, for: .navigationBar)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarLeading) { buttons }
                }
                .containerBackground(.clear, for: .navigation)
        }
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

    /// Guests cannot scan a code on a screen that has gone dark.
    func staysAwakeWhileShown() -> some View {
        onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    func partyAccess() -> some View {
        modifier(PartySheetAccess())
    }

    func arrowKeyMoves(_ move: @escaping (Int) -> Void) -> some View {
        self
    }
}

private struct PartySheetAccess: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.scenePhase) private var phase
    @State private var isShown = false
    @State private var wasInBackground = false

    func body(content: Content) -> some View {
        content
            .onAppear { PartyWindow.open = { isShown = true } }
            .onChange(of: phase) {
                if phase == .background { wasInBackground = true }
                guard phase == .active, wasInBackground else { return }
                wasInBackground = false
                appState.reopenParty()
            }
            .sheet(isPresented: $isShown) {
                PartyView()
                    .presentationDragIndicator(.visible)
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            }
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
