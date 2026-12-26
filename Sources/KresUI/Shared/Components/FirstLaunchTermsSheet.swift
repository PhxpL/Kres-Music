import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Formal, theme-matched consent dialog shown once on first launch before using KresMusic.
struct FirstLaunchTermsSheet: View {
    static let currentVersion = 1
    static let storageKey = "rush.acceptedTermsVersion"

    private static let termsURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/TERMS.md")!
    private static let refundURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/REFUND_POLICY.md")!
    private static let privacyURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/PRIVACY.md")!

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
                    detail: "KresMusic is an independent open-source beta app and is not affiliated with Google, YouTube, Apple, or Spotify. Playback depends on third-party services that may change or stop working at any time."
                )
                RushHairline()
                policyPoint(
                    symbol: "hand.raised.fill",
                    title: "Privacy & On-Device Storage",
                    detail: "KresMusic has no tracking servers. Your sign-in, listening history, queue, and karaoke voice recordings stay on your Mac. External services are contacted only when playing music, fetching lyrics, or using optional integrations."
                )
                RushHairline()
                policyPoint(
                    symbol: "clock.badge.checkmark",
                    title: "KresMusic Pro & 48-Hour Refunds",
                    detail: "KresMusic Pro is an optional one-time purchase (billed as ฿179 THB via Stripe) with an opt-in 7-day free trial. Refund requests are accepted within 48 hours of purchase, subject to mandatory local consumer law."
                )
            }
            .padding(16)
            .rushElevatedCard(cornerRadius: 14, fill: RushTheme.insetFill)

            HStack(spacing: 16) {
                Link(destination: Self.termsURL) {
                    Label("Terms of Use", systemImage: "doc.text")
                }
                Link(destination: Self.refundURL) {
                    Label("48-Hour Refund Policy", systemImage: "arrow.uturn.backward.circle")
                }
                Link(destination: Self.privacyURL) {
                    Label("Privacy Policy", systemImage: "lock.shield")
                }
            }
            .font(.kres(12, weight: .medium))
            .foregroundStyle(appState.accent)

            Toggle(isOn: $hasAgreed) {
                Text("I have read and agree to the Terms of Use, Privacy Policy, and 48-Hour Refund Policy, and understand that KresMusic is unofficial beta software provided as-is.")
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

                Button(action: onAccept) {
                    Text("Agree & Continue")
                        .font(.kres(13, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.rushProminent)
                .disabled(!hasAgreed)
            }
            .padding(.top, 2)
        }
        .padding(24)
        .frame(width: 540)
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
