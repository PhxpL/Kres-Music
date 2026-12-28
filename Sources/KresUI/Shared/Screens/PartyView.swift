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

enum PartyJoinLink {
    /// Resolves a pasted party URL (`http://192.168.1.10:26538/#party=...`) or host IP + optional code.
    /// Only allows `http` and `https` URLs with a non-empty host.
    static func resolve(linkOrAddress: String, code: String = "", defaultPort: Int = 26538) -> URL? {
        let raw = linkOrAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, !raw.contains(where: \.isWhitespace) else { return nil }

        let candidate: String
        let hadExplicitScheme: Bool
        if raw.contains("://") {
            hadExplicitScheme = true
            candidate = raw
        } else if raw.contains(":") && !raw.contains(".") && !raw.hasPrefix("localhost") {
            // Reject schemes like `javascript:alert(1)` or `mailto:...`
            return nil
        } else {
            hadExplicitScheme = false
            candidate = "http://\(raw)"
        }

        guard var components = URLComponents(string: candidate),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return nil }

        if !hadExplicitScheme, components.port == nil {
            components.port = defaultPort
        }
        if components.path.isEmpty {
            components.path = "/"
        }
        if (components.fragment?.isEmpty ?? true), !cleanCode.isEmpty {
            components.fragment = "party=\(cleanCode)"
        }
        return components.url
    }
}

/// Dedicated full-page Party Mode hub shown from the main sidebar.
struct PartyPageView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var didCopy = false
    @State private var didCopyCode = false
    @State private var didCopyTV = false
    @State private var showTVGuide = false
    @State private var isRotating = false
    @State private var joinInput = ""
    @State private var joinCode = ""
    @State private var joinError: String?

    private var shortAddress: String? {
        guard let ip = appState.remoteLANIP else { return nil }
        return "http://\(ip):\(AppState.remotePort)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if appState.isPartyActive {
                    activeHub
                } else {
                    idleHub
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 1080, alignment: .leading)
        }
        .task { await appState.refreshPartyNetwork() }
        .tint(appState.accent)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(appState.accent.opacity(0.18))
                    .frame(width: 48, height: 48)
                Image(systemName: "party.popper.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(appState.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Party Mode")
                    .font(.kres(28, weight: .bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Text("Let friends scan a QR code to add songs and cheer from their phones")
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.68))
            }
            Spacer(minLength: 8)
            if appState.isPartyActive {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.accent)
                        .frame(width: 8, height: 8)
                    Text(
                        appState.partyGuests.count == 1
                            ? "Live · 1 guest"
                            : "Live · \(appState.partyGuests.count) guests"
                    )
                    .font(.kres(12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(appState.accent.opacity(0.20), in: Capsule())
                .overlay(Capsule().strokeBorder(appState.accent.opacity(0.45), lineWidth: 0.75))
            }
        }
    }

    private var idleHub: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                createPartyCard
                    .frame(minWidth: 340, maxWidth: .infinity, alignment: .topLeading)
                joinExistingCard
                    .frame(minWidth: 320, maxWidth: 420, alignment: .topLeading)
            }
            VStack(alignment: .leading, spacing: 18) {
                createPartyCard
                    .frame(maxWidth: .infinity, alignment: .leading)
                joinExistingCard
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var createPartyCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "party.popper.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(appState.accent)
                    .frame(width: 40, height: 40)
                    .background(appState.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Create Party")
                        .font(.kres(18, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Host a live queue on this Mac")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                PartyFeatureRow(
                    icon: "qrcode",
                    title: "Instant QR Join",
                    detail: "Guests scan with their phone camera on the same Wi-Fi — no app needed."
                )
                PartyFeatureRow(
                    icon: "music.note.list",
                    title: "Collaborative Queue & Cheers",
                    detail: "Friends search YouTube Music, queue songs, and send live emoji cheers."
                )
                PartyFeatureRow(
                    icon: "lock.shield",
                    title: "Host Stays in Control",
                    detail: "Powered by KresMusic's Phone Remote engine — guests can't pause, skip, or change volume."
                )
            }

            HStack(spacing: 7) {
                Circle()
                    .fill(shortAddress != nil ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                if let shortAddress {
                    Text(verbatim: shortAddress)
                        .font(.kres(12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.76))
                } else {
                    Text("Connect to Wi-Fi to let guests join")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.68))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.06), in: Capsule())

            Button {
                Task { await appState.startParty() }
            } label: {
                Label("Create Party", systemImage: "party.popper.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.rushProminent)
            .controlSize(.large)
        }
        .padding(24)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
    }

    private var joinExistingCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(appState.accent)
                    .frame(width: 40, height: 40)
                    .background(appState.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Join Existing")
                        .font(.kres(18, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Join a friend's party on the same Wi-Fi")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.65))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Party link or host IP")
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 8) {
                    TextField("http://192.168.1.10:26538/#party=…", text: $joinInput)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: joinInput) { _, _ in joinError = nil }
                    Button("Paste") {
                        if let pasted = Clipboard.text?.trimmingCharacters(in: .whitespacesAndNewlines), !pasted.isEmpty {
                            joinInput = pasted
                            joinError = nil
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Party code (optional if included in link)")
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                TextField("Enter code", text: $joinCode)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: joinCode) { _, _ in joinError = nil }
            }

            if let joinError {
                Text(joinError)
                    .font(.kres(12))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                if let url = PartyJoinLink.resolve(linkOrAddress: joinInput, code: joinCode) {
                    joinError = nil
                    openURL(url)
                } else {
                    joinError = "Enter a valid party link or host IP address (e.g. 192.168.1.10)."
                }
            } label: {
                Label("Join Party", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.rushProminent)
            .controlSize(.large)
            .disabled(joinInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(24)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
    }

    private var activeHub: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                qrCard
                    .frame(width: 320)
                rightColumn
                    .frame(minWidth: 360, maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 18) {
                qrCard
                    .frame(maxWidth: .infinity)
                rightColumn
                    .frame(maxWidth: .infinity)
            }
        }
        .staysAwakeWhileShown()
    }

    private var qrCard: some View {
        VStack(spacing: 14) {
            Group {
                if let link = appState.partyLink {
                    QRCodeView(text: link, size: 240)
                } else if appState.partyCode == nil {
                    ProgressView()
                } else {
                    Text("Connect to Wi-Fi first")
                        .font(.kres(14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
            }
            .frame(width: 240, height: 240)

            VStack(spacing: 3) {
                Text("Scan to join & add songs")
                    .font(.kres(16, weight: .bold))
                    .foregroundStyle(.white)
                Text("Same Wi-Fi • No app required")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
            }

            if let shortAddress {
                HStack(spacing: 8) {
                    Text(verbatim: shortAddress)
                        .font(.kres(12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                        .textSelection(.enabled)
                    Button(didCopy ? "Copied" : "Copy Link") {
                        guard let link = appState.partyLink else { return }
                        Clipboard.copy(link)
                        didCopy = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            didCopy = false
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                    .disabled(appState.partyLink == nil)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            if let code = appState.partyCode {
                HStack(spacing: 8) {
                    Text(verbatim: code)
                        .font(.kres(11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                        .textSelection(.enabled)
                    Button(didCopyCode ? "Copied" : "Copy Code") {
                        Clipboard.copy(code)
                        didCopyCode = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            didCopyCode = false
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(spacing: 8) {
                Button {
                    isRotating = true
                    Task {
                        await appState.rotatePartyCode()
                        isRotating = false
                    }
                } label: {
                    Label("New QR", systemImage: "arrow.clockwise")
                }
                .disabled(isRotating)

                Button {
                    PartyWindow.show()
                } label: {
                    Label("Pop Out QR", systemImage: "macwindow.on.rectangle")
                }
            }
            .buttonStyle(.rush)
            .controlSize(.small)
        }
        .padding(20)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
    }

    private var rightColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            hostControlsCard
            PartyQueueCard()
            PartyGuestsCard()
        }
    }

    private var hostControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if AppFeature.partyScreen.isAvailable() {
                    Button {
                        appState.openPartyStage()
                    } label: {
                        Label("Show Karaoke on TV", systemImage: "tv")
                    }
                    .buttonStyle(.rushProminent)

                    Button {
                        showTVGuide = true
                    } label: {
                        Image(systemName: "questionmark")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.rush)
                    .help("How to show Karaoke on TV")
                    .accessibilityLabel("How to show Karaoke on TV")
                }
                Spacer(minLength: 0)
                Button(role: .destructive) {
                    Task { await appState.endParty() }
                } label: {
                    Label("End Party", systemImage: "xmark.circle")
                }
                .buttonStyle(.rush)
            }

            if let tvLink = appState.partyTVLink {
                HStack(spacing: 8) {
                    Image(systemName: "tv.badge.wifi")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    Text("Smart TV")
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.84))
                        .fixedSize()
                    Text(verbatim: tvLink)
                        .font(.kres(11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(didCopyTV ? "Copied" : "Copy") {
                        Clipboard.copy(tvLink)
                        didCopyTV = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            didCopyTV = false
                        }
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                    if let url = URL(string: tvLink) {
                        Button("Open") { openURL(url) }
                            .buttonStyle(.rush)
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(RushTheme.hairline, lineWidth: 0.75)
        )
        .sheet(isPresented: $showTVGuide) {
            TVKaraokeGuideView(tvLink: appState.partyTVLink)
        }
    }
}
