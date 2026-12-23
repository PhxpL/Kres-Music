import AppKit
import CoreImage.CIFilterBuiltins
import KresCoreBindings
import RushCore
import SwiftUI

// MARK: - Account

struct AccountSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SettingsGroup {
            HStack(spacing: 12) {
                avatar(appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    if let account = appState.accountInfo {
                        Text(verbatim: account.name).font(.system(size: 14, weight: .semibold))
                        if let detail = account.email ?? account.handle {
                            Text(verbatim: detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62))
                        }
                    } else {
                        Text("Browsing as Guest").font(.system(size: 14, weight: .semibold))
                        Text("Sign in to sync your library and brand channels.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.62))
                    }
                }
                .foregroundStyle(.white)
                Spacer()
                if appState.isSignedIn {
                    Button("Add Account", action: signIn)
                    Button("Sign Out All", role: .destructive) { appState.signOutGoogle() }
                } else {
                    Button("Sign In with Google", action: signIn)
                        .buttonStyle(.rushProminent)
                }
            }
            .controlSize(.small)
        }

        if let account = appState.accountInfo, !account.channels.isEmpty {
            SettingsGroup("Channels") {
                ForEach(account.channels) { channel in
                    channelRow(channel, in: account)
                }
            }
        }

        SettingsGroup("Playlists") {
            SettingsRow("Import from Apple Music or Spotify", subtitle: "Paste a link and get the same songs as a YouTube Music playlist") {
                Button("Import…") {
                    appState.showImportSheet = true
                    MainWindow.show()
                }
            }
        }

        CookieSignIn()
    }

    private func signIn() {
        appState.showLoginSheet = true
        MainWindow.show()
    }

    private func channelRow(_ channel: YouTubeChannel, in account: YouTubeAccountInfo) -> some View {
        let isActive = account.activeChannelId == channel.id
        return Button {
            appState.switchChannel(channel, in: account)
        } label: {
            HStack(spacing: 10) {
                avatar(channel.avatarURL ?? account.avatarURL, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: channel.name).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                    Group {
                        if let handle = channel.handle {
                            Text(verbatim: handle)
                        } else {
                            Text(channel.isBrandAccount ? "Brand Channel" : "Personal Account")
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
                if isActive {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(appState.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private func avatar(_ url: URL?, size: CGFloat) -> some View {
        if let url {
            ArtworkImage(url: url, cornerRadius: size / 2, targetSize: size)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .rushHairlineBorder(Circle())
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.44))
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: size, height: size)
                .background(RushTheme.insetFill, in: Circle())
        }
    }
}

/// Signing in without the Google page, for people who already have the browser's cookie.
private struct CookieSignIn: View {
    @Environment(AppState.self) private var appState
    @State private var isExpanded = false
    @State private var cookie = ""
    @State private var authUser = "0"
    @State private var pageId = ""
    @State private var isBusy = false
    @State private var status: Text?
    @State private var failed = false

    var body: some View {
        SettingsGroup("Advanced") {
            SettingsRow("Sign In with a Cookie", subtitle: "Use the YouTube Music cookie from your browser instead of the Google page") {
                Button(isExpanded ? "Hide" : "Show") {
                    withAnimation(.easeInOut(duration: 0.18)) { isExpanded.toggle() }
                }
            }
            if isExpanded {
                VStack(spacing: 10) {
                    SettingsField("Cookie Header", text: $cookie, isSecret: true)
                    HStack(spacing: 10) {
                        SettingsField("AuthUser (default 0)", text: $authUser)
                            .frame(width: 160)
                        SettingsField("Brand Page ID (optional)", text: $pageId)
                        Button("Sign In", action: signIn)
                            .buttonStyle(.rushProminent)
                            .disabled(isBusy || cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            if appState.isSignedIn {
                SettingsRow("Liked Music", subtitle: "\(appState.likedTrackIds.count) songs") {
                    Button("Sync Now", action: sync)
                        .disabled(isBusy)
                }
            }
            if let status {
                status
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(failed ? RushTheme.destructive : .green)
            }
        }
    }

    private func sync() {
        run {
            let count = await appState.syncFavoritesNow()
            return Text("Synced \(count) favorite songs.")
        }
    }

    private func signIn() {
        run {
            let result = try await appState.signInWithDirectToken(cookie: cookie, authUser: authUser, pageId: pageId)
            cookie = ""
            return Text("Connected as \(result.accountName)")
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Text) {
        isBusy = true
        failed = false
        status = Text("Checking…")
        Task {
            do {
                status = try await work()
            } catch {
                failed = true
                status = Text(verbatim: error.localizedDescription)
            }
            isBusy = false
        }
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Environment(AppState.self) private var appState
    @State private var language = AppLanguage.chosen
    @State private var isChecking = false
    @State private var updateMessage: LocalizedStringKey?

    private static let languageAtLaunch = AppLanguage.chosen

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsRow(
                "Language",
                subtitle: language == Self.languageAtLaunch ? nil : "Quit and reopen KresMusic to use the new language."
            ) {
                Picker("Language", selection: $language) {
                    Text("Same as This Mac").tag(String?.none)
                    Divider()
                    ForEach(AppLanguage.choices, id: \.code) { choice in
                        Text(verbatim: choice.name).tag(String?.some(choice.code))
                    }
                }
                .controlSize(.regular)
                .tint(.white)
                .onChange(of: language) { AppLanguage.chosen = language }
            }
        }

        if AppFeature.songNotifications.isAvailable() || AppFeature.menuBarControls.isAvailable() {
            SettingsGroup {
                SettingsToggle(
                    "Song Notifications",
                    subtitle: "Show the cover and title when the song changes in the background",
                    isOn: $state.trackNotificationsEnabled
                )
                SettingsToggle(
                    "Menu Bar Controls",
                    subtitle: "Keep playback buttons in the menu bar",
                    isOn: $state.showMenuBarExtra
                )
            }
        }

        SettingsGroup("Updates") {
            SettingsToggle(
                "Tell Me About New Versions",
                subtitle: "Asks GitHub once a day. Nothing about you is sent, and nothing installs by itself.",
                isOn: $state.checksForUpdates
            )
            SettingsRow("Version \(AppState.version + " Beta")", subtitle: updateMessage) {
                Button("Check Now", action: checkForUpdates)
                    .disabled(isChecking)
            }
        }
    }

    private func checkForUpdates() {
        isChecking = true
        updateMessage = "Checking…"
        Task {
            do {
                if let release = try await appState.checkForUpdatesNow() {
                    updateMessage = "KresMusic \(release.version) is available"
                    NSWorkspace.shared.open(release.page)
                } else {
                    updateMessage = "You have the latest version"
                }
            } catch {
                updateMessage = "Could not reach GitHub. Try again later."
            }
            isChecking = false
        }
    }
}

// MARK: - Appearance

struct AppearanceSettings: View {
    @Environment(AppState.self) private var appState

    private static let strengths: [(name: LocalizedStringKey, value: Double)] = [("Low", 0.15), ("Medium", 0.48), ("High", 0.88)]

    var body: some View {
        @Bindable var state = appState

        SettingsGroup("Glass") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsSlider(
                    title: "Glass Strength",
                    value: Text(verbatim: percent(state.glassTintLevel)),
                    position: $state.glassTintLevel,
                    range: 0...1
                )
                HStack(spacing: 8) {
                    ForEach(Self.strengths, id: \.value) { strength in
                        Button(strength.name) {
                            withAnimation(.easeInOut(duration: 0.2)) { state.glassTintLevel = strength.value }
                            RushHaptics.alignment()
                        }
                        .buttonStyle(.rush(isSelected: abs(state.glassTintLevel - strength.value) < 0.08))
                    }
                    Spacer()
                    if abs(state.glassTintLevel - RustGlassMaterial.defaultGlassTint) > 0.02 {
                        Button("Reset") { state.glassTintLevel = RustGlassMaterial.defaultGlassTint }
                    }
                }
                .controlSize(.small)
            }
        }

        SettingsGroup(AppFeature.seeThroughWindow.isAvailable() ? "Window" : nil) {
            if AppFeature.seeThroughWindow.isAvailable() {
                SettingsToggle(
                    "See-Through Window",
                    subtitle: "Let your desktop show softly through the background",
                    isOn: $state.translucentWindowEnabled
                )
                if state.translucentWindowEnabled {
                    SettingsSlider(
                        title: "Transparency",
                        value: Text(verbatim: percent(state.backdropTransparency)),
                        position: Binding {
                            state.backdropTransparency
                        } set: { new in
                            RushHaptics.fireIfCrossedDetent(from: state.backdropTransparency, to: new, detents: [0.42, 0.50])
                            state.backdropTransparency = new
                        },
                        range: 0.15...0.85
                    )
                }
            }
            SettingsToggle(
                "Follow the Song's Color",
                subtitle: "Color the background, buttons and switches from the album cover",
                isOn: $state.songReactiveBackdropEnabled
            )
        }

        SettingsGroup("Accessibility") {
            SettingsToggle("Reduce Transparency", subtitle: "Use solid backgrounds instead of glass", isOn: $state.reduceTransparencyOverride)
            SettingsToggle("Reduce Motion", subtitle: "Use simple fades instead of springs", isOn: $state.reduceMotionOverride)
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

// MARK: - Playback

struct PlaybackSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var engine = appState.engine

        SettingsGroup {
            SettingsRow("Streaming Quality") {
                Picker("Streaming Quality", selection: $engine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { quality in
                        Text(verbatim: quality.label).tag(quality)
                    }
                }
                .controlSize(.regular)
                .tint(.white)
            }
            SettingsSlider(
                title: "Crossfade",
                value: engine.crossfadeSeconds < 1 ? Text("Gapless") : Text("\(Int(engine.crossfadeSeconds)) s"),
                position: $engine.crossfadeSeconds,
                range: 0...12,
                step: 1
            )
            SettingsToggle("Even Out Volume", subtitle: "Play every song at about the same loudness", isOn: $engine.loudnessNormalization)
        }

        SettingsGroup {
            SettingsRow("Audio Labs", subtitle: "Equalizer, bass, spatial sound, speed and sleep timer") {
                Button("Open…") {
                    appState.showAudioLabsSheet = true
                    MainWindow.show()
                }
            }
        }
    }
}

// MARK: - Lyrics

struct LyricsSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsSlider(
                title: "Lyrics Timing",
                value: Text(verbatim: String(format: "%+.1f s", state.defaultLyricsOffsetSeconds)),
                position: $state.defaultLyricsOffsetSeconds,
                range: -5...5,
                step: 0.2
            ) {
                if abs(state.defaultLyricsOffsetSeconds) >= 0.05 {
                    Button("Reset") {
                        state.defaultLyricsOffsetSeconds = 0
                        state.lyricsOffsetSeconds = 0
                    }
                }
            }
            SettingsRow("Where Lyrics Come From", subtitle: "BetterLyrics, lrc.red, LRCLIB, then YouTube Music") {
                if let document = state.currentLyrics {
                    Text(verbatim: document.source.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.accent)
                }
            }
        }

        if AppFeature.desktopLyrics.isAvailable() {
            SettingsGroup {
                SettingsToggle("Desktop Lyrics", subtitle: "Float the current line over your other windows", isOn: $state.isDesktopLyricsVisible)
                if state.isDesktopLyricsVisible {
                    SettingsToggle(
                        "Let Clicks Through",
                        subtitle: "Clicks reach the window underneath. Turn this off to move the lyrics.",
                        isOn: $state.desktopLyricsIgnoreClicks
                    )
                }
            }
        }
    }
}

// MARK: - Privacy

struct PrivacySettings: View {
    @Environment(AppState.self) private var appState
    @State private var isConfirming = false
    @State private var historyMessage: LocalizedStringKey?

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsToggle(
                "Private Session",
                subtitle: "Pause your listening history, Discord, Last.fm and ListenBrainz",
                isOn: $state.isPrivateSession
            )
            SettingsToggle(
                "Strict Private Session",
                subtitle: "Also stop asking lyrics sites about your songs. Lyrics then come from YouTube Music only, without timing.",
                isOn: $state.hidesLyricsLookups
            )
        }

        SettingsGroup {
            SettingsRow("Listening History", subtitle: historyMessage ?? "Kept only on this Mac, for Replay") {
                Button("Clear…", role: .destructive) { isConfirming = true }
            }
            .confirmationDialog("Clear your listening history?", isPresented: $isConfirming) {
                Button("Clear History", role: .destructive) {
                    Task {
                        historyMessage = await appState.clearListeningHistory() ? "History cleared" : "The history could not be cleared"
                    }
                }
            } message: {
                Text("Replay starts again from zero. This cannot be undone.")
            }
        }
    }
}

// MARK: - Shortcuts

struct ShortcutSettings: View {
    var body: some View {
        SettingsGroup("These work in every app") {
            ForEach(GlobalShortcutAction.allCases) { action in
                SettingsRow(action.label) {
                    ShortcutRecorderButton(action: action)
                }
            }
        }
    }
}

// MARK: - Phone Remote

struct RemoteSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsToggle(
                "Remote Control",
                subtitle: "For Stream Deck, Raycast and the web remote. Uses port 26369.",
                isOn: $state.remoteServerEnabled
            )
            if state.remoteServerEnabled {
                SettingsToggle(
                    "Allow Phones on My Wi-Fi",
                    subtitle: "Only phones you pair can connect",
                    isOn: $state.remoteServerAllowLAN
                )
            }
        }

        if state.remoteServerEnabled {
            if state.remoteServerAllowLAN {
                connectGroup
            } else {
                SettingsGroup {
                    SettingsRow("Open the Remote on This Mac", subtitle: "\(state.remoteAddress)") {
                        Button("Copy Link") { copy(state.remoteAddress) }
                    }
                }
            }
        }

        if !state.pairedPhones.isEmpty {
            SettingsGroup("Paired Phones") {
                ForEach(state.pairedPhones) { phone in
                    SettingsRow("\(phone.name)", subtitle: "Paired \(phone.pairedAt.formatted(date: .abbreviated, time: .shortened))") {
                        Button("Remove", role: .destructive) { appState.removePhone(phone) }
                    }
                }
            }
        }
    }

    private var connectGroup: some View {
        SettingsGroup("Connect a Phone") {
            HStack(spacing: 18) {
                Group {
                    if let link = appState.pairingLink {
                        RemoteQRCodeView(text: link)
                    } else {
                        Text("Connect this Mac to Wi-Fi first")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan this with your phone's camera")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Your phone must be on the same Wi-Fi. Each code works once and changes every 2 minutes.")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .task { await appState.offerPairingCodes() }

            SettingsRow("No camera? Use the PIN", subtitle: "Open \(appState.remoteAddress) on your phone") {
                HStack(spacing: 10) {
                    Text(verbatim: appState.remotePairingToken)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(appState.accent)
                        .textSelection(.enabled)
                        .accessibilityLabel("Pairing PIN")
                        .accessibilityValue(appState.remotePairingToken)
                    Button("New PIN") { appState.regenerateRemoteToken() }
                }
            }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// Keeps the picture and shares one CIContext, so typing in Settings never redraws the code.
private struct RemoteQRCodeView: View {
    let text: String
    @State private var image: NSImage?

    private static let context = CIContext()

    var body: some View {
        // The card is there before the picture is: without a view, the task below would never start.
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white)
            if let image {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .padding(8)
            }
        }
        .frame(width: 128, height: 128)
        .accessibilityHidden(true)
        .task(id: text) { image = Self.code(for: text) }
    }

    private static func code(for text: String) -> NSImage? {
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 6, y: 6)),
              let pixels = context.createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: pixels, size: NSSize(width: 112, height: 112))
    }
}

// MARK: - Connections

struct ConnectionSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        if AppFeature.discord.isAvailable() {
            SettingsGroup("Discord") {
                SettingsToggle("Show My Music on Discord", subtitle: "Friends see the song you are playing", isOn: $state.discordEnabled)
                if state.discordEnabled {
                    SettingsRow("Discord on This Mac", subtitle: state.discordConnected ? "Connected" : "Not detected") {
                        Button("Check") { Task { await state.refreshDiscordStatus() } }
                    }
                    SettingsField("Discord Application ID", text: $state.discordAppId)
                }
            }
        }

        SettingsGroup("ListenBrainz") {
            SettingsToggle("Send What I Play to ListenBrainz", isOn: $state.listenBrainzEnabled)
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
            SettingsToggle("Send What I Play to Last.fm", isOn: $state.lastFmEnabled)
            if !state.lastFmSessionKey.isEmpty {
                SettingsRow("Signed in as \(state.lastFmUsername)") {
                    Button("Sign Out", role: .destructive) {
                        state.lastFmSessionKey = ""
                        state.lastFmUsername = ""
                    }
                }
            } else if state.lastFmEnabled {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        SettingsField("Last.fm API Key", text: $state.lastFmApiKey)
                        SettingsField("Last.fm Shared Secret", text: $state.lastFmApiSecret, isSecret: true)
                    }
                    HStack(spacing: 10) {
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
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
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
        SettingsGroup {
            SettingsRow("Proxy", subtitle: "Applies to the app's own traffic, including sign-in and playback") {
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
                    HStack(spacing: 10) {
                        SettingsField("Host", text: $core.proxyHost)
                        SettingsField("Port", text: $core.proxyPort)
                            .frame(width: 96)
                    }
                    HStack(spacing: 10) {
                        SettingsField("Username (optional)", text: $core.proxyUsername)
                        SettingsField(core.proxyHasPassword ? "Password saved in Keychain" : "Password (optional)", text: $password, isSecret: true)
                    }
                    Text("Songs that are only offered as HLS won't play through a proxy.")
                        .font(.system(size: 12))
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
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }
        }

        Text(verbatim: core.coreStatus)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.5))
            .textSelection(.enabled)
            .padding(.horizontal, 14)
    }
}
