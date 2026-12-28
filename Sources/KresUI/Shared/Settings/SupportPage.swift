import SwiftUI

/// Voluntary support & open-source feature explorer page in Settings.
/// Every feature in KresMusic is 100% free and open-source (MIT).
struct SupportPage: View {
    var onNavigate: (SettingsPage) -> Void = { _ in }
    var onOpenAudioLabs: () -> Void = {}
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL

    private struct SupportFeature {
        let symbol: String
        let name: LocalizedStringKey
        let note: LocalizedStringKey
    }

    private static let features: [SupportFeature] = [
        SupportFeature(symbol: "macbook", name: "Notch Player", note: "Dynamic Island pill & word-synced lyrics"),
        SupportFeature(symbol: "magnifyingglass", name: "Quick Search", note: "Spotlight for your music over any app"),
        SupportFeature(symbol: "shazam.logo.fill", name: "Song Recognition", note: "Identify songs with ShazamKit"),
        SupportFeature(symbol: "dot.radiowaves.left.and.right", name: "Dolby Atmos", note: "Native Spatial Audio passthrough"),
        SupportFeature(symbol: "party.popper.fill", name: "Party Mode", note: "QR queue & live cheers on Wi-Fi"),
        SupportFeature(symbol: "hand.tap", name: "Feel the Bass", note: "Trackpad haptics synced to drums"),
        SupportFeature(symbol: "music.microphone", name: "Karaoke Studio", note: "Vocal cut, key shift & live score"),
        SupportFeature(symbol: "pawprint", name: "Desktop Pet", note: "Dances to every beat on screen"),
        SupportFeature(symbol: "lock.display", name: "Music Lock Screen", note: "Live album art & glass controls"),
        SupportFeature(symbol: "quote.bubble", name: "Wallpaper Lyrics", note: "Synced lyrics behind desktop icons"),
        SupportFeature(symbol: "server.rack", name: "Subsonic / Navidrome", note: "Stream from your own music server"),
        SupportFeature(symbol: "clock.arrow.circlepath", name: "Replay & Time Machine", note: "Habits, history & artist cards")
    ]

    private static let featureSettingsPages: [String: SettingsPage] = [
        "macbook": .notch,
        "magnifyingglass": .quickSearch,
        "shazam.logo.fill": .quickSearch,
        "pawprint": .desktopPet,
        "record.circle": .appearance,
        "waveform": .appearance,
        "hand.tap": .miniPlayer,
        "dot.radiowaves.left.and.right": .playback,
        "lock.display": .lockScreen,
        "music.microphone": .lyrics,
        "quote.bubble": .lyrics,
        "server.rack": .connections
    ]

    var body: some View {
        heroCard

        SettingsGroup("Voluntary Support") {
            if let donateURL = appState.supportLinks.donateURL {
                SettingsRow(
                    "Donate to Support KresMusic",
                    subtitle: "100% optional via Card, Link, or PromptPay · Every feature stays free forever",
                    icon: "heart.fill"
                ) {
                    Button {
                        openURL(donateURL)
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
                    openURL(SupportLinks.githubRepoURL)
                } label: {
                    Label("GitHub", systemImage: "star.fill")
                }
                .buttonStyle(appState.supportLinks.donateURL == nil ? .rushProminent : .rush)
            }
            SettingsRow(
                "Feedback & Bug Reports",
                icon: "bubble.left.and.exclamationmark.bubble.right",
                help: "Suggest ideas or report issues on GitHub"
            ) {
                Button("Report Issue…") {
                    openURL(SupportLinks.issuesURL)
                }
            }
        }

        SettingsGroup("Everything Included — 100% Free") {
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
            Link("MIT License", destination: SupportLinks.licenseURL)
            Text("·").foregroundStyle(RushTheme.tertiaryText)
            Link("Terms", destination: SupportLinks.termsURL)
            Text("·").foregroundStyle(RushTheme.tertiaryText)
            Link("Privacy", destination: SupportLinks.privacyURL)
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
                Text("Every feature in KresMusic is completely free forever. Voluntary donations help support ongoing development.")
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
        if let settingsPage = Self.featureSettingsPages[symbol] {
            onNavigate(settingsPage)
            return
        }
        switch symbol {
        case "headphones":
            onOpenAudioLabs()
        case "clock.arrow.circlepath":
            appState.navigate(to: .replay)
            MainWindow.show()
        case "party.popper.fill":
            appState.navigate(to: .party)
            MainWindow.show()
        default:
            break
        }
    }
}
