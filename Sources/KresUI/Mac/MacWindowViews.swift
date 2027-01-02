#if os(macOS)
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The main window, for screens that need it in front.
@MainActor
enum AppWindow {
    static func show() { MainWindow.show() }
}

/// Asks where a file is or should go. The app waits until the person answers.
@MainActor
enum FilePanel {
    static let isAvailable = true

    static func openFile(type: UTType) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func openFolder(prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = prompt
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func save(name: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func reveal(_ file: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    static func show(_ error: any Error) {
        NSAlert(error: error).runModal()
    }
}

/// Configures window opacity and optionally mounts full-window behind-window vibrancy.
struct WindowBackdrop: View {
    let isTranslucent: Bool
    var showsFullWindowBlur: Bool = true

    var body: some View {
        TranslucentWindowConfigurator(isTranslucent: isTranslucent)
            .frame(width: 0, height: 0)

        if isTranslucent && showsFullWindowBlur {
            NativeBehindWindowBlur(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()
        }
    }
}

/// Scoped behind-window vibrancy layer placed exclusively behind chrome regions (sidebar and player bar).
struct ChromeGlassBlurView: View {
    var material: NSVisualEffectView.Material = .hudWindow

    var body: some View {
        NativeBehindWindowBlur(material: material, blendingMode: .behindWindow)
    }
}

extension View {
    /// The buttons at the top left of the window.
    func mainWindowChrome(isHidden: Bool, @ViewBuilder buttons: () -> some View) -> some View {
        let buttons = buttons()
        // Only its buttons go: a hidden toolbar takes the window's close, minimise and zoom with it.
        return self
            // In full screen a hidden toolbar still leaves a grey strip, unless it has no background
            // and waits for the pointer.
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .windowToolbarFullScreenVisibility(isHidden ? .onHover : .visible)
            .toolbar {
                if isHidden {
                    // Holds the title bar's height. Without it the window shrinks and the page jumps.
                    ToolbarItem(placement: .navigation) {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                    }
                    .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItemGroup(placement: .navigation) { buttons }
                }
            }
    }

    /// Gives the screens inside a way to open Settings.
    func appSettingsAccess() -> some View {
        modifier(SettingsWindowAccess())
    }

    /// The size of a sheet or of the Settings window. Nil leaves that side to the content.
    func sheetSize(width: CGFloat, height: CGFloat? = nil) -> some View {
        frame(width: width, height: height)
    }

    /// The smallest size of a sheet that can grow with its content.
    func sheetSize(minWidth: CGFloat, minHeight: CGFloat) -> some View {
        frame(minWidth: minWidth, minHeight: minHeight)
    }

    /// A Mac's display follows its own settings.
    func staysAwakeWhileShown() -> some View {
        self
    }

    /// Makes the window full screen while this view is shown.
    func fillsScreenWhileShown(onUserExitedFullScreen: (() -> Void)? = nil) -> some View {
        modifier(FullScreenWhileShown(onUserExitedFullScreen: onUserExitedFullScreen))
    }

    /// Calls `move` with -1 for the up arrow and 1 for the down arrow.
    func arrowKeyMoves(_ move: @escaping (Int) -> Void) -> some View {
        onMoveCommand { direction in
            switch direction {
            case .up: move(-1)
            case .down: move(1)
            default: break
            }
        }
    }
}

private struct SettingsWindowAccess: ViewModifier {
    @Environment(\.openSettings) private var openSettings
    @State private var opener = SettingsOpener()

    func body(content: Content) -> some View {
        content
            .environment(\.showAppSettings, opener)
            .onAppear { opener.action = { openSettings() } }
    }
}

private struct FullScreenWhileShown: ViewModifier {
    var onUserExitedFullScreen: (() -> Void)?
    /// Set when this made the window full screen, so leaving puts it back.
    @State private var fullScreenWindow: NSWindow?
    @State private var isExitingProgrammatically = false

    func body(content: Content) -> some View {
        content
            .onAppear(perform: enterFullScreen)
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
                guard !isExitingProgrammatically,
                      let window = note.object as? NSWindow,
                      window === (fullScreenWindow ?? MainWindow.current) else { return }
                fullScreenWindow = nil
                onUserExitedFullScreen?()
            }
            .onDisappear {
                if let window = fullScreenWindow, window.styleMask.contains(.fullScreen) {
                    isExitingProgrammatically = true
                    window.toggleFullScreen(nil)
                }
            }
    }

    private func enterFullScreen() {
        isExitingProgrammatically = false
        guard let window = MainWindow.current,
              !window.styleMask.contains(.fullScreen) else { return }
        fullScreenWindow = window
        window.toggleFullScreen(nil)
    }
}

/// Configures the host `NSWindow` for true macOS semi-transparent behind-window vibrancy.
private struct TranslucentWindowConfigurator: NSViewRepresentable {
    let isTranslucent: Bool

    func makeNSView(context: Context) -> NSView {
        let view = ConfiguratorView()
        view.isTranslucent = isTranslucent
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? ConfiguratorView else { return }
        view.isTranslucent = isTranslucent
        view.applyWindowStyle()
    }

    private final class ConfiguratorView: NSView {
        var isTranslucent: Bool = true
        private var lastAppliedTranslucent: Bool?
        private var doubleClickMonitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            lastAppliedTranslucent = nil
            applyWindowStyle()
            installTitlebarDoubleClickMonitor()
        }

        isolated deinit {
            if let monitor = doubleClickMonitor {
                NSEvent.removeMonitor(monitor)
            }
        }

        private func installTitlebarDoubleClickMonitor() {
            guard doubleClickMonitor == nil else { return }
            doubleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                guard let self,
                      event.clickCount == 2,
                      let window = self.window,
                      event.window === window,
                      !window.styleMask.contains(.fullScreen),
                      event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else {
                    return event
                }

                let topBandHeight: CGFloat = 52
                let yFromTop = window.frame.height - event.locationInWindow.y
                guard yFromTop >= 0 && yFromTop <= topBandHeight else {
                    return event
                }

                // Skip interactive toolbar/window buttons so double-clicking a button never zooms the window.
                if let hitView = window.contentView?.superview?.hitTest(event.locationInWindow),
                   hitView is NSButton || hitView is NSSegmentedControl || hitView is NSTextField || hitView is NSSlider {
                    return event
                }

                window.zoom(nil)
                return nil
            }
        }

        func applyWindowStyle() {
            guard let window else { return }
            guard lastAppliedTranslucent != isTranslucent else { return }
            lastAppliedTranslucent = isTranslucent
            if isTranslucent {
                window.isOpaque = false
                window.backgroundColor = .clear
            } else {
                window.isOpaque = true
                window.backgroundColor = NSColor(RushTheme.baseBackground)
            }
        }
    }
}

/// Real GPU-accelerated macOS behind-window vibrancy (`NSVisualEffectView`).
private struct NativeBehindWindowBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != blendingMode {
            nsView.blendingMode = blendingMode
        }
        if nsView.state != .active {
            nsView.state = .active
        }
    }
}
#endif
