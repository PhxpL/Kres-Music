#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// The window with the code guests scan. Closing it does not end the party.
@MainActor
enum PartyWindow {
    static let id = "party"
    /// Set by `MainWindowCommands`.
    static var open: (() -> Void)?

    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        open?()
    }
}

struct PartyView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 18) {
            if appState.isPartyActive {
                RunningParty()
            } else {
                invitation
            }
        }
        .padding(24)
        .frame(width: 420, height: 620)
        .background(RushTheme.baseBackground)
        .tint(appState.accent)
    }

    private var invitation: some View {
        VStack(spacing: 14) {
            Image(systemName: "party.popper.fill")
                .font(.system(size: 46))
                .foregroundStyle(appState.accent)
                .accessibilityHidden(true)
            Text("Party")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
            Text("Guests scan a code and add songs to your queue from their phones. They can't control the player.")
                .font(.system(size: 13))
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

    var body: some View {
        code
        VStack(spacing: 4) {
            Text("Scan to add songs")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            Text("Guests must be on the same Wi-Fi")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.62))
        }
        guestList
        HStack(spacing: 10) {
            Button("Copy Link") {
                if let link = appState.partyLink { Clipboard.copy(link) }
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
                Text("Connect this Mac to Wi-Fi first")
                    .font(.system(size: 14, weight: .medium))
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
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.62))
                        .padding(.top, 24)
                }
                ForEach(appState.partyGuests) { guest in
                    HStack {
                        Text(verbatim: guest.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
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
#endif
