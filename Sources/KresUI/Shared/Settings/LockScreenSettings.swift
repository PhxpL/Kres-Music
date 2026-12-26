import SwiftUI

struct LockScreenSettings: View {
    @Environment(AppState.self) private var appState

    private var isSupported: Bool { AppState.surfaces?.canCoverLockScreen ?? false }
    private var canPreview: Bool { appState.engine.currentTrack != nil && !appState.isPrivateSession }

    var body: some View {
        @Bindable var state = appState
        @Bindable var pro = appState.pro

        LockScreenThumbnail(isEmpty: !canPreview)

        SettingsGroup {
            SettingsToggle(
                "Music Wallpaper",
                subtitle: isSupported
                    ? "Fill the locked screen with the cover of the song that is playing"
                    : "This version of macOS does not allow it.",
                isOn: Binding(
                    get: { appState.proAccess.isOpen && state.lockScreenWallpaper },
                    set: { state.lockScreenWallpaper = $0 }
                )
            )
            .disabled(!isSupported)
            SettingsChoice("Style", options: LockScreenStyle.allCases, selection: $state.lockScreenStyle, name: \.name)
            SettingsChoice("Clock", options: ClockStyle.allCases, selection: $pro.lockScreenClock, name: \.name)
            SettingsChoice("Visualizer", options: VisualizerStyle.allCases, selection: $pro.lockScreenVisualizer, name: \.name)
            SettingsToggle(
                "Playback Buttons",
                subtitle: "Move the pointer to pause or skip without unlocking",
                isOn: Binding(
                    get: { appState.proAccess.isOpen && state.lockScreenButtons },
                    set: { state.lockScreenButtons = $0 }
                )
            )
            SettingsToggle(
                "Keep the Screen On",
                subtitle: "While a song plays on the lock screen. Uses more battery.",
                isOn: Binding(
                    get: { appState.proAccess.isOpen && state.lockScreenStaysOn },
                    set: { state.lockScreenStaysOn = $0 }
                )
            )
        }
        .needsPro()

        SettingsGroup {
            SettingsRow("Preview", subtitle: "Press any key to close") {
                Button("Show") { AppState.surfaces?.previewLockScreen(appState: state) }
                    .disabled(!canPreview)
            }
            .needsPro()
            SettingsRow(
                "Unlocking",
                subtitle: "Touch ID and your password work as before. Press any key to see the password field."
            ) { EmptyView() }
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
