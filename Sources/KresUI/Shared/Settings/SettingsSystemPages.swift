import KresCoreBindings
import RushCore
import SwiftUI

// MARK: - Software Update

struct UpdateAvailableSettings: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var isChecking = false
    @State private var statusMessage: LocalizedStringKey?

    var body: some View {
        @Bindable var state = appState

        if let update = appState.availableUpdate {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "KresMusic \(update.version) is Available")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text(verbatim: "You're currently on version \(AppState.version)")
                            .font(.kres(12.5))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer(minLength: 8)
                    Button {
                        openURL(update.page)
                    } label: {
                        Label("Download Update", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.large)
                }
            }
            .padding(18)
            .background(appState.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(appState.accent.opacity(0.32), lineWidth: 0.75)
            }
        }

        SettingsGroup("Preferences") {
            SettingsToggle(
                "Tell Me About New Versions",
                icon: "arrow.down.circle",
                isOn: $state.checksForUpdates
            )
            SettingsRow("Version \(AppState.version)", subtitle: statusMessage, icon: "arrow.clockwise") {
                Button("Check Again") {
                    isChecking = true
                    statusMessage = "Checking…"
                    Task {
                        do {
                            if let release = try await appState.checkForUpdatesNow() {
                                statusMessage = "KresMusic \(release.version) is available"
                            } else {
                                statusMessage = "You have the latest version"
                            }
                        } catch {
                            statusMessage = "Could not reach GitHub. Try again later."
                        }
                        isChecking = false
                    }
                }
                .disabled(isChecking)
            }
        }
    }
}

// MARK: - Privacy

struct PrivacySettings: View {
    @Environment(AppState.self) private var appState
    let historyMessage: LocalizedStringKey?
    let onClearHistory: () -> Void

    private var keptHere: LocalizedStringKey {
        SystemDevice.isTouch ? "Kept only on this device, for Replay" : "Kept only on this Mac, for Replay"
    }

    var body: some View {
        @Bindable var state = appState

        SettingsGroup(footer: "Private Session pauses listening history and scrobbling on this Mac.") {
            SettingsToggle(
                "Private Session",
                icon: "eye.slash",
                help: "Pause listening history and scrobbling",
                isOn: $state.isPrivateSession
            )
            SettingsToggle(
                "Strict Private Session",
                icon: "hand.raised",
                help: "Block external lyrics lookups during Private Session",
                isOn: $state.hidesLyricsLookups
            )
        }

        SettingsGroup {
            SettingsRow("Listening History", subtitle: historyMessage, icon: "clock.arrow.circlepath") {
                Button("Clear…", role: .destructive, action: onClearHistory)
            }
        }
    }
}

// MARK: - Phone Remote

struct RemoteSettings: View {
    @Environment(AppState.self) private var appState
    /// A pairing code is offered only while its picture is scrolled into sight.
    @State private var isCodeInSight = false

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsToggle(
                "Remote Control",
                icon: "iphone",
                help: "Local server on port 26369",
                isOn: $state.remoteServerEnabled
            )
            if state.remoteServerEnabled {
                SettingsToggle(
                    "Allow Phones on My Wi-Fi",
                    icon: "wifi",
                    isOn: $state.remoteServerAllowLAN
                )
            }
        }

        if state.remoteServerEnabled {
            if state.remoteServerAllowLAN {
                connectGroup
            } else {
                SettingsGroup {
                    SettingsRow("Open the Remote on This Mac", subtitle: "\(state.remoteAddress)", icon: "link") {
                        Button("Copy Link") { Clipboard.copy(state.remoteAddress) }
                    }
                }
            }
        }

        if !state.pairedPhones.isEmpty {
            SettingsGroup("Paired Phones") {
                ForEach(state.pairedPhones) { phone in
                    SettingsRow("\(phone.name)", subtitle: "Paired \(phone.pairedAt.formatted(date: .abbreviated, time: .shortened))", icon: "iphone") {
                        Button("Remove", role: .destructive) { appState.removePhone(phone) }
                    }
                }
            }
        }

        if AppFeature.party.isAvailable() {
            SettingsGroup(
                "Party Mode",
                footer: "Guests scan a QR code on the same Wi-Fi to queue songs without controlling playback."
            ) {
                SettingsRow(
                    "Create or Join a Party",
                    icon: "party.popper.fill"
                ) {
                    Button("Open Party Mode") {
                        appState.navigate(to: .party)
                        AppWindow.show()
                    }
                    .buttonStyle(.rushProminent)
                }
            }
        }
    }

    private var connectGroup: some View {
        SettingsGroup("Connect a Phone") {
            HStack(spacing: 18) {
                Group {
                    if let link = appState.pairingLink {
                        QRCodeView(text: link)
                    } else {
                        Text("Connect this Mac to Wi-Fi first")
                            .font(.kres(12))
                            .foregroundStyle(.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan this with your phone's camera")
                        .font(.kres(14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Your phone must be on the same Wi-Fi. Each code works once and changes every 2 minutes.")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .onScrollVisibilityChange(threshold: 0.2) { isCodeInSight = $0 }
            .task(id: isCodeInSight) {
                if isCodeInSight { await appState.offerPairingCodes() }
            }

            SettingsRow("No camera? Use the PIN", subtitle: "Open \(appState.remoteAddress) on your phone", icon: "key") {
                HStack(spacing: 10) {
                    Text(verbatim: appState.remotePairingToken)
                        .font(.kres(15, weight: .bold, design: .monospaced))
                        .foregroundStyle(appState.accent)
                        .textSelection(.enabled)
                        .accessibilityLabel("Pairing PIN")
                        .accessibilityValue(appState.remotePairingToken)
                    Button("New PIN") { appState.regenerateRemoteToken() }
                }
            }
        }
    }
}

// MARK: - Connections

struct SpotifyConnectionGroup: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SettingsGroup(
            "Spotify",
            footer: "Loads your playlists and Liked Songs for import. Playback uses YouTube Music."
        ) {
            if appState.isSpotifyConnected {
                let title: LocalizedStringKey = if let name = appState.spotifyDisplayName, !name.isEmpty {
                    "Signed in as \(name)"
                } else {
                    "Spotify Connected"
                }
                SettingsRow(title, icon: "music.note.list") {
                    Button("Sign Out", role: .destructive) {
                        Task { await appState.signOutSpotify() }
                    }
                }
            } else {
                SettingsRow(
                    "Spotify Library",
                    subtitle: "Connect to browse playlists and Liked Songs",
                    icon: "music.note.list"
                ) {
                    Button("Connect Spotify") {
                        appState.showSpotifyLoginSheet = true
                    }
                    .buttonStyle(.rushProminent)
                }
            }
        }
    }
}

struct ConnectionSettings: View {
    @Environment(AppState.self) private var appState
    var showSpotify: Bool = true

    var body: some View {
        @Bindable var state = appState

        if showSpotify {
            SpotifyConnectionGroup()
        }

        if AppFeature.discord.isAvailable() {
            let resolvedId = DiscordAppConfig.resolvedApplicationId(userOverride: state.discordAppId)
            let statusSubtitle: LocalizedStringKey = if resolvedId == nil {
                "Application ID needed"
            } else if state.discordConnected {
                "Connected"
            } else {
                "Not detected"
            }
            SettingsGroup("Discord") {
                SettingsToggle("Show My Music on Discord", icon: "gamecontroller", help: "Share your currently playing track on Discord", isOn: $state.discordEnabled)
                if state.discordEnabled {
                    SettingsRow("Discord on This Mac", subtitle: statusSubtitle) {
                        Button("Check") { Task { await state.refreshDiscordStatus() } }
                    }
                    SettingsRow("Status Header", subtitle: "What appears after Listening to") {
                        Picker("", selection: $state.discordStatusDisplay) {
                            Text("KresMusic").tag(DiscordStatusDisplay.appName)
                            Text("Artist").tag(DiscordStatusDisplay.artist)
                            Text("Song Title").tag(DiscordStatusDisplay.songTitle)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    if DiscordAppConfig.hasBundledDefault {
                        DisclosureGroup("Custom Application ID (Optional)") {
                            SettingsField("Discord Application ID", text: $state.discordAppId, kind: .number)
                                .padding(.top, 6)
                        }
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.68))
                    } else {
                        SettingsField("Discord Application ID", text: $state.discordAppId, kind: .number)
                    }
                }
            }
        }

        SettingsGroup("ListenBrainz") {
            SettingsToggle("Send What I Play to ListenBrainz", icon: "ear", isOn: $state.listenBrainzEnabled)
            if state.listenBrainzEnabled {
                SettingsField("User Token", text: $state.listenBrainzToken, isSecret: true)
            }
        }

        LastFmSettings()
    }
}

private struct LastFmSettings: View {
    @Environment(AppState.self) private var appState
    @State private var username = ""
    @State private var password = ""
    @State private var status: Text?
    @State private var isSigningIn = false

    var body: some View {
        @Bindable var state = appState

        SettingsGroup("Last.fm") {
            SettingsToggle("Send What I Play to Last.fm", icon: "radio", isOn: $state.lastFmEnabled)
            if !state.lastFmSessionKey.isEmpty {
                SettingsRow("Signed in as \(state.lastFmUsername)") {
                    Button("Sign Out", role: .destructive) {
                        state.lastFmSessionKey = ""
                        state.lastFmUsername = ""
                    }
                }
            } else if state.lastFmEnabled {
                VStack(spacing: 10) {
                    FieldRow {
                        SettingsField("Last.fm API Key", text: $state.lastFmApiKey)
                        SettingsField("Last.fm Shared Secret", text: $state.lastFmApiSecret, isSecret: true)
                    }
                    FieldRow {
                        SettingsField("Username", text: $username)
                        SettingsField("Password", text: $password, isSecret: true)
                        Button("Sign In", action: signIn)
                            .buttonStyle(.rushProminent)
                            .disabled(!canSignIn)
                    }
                }
            }
            if let status {
                status
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }

        SubsonicSettingsGroup()
    }

    private var canSignIn: Bool {
        !isSigningIn && !password.isEmpty && [username, appState.lastFmApiKey, appState.lastFmApiSecret]
            .allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func signIn() {
        isSigningIn = true
        Task {
            defer { isSigningIn = false }
            do {
                let session = try await ScrobbleService.shared.signInLastFm(
                    username: username,
                    password: password,
                    apiKey: appState.lastFmApiKey,
                    secret: appState.lastFmApiSecret
                )
                appState.lastFmUsername = session.name
                appState.lastFmSessionKey = session.sessionKey
                password = ""
                status = nil
            } catch {
                status = Text(verbatim: error.localizedDescription)
            }
        }
    }
}

// MARK: - Network

struct NetworkSettings: View {
    @State private var core = RustCoreBridge.shared
    @State private var password = ""

    var body: some View {
        SettingsGroup(footer: "Applies to sign-in and playback traffic. HLS-only streams bypass the proxy.") {
            SettingsRow("Proxy", icon: "network") {
                Picker("Proxy", selection: $core.proxyProtocol) {
                    Text("Off").tag(FfiProxyProtocol.off)
                    Text(verbatim: "HTTP").tag(FfiProxyProtocol.http)
                    Text(verbatim: "SOCKS5").tag(FfiProxyProtocol.socks5)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }

            if core.proxyProtocol != .off {
                VStack(alignment: .leading, spacing: 10) {
                    FieldRow {
                        SettingsField("Host", text: $core.proxyHost, kind: .address)
                        SettingsField("Port", text: $core.proxyPort, kind: .number)
                            .frame(width: 96)
                    }
                    FieldRow {
                        SettingsField("Username (optional)", text: $core.proxyUsername)
                        SettingsField(core.proxyHasPassword ? "Password saved locally" : "Password (optional)", text: $password, isSecret: true)
                    }
                    Text("Songs that are only offered as HLS won't play through a proxy.")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }

            HStack(spacing: 8) {
                Button("Test Connection") { core.testProxy(passwordOverride: password.isEmpty ? nil : password) }
                    .disabled(core.isTestingProxy)
                if core.proxyHasPassword && core.proxyProtocol != .off {
                    Button("Clear Password", role: .destructive) {
                        password = ""
                        core.saveProxy(newPassword: nil, clearPassword: true)
                    }
                }
                Spacer()
                Button("Save") {
                    core.saveProxy(newPassword: password.isEmpty ? nil : password)
                    password = ""
                }
                .buttonStyle(.rushProminent)
            }
            .controlSize(.small)

            if !core.proxyTestStatus.isEmpty {
                HStack(spacing: 8) {
                    if core.isTestingProxy {
                        ProgressView().controlSize(.small)
                    } else if let worked = core.proxyTestOK {
                        Image(systemName: worked ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(worked ? .green : .orange)
                    }
                    Text(verbatim: core.proxyTestStatus)
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }
        }

        // A test of the old choice says nothing about the new one.
        .onChange(of: core.proxyProtocol) { core.proxyTestStatus = "" }

        if core.coreStatus.hasPrefix("Rust core init failed") {
            Text(verbatim: core.coreStatus)
                .font(.kres(11))
                .foregroundStyle(.white.opacity(0.62))
                .textSelection(.enabled)
                .padding(.horizontal, 14)
        }
    }
}
