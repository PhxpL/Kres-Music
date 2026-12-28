import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Formal, theme-matched consent dialog shown once on first launch before using KresMusic.
struct FirstLaunchTermsSheet: View {
    static let currentVersion = 1
    static let storageKey = "rush.acceptedTermsVersion"

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @State private var hasAgreed = false

    let onAccept: () -> Void

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            VStack(alignment: .leading, spacing: 14) {
                policyPoint(
                    symbol: "music.note.list",
                    title: "Unofficial Client & Third-Party Services",
                    detail: """
                    KresMusic is an independent open-source app and is not affiliated with Google, YouTube, Apple, or Spotify. \
                    Playback depends on third-party services that may change or stop working at any time.
                    """
                )
                RushHairline()
                policyPoint(
                    symbol: "hand.raised.fill",
                    title: "Privacy & On-Device Storage",
                    detail: """
                    KresMusic has no tracking servers. Your sign-in, listening history, queue, and karaoke voice recordings \
                    stay on your Mac. External services are contacted only when playing music, fetching lyrics, or using optional \
                    integrations.
                    """
                )
                RushHairline()
                policyPoint(
                    symbol: "heart.fill",
                    title: "Free, Open-Source & Voluntary Donations",
                    detail: """
                    Every feature in KresMusic is completely free and open-source under the MIT License. \
                    Voluntary donations are always optional.
                    """
                )
            }
            .padding(16)
            .rushElevatedCard(cornerRadius: 14, fill: RushTheme.insetFill)

            HStack(spacing: 16) {
                Link(destination: SupportLinks.termsURL) {
                    Label("Terms of Use", systemImage: "doc.text")
                }
                Link(destination: SupportLinks.privacyURL) {
                    Label("Privacy Policy", systemImage: "lock.shield")
                }
                Link(destination: SupportLinks.licenseURL) {
                    Label("MIT License", systemImage: "checkmark.seal")
                }
            }
            .font(.kres(12, weight: .medium))
            .foregroundStyle(appState.accent)

            Toggle(isOn: $hasAgreed) {
                Text("""
                I have read and agree to the Terms of Use and Privacy Policy, \
                and understand that KresMusic is unofficial open-source software provided as-is.
                """)
                    .font(.kres(12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)

            HStack {
                #if os(macOS)
                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.rush)
                #endif

                Spacer()

                Button("Agree & Continue", action: onAccept)
                    .buttonStyle(.rushProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!hasAgreed)
            }
            .padding(.top, 2)
        }
        .padding(24)
        .sheetSize(width: 540)
        .background {
            SongReactiveTranslucentBackdrop()
                .ignoresSafeArea()
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(reduceTransparency ? 0.16 : 0.12), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .interactiveDismissDisabled(true)
        .tint(appState.accent)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 38, weight: .regular))
                .foregroundStyle(appState.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Welcome to KresMusic")
                    .font(RushTheme.pageTitle(22))
                    .foregroundStyle(.white)
                Text("Please review and accept our terms before continuing.")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.64))
            }
        }
    }

    private func policyPoint(symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(appState.accent)
                .frame(width: 22, height: 22)
                .padding(.top, 1)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.kres(13, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.kres(11.5))
                    .foregroundStyle(.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
