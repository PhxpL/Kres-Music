import RushCore
import SwiftUI

struct ProPage: View {
    var onNavigate: (SettingsPage) -> Void = { _ in }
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
            if access.license == nil {
                if access.canStartTrial {
                    SettingsRow("7-Day Free Trial", subtitle: "No card required") {
                        Button("Start Free Trial") {
                            if access.startTrial() {
                                appState.pro.reload(isOpen: appState.proAccess.isOpen)
                            }
                        }
                        .buttonStyle(.rushProminent)
                    }
                }
                if let shop = access.shop {
                    SettingsRow("Pay once, keep it", subtitle: "\(ProPricing.billingNote) · Key sent by email") {
                        Button("Buy KresMusic Pro…") { openURL(shop) }
                            .buttonStyle(.rushProminent)
                            .disabled(!agreedToTerms)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Toggle(isOn: $agreedToTerms) {
                            Text("I agree to immediate digital delivery (waiving the 14-day withdrawal right where allowed),")
                                .font(.kres(11))
                                .foregroundStyle(.white.opacity(0.72))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .toggleStyle(.checkbox)
                        HStack(spacing: 6) {
                            Link("Terms", destination: Self.termsURL)
                            Text("·").foregroundStyle(.white.opacity(0.38))
                            Link("48-Hour Refund", destination: Self.refundURL)
                            Text("·").foregroundStyle(.white.opacity(0.38))
                            Link("Privacy", destination: Self.privacyURL)
                        }
                        .font(.kres(11, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(appState.accent)
                        .padding(.leading, 22)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("License key")
                        .font(.kres(13, weight: .medium))
                        .foregroundStyle(.white)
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
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], alignment: .leading, spacing: 10) {
                ForEach(Self.features, id: \.symbol) { feature in
                    Button {
                        openFeature(symbol: feature.symbol)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: feature.symbol)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(appState.accent)
                                .frame(width: 20)
                                .accessibilityHidden(true)
                            Text(feature.name)
                                .font(.kres(12.5, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.35))
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func openFeature(symbol: String) {
        switch symbol {
        case "pawprint", "record.circle", "waveform":
            onNavigate(.appearance)
        case "hand.tap":
            onNavigate(.playback)
        case "headphones":
            appState.showAudioLabsSheet = true
            MainWindow.show()
        case "lock.display":
            onNavigate(.lockScreen)
        case "clock.arrow.circlepath", "rectangle.portrait.on.rectangle.portrait", "chart.bar":
            appState.navigate(to: .replay)
            MainWindow.show()
        case "tv":
            PartyWindow.show()
        case "music.microphone":
            onNavigate(.lyrics)
        default:
            break
        }
    }

    private func unlock() {
        isWrong = !appState.proAccess.unlock(with: key)
        if !isWrong {
            key = ""
            appState.pro.reload(isOpen: appState.proAccess.isOpen)
        }
    }
}

/// Compact trailing status/timer badge rendered in the KresMusic Pro Settings header.
struct ProStatusBadge: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let access = appState.proAccess
        if access.license != nil {
            badge(label: "Unlocked", symbol: "checkmark.seal.fill", emphasized: true)
        } else if access.trialDaysLeft > 0 {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = access.remainingTrialSeconds(at: context.date)
                if remaining > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 11, weight: .semibold))
                        Text(ProAccess.formatCountdown(seconds: remaining))
                            .font(.kres(12, weight: .semibold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(appState.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(appState.accent.opacity(0.16), in: Capsule())
                    .overlay {
                        Capsule().stroke(appState.accent.opacity(0.32), lineWidth: 0.75)
                    }
                } else {
                    badge(label: "Trial Ended", symbol: "clock.badge.xmark", emphasized: false)
                }
            }
        } else if access.hasUsedTrial {
            badge(label: "Trial Ended", symbol: "clock.badge.xmark", emphasized: false)
        } else {
            badge(label: "Locked", symbol: "lock.fill", emphasized: false)
        }
    }

    private func badge(label: LocalizedStringKey, symbol: String, emphasized: Bool) -> some View {
        Label(label, systemImage: symbol)
            .font(.kres(11.5, weight: .semibold))
            .foregroundStyle(emphasized ? appState.accent : .white.opacity(0.72))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background((emphasized ? appState.accent.opacity(0.16) : .white.opacity(0.08)), in: Capsule())
            .overlay {
                Capsule().stroke(emphasized ? appState.accent.opacity(0.32) : .white.opacity(0.12), lineWidth: 0.75)
            }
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
