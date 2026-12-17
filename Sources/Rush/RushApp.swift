import AppKit
import RushCore
import SwiftUI

@main
struct RushApp: App {
    @State private var appState = AppState.shared

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("KresMusic") {
            RootSplitView()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .frame(minWidth: 960, minHeight: 620)
                .background(RushTheme.baseBackground)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Playback") {
                Button(appState.engine.isPlaying ? "Pause" : "Play") {
                    appState.engine.togglePlayPause()
                }
                .keyboardShortcut("p", modifiers: .command)

                Button("Next Track") {
                    appState.engine.next()
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)

                Button("Previous Track") {
                    appState.engine.previous()
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)

                Divider()

                Button("Toggle Now Playing & Lyrics") {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                        appState.isNowPlayingExpanded.toggle()
                    }
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Search") {
                    appState.navigate(to: .search)
                    appState.isNowPlayingExpanded = false
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Back") {
                    appState.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!appState.canGoBack)
            }
        }

        Settings {
            SettingsView()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .preferredColorScheme(.dark)
        }
    }
}
