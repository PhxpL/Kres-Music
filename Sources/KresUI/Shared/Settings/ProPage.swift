import RushCore
import SwiftUI

struct ProPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var key = ""
    @State private var isWrong = false
    @State private var agreedToTerms = false

    private static let termsURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/TERMS.md")!
    private static let refundURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/REFUND_POLICY.md")!
    private static let privacyURL = URL(string: "https://github.com/PhxpL/KresMusic/blob/main/docs/PRIVACY.md")!

    private static let features: [(symbol: String, name: LocalizedStringKey, note: LocalizedStringKey?)] = [
        ("pawprint", "Desktop Pet", "Dances to your music over the other windows. Click it to play or pause, drag it to move it."),
        ("record.circle", "Turntable", nil),
        ("waveform", "Visualizer", "Moves with the song"),
        ("music.microphone", "Karaoke Scores & Key Change", nil),
        ("tv", "Party Karaoke", nil),
        ("clock.arrow.circlepath", "Time Machine", nil),
        ("rectangle.portrait.on.rectangle.portrait", "Artist Cards", nil),
        ("chart.bar", "Habits", nil),
        ("headphones", "Headphones", "Evens out the sound of the headphones you wear"),
        ("hand.tap", "Feel the Bass", "The trackpad taps with the drums. Rest a finger on it."),
        ("lock.display", "Lock Screen", nil)
    ]

    var body: some View {
        let access = appState.proAccess
        SettingsGroup {
            VStack(alignment: .leading, spacing: 4) {
                if access.license == nil && access.trialDaysLeft > 0 {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = access.remainingTrialSeconds(at: context.date)
                        Text(remaining > 0
                            ? "Trial time left: \(ProAccess.formatCountdown(seconds: remaining))"
                            : "Your 7-day trial has ended")
                            .font(.kres(15, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                } else {
                    Text(status(access)).font(.kres(15, weight: .bold)).foregroundStyle(.white)
                }
                Text(explanation(access)).font(.kres(12)).foregroundStyle(.white.opacity(0.62))
            }
            .fixedSize(horizontal: false, vertical: true)
            if access.license == nil {
                if access.canStartTrial {
                    SettingsRow("7-Day Free Trial", subtitle: "Try all 11 Pro features free for 7 days. No card required.") {
                        Button("Start Free Trial") {
                            if access.startTrial() {
                                appState.pro.reload(isOpen: appState.proAccess.isOpen)
                            }
                        }
                        .buttonStyle(.rushProminent)
                    }
                }
                if let shop = access.shop {
                    SettingsRow("Pay once, keep it", subtitle: "Billed as ฿179 THB one-time via Stripe. Your key comes by email.") {
                        Button("Buy KresMusic Pro…") { openURL(shop) }
                            .buttonStyle(.rushProminent)
                            .disabled(!agreedToTerms)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: $agreedToTerms) {
                            Text("I agree to the Terms, Privacy Policy, and 48-hour Refund Policy. I request immediate delivery of this digital key and acknowledge the loss of any statutory withdrawal right once delivered (where allowed by law). Unofficial app, not affiliated with Google, YouTube, Apple, or Spotify.")
                                .font(.kres(11))
                                .foregroundStyle(.white.opacity(0.78))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .toggleStyle(.checkbox)
                        HStack(spacing: 12) {
                            Link("Terms of Use", destination: Self.termsURL)
                            Link("48-Hour Refund Policy", destination: Self.refundURL)
                            Link("Privacy Policy", destination: Self.privacyURL)
                        }
                        .font(.kres(11, weight: .medium))
                    }
                }
                SettingsRow("License key", subtitle: "Paste your KresMusic Pro key to unlock on this Mac.") {
                    EmptyView()
                }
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
                        .font(.kres(12))
                        .foregroundStyle(.orange)
                }
            }
            if access.license != nil {
                SettingsRow("Your key") {
                    Button("Remove") {
                        access.removeKey()
                        appState.pro.reload(isOpen: appState.proAccess.isOpen)
                    }
                }
            }
        }
        .onChange(of: key) { isWrong = false }

        SettingsGroup("What Is in Pro") {
            ForEach(Self.features, id: \.symbol) { feature in
                HStack(spacing: 12) {
                    Image(systemName: feature.symbol)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(appState.accent)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.name).font(.kres(13, weight: .medium)).foregroundStyle(.white)
                        if let note = feature.note {
                            Text(note).font(.kres(12)).foregroundStyle(.white.opacity(0.62))
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func unlock() {
        isWrong = !appState.proAccess.unlock(with: key)
        if !isWrong {
            key = ""
            appState.pro.reload(isOpen: appState.proAccess.isOpen)
        }
    }

    private func status(_ access: ProAccess) -> LocalizedStringKey {
        if access.license != nil { return "KresMusic Pro is unlocked" }
        if access.trialHoursLeft > 0 {
            return access.trialHoursLeft == 1
                ? "Trial time left: 1 hour"
                : "Trial time left: \(access.trialHoursLeft) hours"
        }
        if access.hasUsedTrial { return "Your 7-day trial has ended" }
        return access.isPreview ? "Try everything for free" : "KresMusic Pro is locked"
    }

    private func explanation(_ access: ProAccess) -> LocalizedStringKey {
        if access.license != nil { return "Thank you for supporting KresMusic." }
        return access.isPreview
            ? "Pro is not for sale yet, so all of it is open while it is being tested."
            : "Everything that was free stays free. Pro adds the features below."
    }
}

extension View {
    /// Shows the feature dimmed, with a way to KresMusic Pro, while it is not open.
    func needsPro() -> some View { modifier(NeedsPro()) }
}

private struct NeedsPro: ViewModifier {
    @Environment(AppState.self) private var appState
    @State private var showUpsell = false

    func body(content: Content) -> some View {
        let isOpen = appState.proAccess.isOpen
        content
            .disabled(!isOpen)
            .opacity(isOpen ? 1 : 0.45)
            .overlay {
                if !isOpen {
                    ZStack {
                        Color.clear.contentShape(Rectangle())
                        Label("Unlock with KresMusic Pro · \(ProPricing.current)", systemImage: "lock.fill")
                            .font(.kres(12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.black.opacity(0.74), in: Capsule())
                    }
                    .onTapGesture { showUpsell = true }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .sheet(isPresented: $showUpsell) {
                ProUpsellSheet(mode: .featureLocked) { showUpsell = false }
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            }
    }
}
