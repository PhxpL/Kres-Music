import RushCore
import SwiftUI

struct RunningParty: View {
    @Environment(AppState.self) private var appState
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var didCopy = false
    @State private var didCopyCode = false
    @State private var didCopyTV = false
    @State private var showTVGuide = false

    var body: some View {
        // A phone on its side has no room for the guests below the code.
        let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 18))
        layout {
            code
            VStack(spacing: 18) { details }
        }
        .task { await appState.refreshPartyNetwork() }
        .staysAwakeWhileShown()
    }

    private func copyText(_ value: String, flag: Binding<Bool>) {
        Clipboard.copy(value)
        flag.wrappedValue = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            flag.wrappedValue = false
        }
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
            if appState.remoteLANIP == nil {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text("No Wi-Fi — connect so guests can join")
                        .font(.kres(12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.84))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.orange.opacity(0.14), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.75))
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
            }
        }
        guestList
        if AppFeature.partyScreen.isAvailable() {
            HStack(spacing: 8) {
                Button("Show Karaoke on a TV", systemImage: "tv") { appState.openPartyStage() }
                    .buttonStyle(.rushProminent)
                if let tvLink = appState.partyTVLink {
                    Button(didCopyTV ? "Copied" : "Copy TV Link") {
                        copyText(tvLink, flag: $didCopyTV)
                    }
                    .buttonStyle(.rush)
                }
                Button {
                    showTVGuide = true
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.rush)
                .help("How to show Karaoke on TV")
                .accessibilityLabel("How to show Karaoke on TV")
            }
            .sheet(isPresented: $showTVGuide) {
                TVKaraokeGuideView(tvLink: appState.partyTVLink)
            }
        }
        HStack(spacing: 10) {
            Button(didCopy ? "Copied" : "Copy Link") {
                guard let link = appState.partyLink else { return }
                copyText(link, flag: $didCopy)
            }
            .disabled(appState.partyLink == nil)
            if let code = appState.partyCode {
                Button(didCopyCode ? "Copied" : "Copy Code") {
                    copyText(code, flag: $didCopyCode)
                }
            }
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
                    HStack(spacing: 8) {
                        Text(verbatim: guest.name)
                            .font(.kres(14, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                        Spacer()
                        Button {
                            Task { await appState.setGuestRemoteAccess(guest, allowed: !guest.canControl) }
                        } label: {
                            Label(
                                guest.canControl ? "Remote On" : "Allow Remote",
                                systemImage: guest.canControl ? "iphone.radiowaves.left.and.right" : "iphone"
                            )
                        }
                        .buttonStyle(.rush(isSelected: guest.canControl))
                        .controlSize(.small)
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

struct PartyFeatureRow: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Environment(AppState.self) private var appState

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(appState.accent)
                .frame(width: 34, height: 34)
                .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.kres(14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct PartyQueueCard: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let upcoming = appState.engine.upcomingHeld
        return VStack(alignment: .leading, spacing: 12) {
            PartySectionHeader(title: "Party Queue", count: upcoming.count)
            if upcoming.isEmpty {
                Text("No guest songs queued yet — scan the QR code to add one.")
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 8) {
                    ForEach(upcoming) { track in
                        HStack(spacing: 10) {
                            ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 6, targetSize: 36)
                                .frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: track.title)
                                    .font(.kres(13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(verbatim: track.artistDisplay)
                                    .font(.kres(11))
                                    .foregroundStyle(.white.opacity(0.62))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            if let owner = appState.partyOwner(of: track) {
                                Text(verbatim: owner)
                                    .font(.kres(11, weight: .semibold))
                                    .foregroundStyle(appState.accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(appState.accent.opacity(0.14), in: Capsule())
                            }
                        }
                        .padding(8)
                        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
    }
}

struct PartyGuestsCard: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PartySectionHeader(title: "Guests", count: appState.partyGuests.count)
            if appState.partyGuests.isEmpty {
                Text("No guests yet. Share the QR code on the left.")
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(appState.partyGuests) { guest in
                        HStack(spacing: 8) {
                            Image(systemName: "person.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(appState.accent)
                            Text(verbatim: guest.name)
                                .font(.kres(13, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                Task { await appState.setGuestRemoteAccess(guest, allowed: !guest.canControl) }
                            } label: {
                                Label(
                                    guest.canControl ? "Remote On" : "Allow Remote",
                                    systemImage: guest.canControl ? "iphone.radiowaves.left.and.right" : "iphone"
                                )
                            }
                            .buttonStyle(.rush(isSelected: guest.canControl))
                            .controlSize(.small)
                            Button("Remove", role: .destructive) {
                                Task { await appState.removeGuest(guest) }
                            }
                            .buttonStyle(.rush)
                            .controlSize(.small)
                            .accessibilityLabel("Remove \(guest.name)")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
    }
}

struct PartySectionHeader: View {
    let title: LocalizedStringKey
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.kres(13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.86))
                .accessibilityAddTraits(.isHeader)
            Text("\(count)")
                .font(.kres(11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.7))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(.white.opacity(0.10), in: Capsule())
        }
    }
}
