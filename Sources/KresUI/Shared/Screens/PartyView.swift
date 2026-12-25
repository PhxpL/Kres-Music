import RushCore
import SwiftUI

/// Where the host starts, watches and ends a party.
struct PartyView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if appState.isPartyActive {
                RunningParty()
            } else {
                invitation
            }
        }
        .padding(24)
        .sheetSize(width: 420, height: 620)
        .background(RushTheme.baseBackground.ignoresSafeArea())
        .tint(appState.accent)
    }

    private var invitation: some View {
        VStack(spacing: 14) {
            Image(systemName: "party.popper.fill")
                .font(.system(size: 46))
                .foregroundStyle(appState.accent)
                .accessibilityHidden(true)
            Text("Party")
                .font(.kres(24, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
            Text("Guests scan a code and add songs to your queue from their phones. They can't control the player.")
                .font(.kres(13))
                .foregroundStyle(.white.opacity(0.66))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Start Party") {
                Task { await appState.startParty() }
            }
            .buttonStyle(.rushProminent)
            .controlSize(.large)
            .padding(.top, 6)
        }
        .frame(maxWidth: 300, maxHeight: .infinity)
    }
}

private struct RunningParty: View {
    @Environment(AppState.self) private var appState
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var didCopy = false

    var body: some View {
        // A phone on its side has no room for the guests below the code.
        let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 18))
        layout {
            code
            VStack(spacing: 18) { details }
        }
        .staysAwakeWhileShown()
    }

    @ViewBuilder
    private var details: some View {
        VStack(spacing: 4) {
            Text("Scan to add songs")
                .font(.kres(20, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
            Text("Guests must be on the same Wi-Fi")
                .font(.kres(12))
                .foregroundStyle(.white.opacity(0.62))
        }
        guestList
        if AppFeature.partyScreen.isAvailable() {
            Button("Show Karaoke on a TV", systemImage: "tv") { appState.openPartyStage() }
                .buttonStyle(.rushProminent)
                .help("Opens the lyrics, the next singers and the code on another display")
                .needsPro()
        }
        HStack(spacing: 10) {
            Button(didCopy ? "Copied" : "Copy Link") {
                guard let link = appState.partyLink else { return }
                Clipboard.copy(link)
                didCopy = true
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    didCopy = false
                }
            }
            .disabled(appState.partyLink == nil)
            Button("End Party", role: .destructive) {
                Task { await appState.endParty() }
            }
        }
        .buttonStyle(.rush)
    }

    private var code: some View {
        Group {
            if let link = appState.partyLink {
                QRCodeView(text: link, size: 260)
            } else if appState.partyCode == nil {
                ProgressView()
            } else {
                Text("Connect to Wi-Fi first")
                    .font(.kres(14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(width: 260, height: 260)
    }

    private var guestList: some View {
        ScrollView {
            VStack(spacing: 6) {
                if appState.partyGuests.isEmpty {
                    Text("No guests yet")
                        .font(.kres(13))
                        .foregroundStyle(.white.opacity(0.62))
                        .padding(.top, 24)
                }
                ForEach(appState.partyGuests) { guest in
                    HStack {
                        Text(verbatim: guest.name)
                            .font(.kres(14, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                        Spacer()
                        Button("Remove", role: .destructive) {
                            Task { await appState.removeGuest(guest) }
                        }
                        .buttonStyle(.rush)
                        .controlSize(.small)
                        .accessibilityLabel("Remove \(guest.name)")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity)
    }
}
