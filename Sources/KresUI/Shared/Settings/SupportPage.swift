import SwiftUI

/// Voluntary support & open-source feature explorer page in Settings.
/// Every feature in KresMusic is free and open-source (MIT) with no paywall or trial.
struct SupportPage: View {
    var onNavigate: (SettingsPage) -> Void = { _ in }
    var onOpenAudioLabs: () -> Void = {}
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    private static let termsURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/docs/TERMS.md")!
    private static let privacyURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/docs/PRIVACY.md")!
    private static let refundURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/docs/REFUND_POLICY.md")!
    private static let licenseURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/LICENSE")!

    private static let features: [(symbol: String, name: LocalizedStringKey, note: LocalizedStringKey)] = [
        ("dot.radiowaves.left.and.right", "Dolby Atmos", "Native Spatial Audio passthrough"),
        ("party.popper.fill", "Party Mode", "QR queue & live cheers on Wi-Fi"),
        ("hand.tap", "Feel the Bass", "Trackpad haptics synced to drums"),
        ("music.microphone", "Karaoke Studio", "Vocal cut, key shift & live score"),
        ("pawprint", "Desktop Pet", "Dances to every beat on screen"),
        ("lock.display", "Music Lock Screen", "Live album art & glass controls"),
        ("quote.bubble", "Word-Synced Lyrics", "Live translation & pronunciation"),
        ("headphones", "Headphones AutoEq", "Tuned for your exact model"),
        ("record.circle", "Vinyl Turntable", "Interactive spinning record cover"),
        ("iphone", "Phone Remote", "Control playback from any phone"),
        ("waveform", "Audio Visualizer", "Beat-reactive bars, waves & glow"),
        ("clock.arrow.circlepath", "Replay & Time Machine", "Habits, history & artist cards")
    ]

    var body: some View {
        heroCard

        SettingsGroup("Voluntary Support") {
            if let supportURL = appState.proAccess.supportURL {
                SettingsRow(
                    "Support KresMusic",
                    subtitle: "Optional tip via Card, Link, or PromptPay · Every feature stays free forever",
                    icon: "heart.fill"
                ) {
                    Button {
                        openURL(supportURL)
                    } label: {
                        Label("Donate…", systemImage: "heart.fill")
                    }
                    .buttonStyle(.rushProminent)
                }
            }
            SettingsRow(
                "Star on GitHub",
                icon: "star.fill",
                help: "Open-source under the MIT License"
            ) {
                Button {
                    openURL(ProAccess.githubRepoURL)
                } label: {
                    Label("GitHub", systemImage: "star.fill")
                }
                .buttonStyle(appState.proAccess.supportURL == nil ? .rushProminent : .rush)
            }
            SettingsRow(
                "Feedback & Bug Reports",
                icon: "bubble.left.and.exclamationmark.bubble.right",
                help: "Suggest ideas or report issues on GitHub"
            ) {
                Button("Report Issue…") {
                    openURL(ProAccess.issuesURL)
                }
            }
        }

        SettingsGroup("Crafted for Music Lovers") {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 220), spacing: 10)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(Self.features, id: \.symbol) { feature in
                    Button {
                        openFeature(symbol: feature.symbol)
                    } label: {
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: feature.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(appState.accent)
                                .frame(width: 28, height: 28)
                                .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(feature.name)
                                    .font(.kres(12.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(feature.note)
                                    .font(.kres(11))
                                    .foregroundStyle(.white.opacity(0.58))
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(RushTheme.tertiaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(.white.opacity(0.06), lineWidth: 0.75)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.98))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 2)
        }

        HStack(spacing: 10) {
            Link("MIT License", destination: Self.licenseURL)
            Text("·").foregroundStyle(RushTheme.tertiaryText)
            Link("Terms", destination: Self.termsURL)
            Text("·").foregroundStyle(RushTheme.tertiaryText)
            Link("Privacy", destination: Self.privacyURL)
            Text("·").foregroundStyle(RushTheme.tertiaryText)
            Link("Refunds", destination: Self.refundURL)
            Spacer(minLength: 0)
            Text("v\(AppState.version)")
                .font(.kres(11.5))
                .foregroundStyle(RushTheme.tertiaryText)
        }
        .font(.kres(11.5, weight: .medium))
        .foregroundStyle(appState.accent)
        .padding(.horizontal, 4)
    }

    private var heroCard: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "heart.circle.fill")
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(appState.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Free & Open Source")
                        .font(.kres(15, weight: .bold))
                        .foregroundStyle(.white)
                    Text("MIT")
                        .font(.kres(10, weight: .bold))
                        .foregroundStyle(appState.onAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(appState.accentFill, in: Capsule())
                }
                Text("Every visual, karaoke, audio, and Replay feature is unlocked for everyone — no trials, no license keys, no paywalls.")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(appState.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(appState.accent.opacity(0.28), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
    }

    private func openFeature(symbol: String) {
        switch symbol {
        case "pawprint", "record.circle", "waveform":
            onNavigate(.appearance)
        case "hand.tap", "dot.radiowaves.left.and.right":
            onNavigate(.playback)
        case "headphones":
            onOpenAudioLabs()
        case "lock.display":
            onNavigate(.lockScreen)
        case "clock.arrow.circlepath":
            appState.navigate(to: .replay)
            MainWindow.show()
        case "party.popper.fill":
            appState.navigate(to: .party)
            MainWindow.show()
        case "music.microphone", "quote.bubble":
            onNavigate(.lyrics)
        case "iphone":
            onNavigate(.remote)
        default:
            break
        }
    }
}
