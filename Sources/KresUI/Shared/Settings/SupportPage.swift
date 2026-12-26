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
        ("pawprint", "Desktop Pet", "Dances to your music over other windows"),
        ("record.circle", "Turntable", "Spinning vinyl cover in full-screen"),
        ("waveform", "Visualizer", "Beat-reactive bars, waves, and glow"),
        ("music.microphone", "Karaoke & Key Change", "Live pitch shift, vocal reduction & scoring"),
        ("tv", "Party Karaoke", "Big-screen lyrics with phone guest queue"),
        ("clock.arrow.circlepath", "Time Machine", "Revisit your listening history by month"),
        ("rectangle.portrait.on.rectangle.portrait", "Artist Cards", "Shareable cards of your top artists"),
        ("chart.bar", "Habits", "Discover when and how you listen"),
        ("headphones", "Headphones EQ", "AutoEq profiles for your headphones"),
        ("hand.tap", "Feel the Bass", "Trackpad haptics synced to the drums"),
        ("lock.display", "Lock Screen", "Live album wallpaper & playback buttons")
    ]

    var body: some View {
        heroCard

        SettingsGroup("Voluntary Support") {
            if let supportURL = appState.proAccess.supportURL {
                SettingsRow(
                    "Support KresMusic Pro (฿99+ / $3+)",
                    subtitle: "Optional donation via Card, Link, or PromptPay · Every feature stays free forever"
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
                subtitle: "Open-source under the MIT License"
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
                subtitle: "Suggest ideas or report issues on GitHub"
            ) {
                Button("Report Issue…") {
                    openURL(ProAccess.issuesURL)
                }
            }
        }

        SettingsGroup("Included Free for Everyone") {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 220), spacing: 10)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(Self.features, id: \.symbol) { feature in
                    Button {
                        openFeature(symbol: feature.symbol)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: feature.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(appState.accent)
                                .frame(width: 26, height: 26)
                                .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(feature.name)
                                    .font(.kres(12.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(feature.note)
                                    .font(.kres(11))
                                    .foregroundStyle(.white.opacity(0.56))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.32))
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
            Text("·").foregroundStyle(.white.opacity(0.32))
            Link("Terms", destination: Self.termsURL)
            Text("·").foregroundStyle(.white.opacity(0.32))
            Link("Privacy", destination: Self.privacyURL)
            Text("·").foregroundStyle(.white.opacity(0.32))
            Link("Refunds", destination: Self.refundURL)
            Spacer(minLength: 0)
            Text("v\(AppState.version)")
                .font(.kres(11.5))
                .foregroundStyle(.white.opacity(0.45))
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
        case "hand.tap":
            onNavigate(.playback)
        case "headphones":
            onOpenAudioLabs()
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
}
