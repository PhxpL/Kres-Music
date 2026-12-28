import SwiftUI

struct LockScreenSettings: View {
    @Environment(AppState.self) private var appState

    private var isSupported: Bool { AppState.surfaces?.canCoverLockScreen ?? false }
    private var canPreview: Bool { appState.engine.currentTrack != nil && !appState.isPrivateSession }

    var body: some View {
        @Bindable var state = appState
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization

        LockScreenThumbnail(isEmpty: !canPreview)

        SettingsGroup {
            SettingsToggle(
                "Music Wallpaper",
                subtitle: isSupported ? nil : "Not supported on this macOS",
                icon: "lock.display",
                isOn: $state.lockScreenWallpaper
            )
            .disabled(!isSupported)
            SettingsChoice("Style", icon: "rectangle.inset.filled", options: LockScreenStyle.allCases, selection: $state.lockScreenStyle, name: \.name)
            SettingsChoice("Clock", icon: "clock", options: ClockStyle.allCases, selection: $extras.lockScreenClock, name: \.name)
            SettingsChoice("Visualizer", icon: "waveform", options: VisualizerStyle.allCases, selection: $extras.lockScreenVisualizer, name: \.name)
            SettingsToggle(
                "Show Synced Lyrics",
                icon: "quote.bubble",
                help: "Displays the active lyric line below the track title on the lock screen",
                isOn: $custom.lockScreenShowsLyrics
            )
            SettingsSlider(
                title: "Background Dimming",
                value: Text(verbatim: custom.lockScreenDimStrength.formatted(.percent.precision(.fractionLength(0)))),
                position: $custom.lockScreenDimStrength,
                range: 0...0.7,
                step: 0.05,
                icon: "circle.lefthalf.filled"
            )
            SettingsToggle(
                "Playback Buttons",
                icon: "play.circle",
                isOn: $state.lockScreenButtons
            )
            SettingsToggle(
                "Keep the Screen On",
                icon: "sun.max",
                isOn: $state.lockScreenStaysOn
            )
        }

        SettingsGroup {
            SettingsRow("Preview", icon: "eye") {
                Button("Show") { AppState.surfaces?.previewLockScreen(appState: state) }
                    .disabled(!canPreview)
            }
        }
    }
}

/// The lock screen in small, with the song that is playing now.
private struct LockScreenThumbnail: View {
    @Environment(AppState.self) private var appState
    let isEmpty: Bool

    /// Drawn at the size of a real screen, so the proportions are the real ones.
    private static let screen = CGSize(width: 1440, height: 900)
    private static let width: CGFloat = 352

    var body: some View {
        let scale = Self.width / Self.screen.width
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Group {
            if isEmpty {
                ZStack {
                    ArtworkMeshBackdrop(palette: appState.palette, isPlaying: false)
                    Text(appState.isPrivateSession ? "Not shown during a Private Session" : "Play a song to see it here")
                        .font(.kres(13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(20)
                }
            } else {
                LockScreenScene(showsControls: appState.lockScreenButtons, isSeen: true, findsMovingCover: false)
                    .frame(width: Self.screen.width, height: Self.screen.height)
                    .scaleEffect(scale)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: Self.width, height: Self.screen.height * scale)
        .clipShape(shape)
        .rushHairlineBorder(shape, color: RushTheme.strongHairline)
        .opacity(appState.lockScreenWallpaper || isEmpty ? 1 : 0.55)
        .frame(maxWidth: .infinity)
    }
}
