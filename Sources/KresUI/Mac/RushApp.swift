#if os(macOS)
import AppKit
import RushCore
import SwiftUI

public struct RushApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var appState = AppState.shared

    public init() {
        SessionPrivacy.purgeSavedCopies()
        AppState.surfaces = MacSurfaces()
        AppLanguage.applyWritingDirection()
        NSApplication.shared.setActivationPolicy(.regular)
    }

    public var body: some Scene {
        WindowGroup("KresMusic", id: MainWindow.id) {
            RootSplitView()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .appSettingsAccess()
                .frame(minWidth: 540, minHeight: 480)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1200, height: 800)
        // Every launch opens it, also after it was closed before quitting.
        .defaultLaunchBehavior(.presented)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            MainWindowCommands()
            SidebarCommands()
            CommandGroup(after: .textEditing) {
                Button("Find…") {
                    appState.navigate(to: .search)
                    appState.isNowPlayingExpanded = false
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh") {
                    appState.refreshCurrentPage()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
            CommandMenu("Playback") {
                Button(appState.engine.isPlaying ? "Pause" : "Play") {
                    appState.engine.togglePlayPause()
                }
                .keyboardShortcut("p", modifiers: .command)

                Button("Stop") {
                    appState.engine.stop()
                }
                .keyboardShortcut(".", modifiers: .command)
                .disabled(appState.engine.currentTrack == nil)

                Button("Next Song") {
                    if !typingTook(#selector(NSResponder.moveToRightEndOfLine(_:))) { appState.engine.next() }
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)

                Button("Previous Song") {
                    if !typingTook(#selector(NSResponder.moveToLeftEndOfLine(_:))) { appState.engine.previous() }
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)

                Button("Seek Forward") {
                    appState.engine.seekBy(appState.customization.skipStepSeconds)
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command, .option])
                .disabled(appState.engine.currentTrack == nil)

                Button("Seek Backward") {
                    appState.engine.seekBy(-appState.customization.skipStepSeconds)
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command, .option])
                .disabled(appState.engine.currentTrack == nil)

                Divider()

                Button("Volume Up") {
                    if !typingTook(#selector(NSResponder.moveToBeginningOfDocument(_:))) { appState.engine.volumeUp() }
                }
                .keyboardShortcut(.upArrow, modifiers: .command)

                Button("Volume Down") {
                    if !typingTook(#selector(NSResponder.moveToEndOfDocument(_:))) { appState.engine.volumeDown() }
                }
                .keyboardShortcut(.downArrow, modifiers: .command)

                Divider()

                Toggle(
                    "AutoPlay",
                    isOn: Binding(
                        get: { appState.engine.isAutoPlayEnabled },
                        set: { appState.engine.isAutoPlayEnabled = $0 }
                    )
                )

                Toggle("Private Session", isOn: $appState.isPrivateSession)
                    .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Audio Labs") {
                    appState.showAudioLabsSheet = true
                }
                .keyboardShortcut("e", modifiers: .command)

                Button(appState.isMiniPlayerVisible ? "Hide Mini Player" : "Show Mini Player") {
                    appState.toggleMiniPlayer()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Divider()

                Button("Song Info…") {
                    appState.openTrackInfo(appState.engine.currentTrack)
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(appState.engine.currentTrack == nil)

                Button("Queue") {
                    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || appState.reduceMotionOverride
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        appState.toggleSidePanel(.queue)
                    }
                }
                .keyboardShortcut("u", modifiers: [.command, .option])

                Button(appState.isPartyActive ? "Show Party" : "Start Party…") {
                    PartyWindow.show()
                }
                .keyboardShortcut("y", modifiers: [.command, .shift])

                Button("Full-Screen Player") {
                    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || appState.reduceMotionOverride
                    withAnimation(RushMotion.momentum(reduceMotion: reduceMotion)) {
                        appState.isNowPlayingExpanded.toggle()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button(appState.isCoverLyricsFullScreen ? "Exit Cover & Lyrics Full Screen" : "Cover & Lyrics Full Screen") {
                    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || appState.reduceMotionOverride
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        if appState.isCoverLyricsFullScreen {
                            appState.exitCoverLyricsFullScreen()
                        } else {
                            appState.enterCoverLyricsFullScreen()
                        }
                    }
                }
                .disabled(appState.engine.currentTrack == nil && !appState.isCoverLyricsFullScreen)

                Button(appState.isDesktopLyricsVisible ? "Hide Desktop Lyrics" : "Show Desktop Lyrics") {
                    appState.isDesktopLyricsVisible.toggle()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button(appState.isNotchPlayerEnabled ? "Hide Notch Player" : "Show Notch Player") {
                    AppState.surfaces?.toggleNotchPlayer(appState: appState)
                }

                Button("Quick Search…") {
                    AppState.surfaces?.toggleQuickSearch(appState: appState)
                }

                Button("Recognize Song…") {
                    AppState.surfaces?.toggleSongRecognition(appState: appState)
                }

                Button(appState.extras.isPetVisible ? "Hide Desktop Pet" : "Show Desktop Pet") {
                    appState.extras.isPetVisible.toggle()
                }

                Button(appState.extras.coverStyle == .turntable ? "Show Album Cover" : "Turntable Cover") {
                    appState.extras.coverStyle = appState.extras.coverStyle == .turntable ? .cover : .turntable
                }

                Button(appState.extras.visualizer != .off ? "Hide Visualizer" : "Visualizer") {
                    appState.extras.visualizer = appState.extras.visualizer == .off ? .bars : .off
                }

                Button(appState.isKaraokeActive ? "Leave Karaoke" : "Start Karaoke") {
                    appState.isKaraokeActive ? appState.stopKaraoke() : appState.startKaraoke()
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(appState.engine.currentTrack == nil && !appState.isKaraokeActive)

                Button("Share Lyrics…") {
                    appState.shareLyrics(line: nil)
                }
                .disabled(appState.currentLyrics == nil)

                Divider()

                Button("Back") {
                    appState.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!appState.canGoBack)

                Button("Forward") {
                    appState.goForward()
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!appState.canGoForward)
            }
        }

        Window("Party", id: PartyWindow.id) {
            PartyView()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .preferredColorScheme(.dark)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        MenuBarExtra(isInserted: $appState.showMenuBarExtra) {
            MenuBarControllerView()
                .environment(appState)
        } label: {
            Image(systemName: appState.engine.isPlaying ? "waveform" : "music.note")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .preferredColorScheme(.dark)
                .background(SettingsWindowChrome())
        }
    }
}

/// Makes the Settings titlebar transparent with no divider so the song-colored backdrop runs edge-to-edge.
private struct SettingsWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.isOpaque = false
            window.backgroundColor = .clear
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// A menu's shortcut wins over a text field. These arrows move the cursor, so while someone is
/// typing the key goes to the text. A click on the menu item still does what it says.
@MainActor
private func typingTook(_ move: Selector) -> Bool {
    guard NSApp.currentEvent?.type == .keyDown, let text = NSApp.keyWindow?.firstResponder as? NSText else { return false }
    text.doCommand(by: move)
    return true
}

private struct MenuBarControllerView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let engine = appState.engine

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 8, targetSize: 44)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(engine.currentTrack?.title ?? String(localized: "Not Playing"))
                            .font(.system(size: 13, weight: .bold))
                            .lineLimit(1)
                        if engine.currentTrack?.isExplicit == true {
                            ExplicitBadge(style: .compact)
                        }
                    }
                    Text(engine.currentTrack?.artistDisplay ?? "KresMusic")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            HStack(spacing: 12) {
                Button { engine.previous() } label: {
                    Image(systemName: "backward.fill")
                }
                .buttonStyle(.rush)
                .accessibilityLabel("Previous Song")

                Button { engine.togglePlayPause() } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.rushProminent)
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                Button { engine.next() } label: {
                    Image(systemName: "forward.fill")
                }
                .buttonStyle(.rush)
                .accessibilityLabel("Next Song")
            }

            Divider()

            Toggle("Private Session", isOn: Bindable(appState).isPrivateSession)
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Desktop Lyrics", isOn: Bindable(appState).isDesktopLyricsVisible)
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Notch Player", isOn: Bindable(appState).isNotchPlayerEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)

            Toggle("Desktop Pet", isOn: Bindable(appState.extras).isPetVisible)
                .toggleStyle(.switch)
                .controlSize(.small)

            HStack(spacing: 6) {
                Button("Quick Search") {
                    AppState.surfaces?.toggleQuickSearch(appState: appState)
                }
                .buttonStyle(.rush)
                .controlSize(.small)

                Button("Recognize") {
                    AppState.surfaces?.toggleSongRecognition(appState: appState)
                }
                .buttonStyle(.rush)
                .controlSize(.small)

                Spacer()

                Button("Open") {
                    MainWindow.show()
                }
                .buttonStyle(.rush)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 264)
        .tint(appState.accent)
    }
}
#endif
