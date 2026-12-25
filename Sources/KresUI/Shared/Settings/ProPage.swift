import RushCore
import SwiftUI

struct ProPage: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var key = ""
    @State private var isWrong = false

    private static let features: [(symbol: String, name: LocalizedStringKey, note: LocalizedStringKey)] = [
        ("pawprint", "Desktop Pet", "Six characters that dance to your music"),
        ("record.circle", "Turntable", "The cover becomes a record you can scratch"),
        ("waveform", "Visualizer", "Bars, waves or a glow that move with the song"),
        ("music.microphone", "Karaoke Scores", "Points, two singers, another key and your voice recorded"),
        ("tv", "Party Karaoke", "Lyrics, next singers and cheers on a TV"),
        ("clock.arrow.circlepath", "Time Machine", "What you listened to a year ago, as a playlist"),
        ("rectangle.portrait.on.rectangle.portrait", "Artist Cards", "Collect the artists you love, and share them"),
        ("chart.bar", "Habits", "When and how you listen, day by day"),
        ("headphones", "Headphones", "The sound corrected for the model you wear"),
        ("hand.tap", "Feel the Bass", "The trackpad taps with the drums"),
        ("lock.display", "Lock Screen Themes", "More layouts, clocks and a visualizer")
    ]

    var body: some View {
        let access = appState.proAccess
        SettingsGroup {
            VStack(alignment: .leading, spacing: 4) {
                Text(status(access)).font(.kres(15, weight: .bold)).foregroundStyle(.white)
                Text(explanation(access)).font(.kres(12)).foregroundStyle(.white.opacity(0.62))
            }
            .fixedSize(horizontal: false, vertical: true)
            if access.license == nil, let shop = access.shop {
                SettingsRow("Pay once, keep it", subtitle: "Opens a Stripe page in your browser. Your key comes by email.") {
                    Button("Buy KresMusic Pro…") { openURL(shop) }.buttonStyle(.rushProminent)
                }
                HStack(spacing: 10) {
                    SettingsField("Your key", text: $key)
                        .onSubmit(unlock)
                    Button("Unlock", action: unlock)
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
                SettingsRow("Your key", subtitle: "Remove it before you give this Mac away") {
                    Button("Remove") { access.removeKey() }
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
                        Text(feature.note).font(.kres(12)).foregroundStyle(.white.opacity(0.62))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func unlock() {
        isWrong = !appState.proAccess.unlock(with: key)
        if !isWrong { key = "" }
    }

    private func status(_ access: ProAccess) -> LocalizedStringKey {
        if access.license != nil { return "KresMusic Pro is unlocked" }
        return access.isPreview ? "Try everything for free" : "Unlock everything"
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

    func body(content: Content) -> some View {
        let isOpen = appState.proAccess.isOpen
        content
            .disabled(!isOpen)
            .opacity(isOpen ? 1 : 0.45)
            .overlay {
                if !isOpen {
                    Label("Part of KresMusic Pro", systemImage: "lock.fill")
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.7), in: Capsule())
                        .help("Unlock it in Settings, under KresMusic Pro")
                }
            }
    }
}
