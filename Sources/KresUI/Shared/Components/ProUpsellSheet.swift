import SwiftUI

/// Displays KresMusic Pro pricing in THB for Thailand and USD for everywhere else.
enum ProPricing {
    static var isThailand: Bool {
        Locale.current.region?.identifier.uppercased() == "TH"
            || Locale.current.currency?.identifier.uppercased() == "THB"
    }

    static var current: String { isThailand ? "฿179" : "$5.49" }
    static var original: String { isThailand ? "฿259" : "$7.99" }
}

/// Friendly, theme-matched showcase & upsell sheet for KresMusic Pro.
/// Used both once after first-launch Terms acceptance and whenever a free user clicks a locked Pro feature.
struct ProUpsellSheet: View {
    static let currentIntroVersion = 1
    static let introStorageKey = "rush.seenProIntroVersion"

    enum Mode {
        case firstLaunch
        case featureLocked
    }

    private static let termsURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/TERMS.md")!
    private static let refundURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/REFUND_POLICY.md")!
    private static let privacyURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/PRIVACY.md")!

    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var agreedToTerms = false
    @State private var showKeyEntry = false
    @State private var key = ""
    @State private var isWrong = false

    let mode: Mode
    let onDismiss: () -> Void

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header

            priceBanner

            VStack(alignment: .leading, spacing: 13) {
                featurePoint(
                    symbol: "pawprint.fill",
                    title: "Desktop Pet, Turntable & Visualizer",
                    detail: "A dancing companion over your windows, spinning vinyl cover, and beat-reactive visuals."
                )
                RushHairline()
                featurePoint(
                    symbol: "lock.display",
                    title: "Lock Screen & Feel the Bass",
                    detail: "Full-screen album wallpaper on your lock screen plus trackpad taps synced to the drums."
                )
                RushHairline()
                featurePoint(
                    symbol: "music.microphone",
                    title: "Karaoke, Headphones EQ & Replay Extras",
                    detail: "Key change, mic scoring, party TV stage, AutoEq headphone presets, Time Machine, Habits & Artist Cards."
                )
            }
            .padding(16)
            .rushElevatedCard(cornerRadius: 14, fill: RushTheme.insetFill)

            if appState.proAccess.shop != nil {
                consentBlock
            }

            keyEntrySection

            footerButtons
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
        .tint(appState.accent)
        .preferredColorScheme(.dark)
        .onChange(of: key) { isWrong = false }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(appState.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(mode == .firstLaunch ? "Meet KresMusic Pro" : "That's a KresMusic Pro Perk!")
                    .font(RushTheme.pageTitle(22))
                    .foregroundStyle(.white)
                Text(
                    mode == .firstLaunch
                        ? "Everything you need to listen stays free. Upgrade once to turn your Mac into a personal stage."
                        : "Unlock this and 10 more playful Mac extras — pay once, keep it forever."
                )
                .font(.kres(12))
                .foregroundStyle(.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var priceBanner: some View {
        HStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ProPricing.original)
                    .font(.kres(15, weight: .medium))
                    .strikethrough()
                    .foregroundStyle(.white.opacity(0.50))
                Text(ProPricing.current)
                    .font(.kres(26, weight: .bold))
                    .foregroundStyle(.white)
                Text("Lifetime")
                    .font(.kres(13, weight: .semibold))
                    .foregroundStyle(appState.accent)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("Launch Offer · Save 31%")
                    .font(.kres(11, weight: .semibold))
                    .foregroundStyle(appState.onAccent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(appState.accentFill, in: Capsule())
                Text("One-time payment · No subscription")
                    .font(.kres(11))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(appState.accent.opacity(0.32), lineWidth: 0.75)
        }
    }

    private var consentBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $agreedToTerms) {
                Text("I agree to the Terms, Privacy Policy, and 48-hour Refund Policy. I request immediate delivery of this digital key and acknowledge the loss of any statutory withdrawal right once delivered (where allowed by law). Unofficial app, not affiliated with Google, YouTube, Apple, or Spotify.")
                    .font(.kres(11))
                    .foregroundStyle(.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)

            HStack(spacing: 14) {
                Link("Terms of Use", destination: Self.termsURL)
                Link("48-Hour Refund Policy", destination: Self.refundURL)
                Link("Privacy Policy", destination: Self.privacyURL)
            }
            .font(.kres(11, weight: .medium))
            .foregroundStyle(appState.accent)
        }
    }

    private var keyEntrySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.16)) { showKeyEntry.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: showKeyEntry ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Already have a license key?")
                        .font(.kres(12, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.72))
            }
            .buttonStyle(.plain)

            if showKeyEntry {
                HStack(spacing: 10) {
                    SettingsField("Your key", text: $key)
                        .onSubmit(unlock)
                    Button("Unlock", action: unlock)
                        .buttonStyle(.rushProminent)
                        .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .controlSize(.small)
                }
                if isWrong {
                    Text("This key does not fit. Copy the whole line from the email.")
                        .font(.kres(11.5))
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var footerButtons: some View {
        HStack {
            Button(mode == .firstLaunch ? "Continue Free" : "Maybe Later") {
                onDismiss()
            }
            .buttonStyle(.rush)

            Spacer()

            if appState.proAccess.canStartTrial {
                Button("Start 7-Day Free Trial") {
                    if appState.proAccess.startTrial() {
                        appState.pro.reload(isOpen: appState.proAccess.isOpen)
                        onDismiss()
                    }
                }
                .buttonStyle(.rush)
            }

            if let shop = appState.proAccess.shop {
                Button {
                    openURL(shop)
                } label: {
                    Text("Get Pro — \(ProPricing.current)")
                        .font(.kres(13, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.rushProminent)
                .disabled(!agreedToTerms)
            }
        }
        .padding(.top, 2)
    }

    private func unlock() {
        isWrong = !appState.proAccess.unlock(with: key)
        if !isWrong {
            key = ""
            appState.pro.reload(isOpen: appState.proAccess.isOpen)
            onDismiss()
        }
    }

    private func featurePoint(symbol: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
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
