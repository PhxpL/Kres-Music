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

                Button("Volume Up") {
                    appState.engine.volumeUp()
                }
                .keyboardShortcut(.upArrow, modifiers: .command)

                Button("Volume Down") {
                    appState.engine.volumeDown()
                }
                .keyboardShortcut(.downArrow, modifiers: .command)

                Divider()

                Toggle("Private Session", isOn: $appState.isPrivateSession)
                    .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Audio Labs & Equalizer…") {
                    appState.showAudioLabsSheet = true
                }
                .keyboardShortcut("e", modifiers: .command)

                Button(appState.isMiniPlayerVisible ? "Hide Mini Player" : "Show Mini Player") {
                    appState.toggleMiniPlayer()
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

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
                .preferredColorScheme(.dark)
        }
    }
}

private struct MenuBarControllerView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let engine = appState.engine

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ArtworkImage(url: engine.currentTrack?.mediumArtworkURL, cornerRadius: 8, targetSize: 88)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(engine.currentTrack?.title ?? "Not Playing")
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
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
                .buttonStyle(.bordered)

                Button { engine.togglePlayPause() } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button { engine.next() } label: {
                    Image(systemName: "forward.fill")
                }
                .buttonStyle(.bordered)
            }

            Divider()

            Toggle("Private Session", isOn: Bindable(appState).isPrivateSession)
                .toggleStyle(.switch)
                .controlSize(.small)

            HStack {
                Button(appState.isMiniPlayerVisible ? "Hide Mini Player" : "Mini Player") {
                    appState.toggleMiniPlayer()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("Open KresMusic") {
                    NSApp.activate(ignoringOtherApps: true)
                    NSApp.windows.first(where: { !($0 is NSPanel) })?.makeKeyAndOrderFront(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 264)
    }
}
