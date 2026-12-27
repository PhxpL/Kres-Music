import RushCore
import SwiftUI

/// Multi-step setup assistant that remembers the active step across restarts.
struct SetupAssistantSheet: View {
    @Environment(AppState.self) private var appState
    @Bindable var store: SetupFlowStore

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.white.opacity(0.10))
            stepBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(Color.white.opacity(0.10))
            footer
        }
        .frame(width: 520, height: 420)
        .background(Color(red: 14 / 255, green: 14 / 255, blue: 18 / 255))
        .onDisappear {
            if !store.isCompleted {
                store.suspend()
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("KresMusic Setup")
                    .font(.kres(16, weight: .bold))
                    .foregroundStyle(.white)
                Text("Step \(store.currentStep.rawValue + 1) of \(SetupStep.allCases.count)")
                    .font(.kres(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(SetupStep.allCases) { step in
                    Capsule()
                        .fill(step.rawValue <= store.currentStep.rawValue ? appState.accent : Color.white.opacity(0.18))
                        .frame(width: step == store.currentStep ? 22 : 8, height: 6)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var stepBody: some View {
        @Bindable var state = appState

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch store.currentStep {
                case .welcome:
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 32))
                            .foregroundStyle(appState.accent)
                        Text("Make KresMusic yours")
                            .font(.kres(22, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Set up your account, floating surfaces, and global shortcuts. If you quit mid-way, setup will pick up right where you left off.")
                            .font(.kres(13.5))
                            .foregroundStyle(.white.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                case .account:
                    VStack(alignment: .leading, spacing: 12) {
                        Text("YouTube Music Account")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Optional — you can search and play right away without signing in. Sign in to sync playlists and liked songs.")
                            .font(.kres(13))
                            .foregroundStyle(.white.opacity(0.72))

                        if appState.isSignedIn, let account = appState.accountInfo {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                Text("Signed in as \(account.name)")
                                    .font(.kres(13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            Button("Sign In with Google…") {
                                appState.showLoginSheet = true
                            }
                            .buttonStyle(.rushProminent)
                        }
                    }

                case .surfaces:
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Around Your Mac")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Choose where KresMusic lives while you work.")
                            .font(.kres(13))
                            .foregroundStyle(.white.opacity(0.72))

                        Toggle("Menu Bar Controls", isOn: $state.showMenuBarExtra)
                            .toggleStyle(.switch)
                        Toggle("Notch / Dynamic Island Player", isOn: $state.isNotchPlayerEnabled)
                            .toggleStyle(.switch)
                        Toggle("Desktop Lyrics", isOn: $state.isDesktopLyricsVisible)
                            .toggleStyle(.switch)
                    }

                case .shortcuts:
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Global Shortcuts")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Control playback, search over any full-screen app, or recognize songs from anywhere. You can customize every shortcut in Settings › Shortcuts.")
                            .font(.kres(13))
                            .foregroundStyle(.white.opacity(0.72))

                        VStack(alignment: .leading, spacing: 8) {
                            shortcutHint("Quick Search", keys: "⌃⌥F")
                            shortcutHint("Notch Player", keys: "⌃⌥N")
                            shortcutHint("Recognize Song", keys: "⌃⌥⇧F")
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .padding(22)
        }
    }

    private func shortcutHint(_ label: LocalizedStringKey, keys: String) -> some View {
        HStack {
            Text(label)
                .font(.kres(13, weight: .medium))
                .foregroundStyle(.white.opacity(0.88))
            Spacer()
            Text(keys)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    private var footer: some View {
        HStack {
            Button("Skip") {
                store.skip()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white.opacity(0.62))

            Spacer()

            if store.currentStep.previous != nil {
                Button("Back") {
                    store.goBack()
                }
                .buttonStyle(.rush)
            }

            Button(store.currentStep.next == nil ? "Done" : "Continue") {
                store.advance()
            }
            .buttonStyle(.rushProminent)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }
}
