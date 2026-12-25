import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case account, general, appearance, playback, lyrics, lockScreen, privacy, shortcuts, remote, connections, network, pro

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .account: "Account"
        case .general: "General"
        case .appearance: "Appearance"
        case .playback: "Playback"
        case .lyrics: "Lyrics"
        case .lockScreen: "Lock Screen"
        case .privacy: "Privacy"
        case .shortcuts: "Shortcuts"
        case .remote: "Phone Remote"
        case .connections: "Connections"
        case .network: "Network"
        case .pro: "KresMusic Pro"
        }
    }

    var symbol: String {
        switch self {
        case .account: "person.crop.circle"
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .playback: "play.circle"
        case .lyrics: "quote.bubble"
        case .lockScreen: "lock.display"
        case .privacy: "hand.raised"
        case .shortcuts: "keyboard"
        case .remote: "iphone"
        case .connections: "link"
        case .network: "network"
        case .pro: "sparkles"
        }
    }

    /// The extras a guest cannot turn on. Playing, looks, privacy, the network and buying Pro stay open.
    var needsSignIn: Bool {
        switch self {
        case .lockScreen, .remote, .connections: true
        default: false
        }
    }

    /// A page with something already on stays open, so it can always be turned off.
    func isLocked(signedIn: Bool, inUse: Bool) -> Bool {
        needsSignIn && !signedIn && !inUse
    }

    /// What is on the page, as it is shown, so the search works in every language.
    private func contents(on platform: AppPlatform) -> [LocalizedStringResource] {
        func only(_ feature: AppFeature, _ names: [LocalizedStringResource]) -> [LocalizedStringResource] {
            feature.isAvailable(on: platform) ? names : []
        }
        return switch self {
        case .account: ["Import from Apple Music or Spotify", "Channels", "Sign In with Google", "Sign In with a Cookie"]
        case .general:
            ["Language", "Tell Me About New Versions"]
                + only(.songNotifications, ["Song Notifications"]) + only(.menuBarControls, ["Menu Bar Controls"])
        case .appearance:
            ["Glass Strength", "Follow the Song's Color", "Reduce Transparency", "Reduce Motion"]
                + only(.seeThroughWindow, ["See-Through Window"]) + only(.visualizer, ["Visualizer", "Turntable"]) + only(.desktopPet, ["Desktop Pet"])
        case .playback: ["Streaming Quality", "Crossfade", "Even Out Volume", "Audio Labs"] + only(.trackpadBass, ["Feel the Bass"])
        case .lyrics: ["Lyrics Timing", "Translate Lyrics Into", "Translate Without Google"] + only(.desktopLyrics, ["Desktop Lyrics", "Let Clicks Through"])
        case .lockScreen: only(.lockScreen, ["Music Wallpaper", "Playback Buttons", "Keep the Screen On", "Clock", "Visualizer"])
        case .privacy: ["Private Session", "Strict Private Session", "Listening History"]
        case .shortcuts: ["Play/Pause", "Next Song", "Volume Up"]
        case .remote: ["Remote Control", "Allow Phones on My Wi-Fi", "Pairing PIN"]
        case .connections: ["ListenBrainz", "Last.fm"] + only(.discord, ["Show My Music on Discord"])
        case .network: ["Proxy"]
        case .pro: ["Desktop Pet", "Turntable", "Karaoke Scores", "Artist Cards", "Time Machine"]
        }
    }

    /// Other words people try, in English only.
    private var keywords: [String] {
        switch self {
        case .account: ["youtube", "brand", "liked", "sign out", "token", "playlist"]
        case .general: ["update", "translation"]
        case .appearance: ["theme", "background", "accessibility"]
        case .playback: ["audio", "bitrate", "gapless", "loudness", "equalizer", "eq", "speed", "headphones", "haptic"]
        case .lyrics: ["offset", "source", "karaoke", "romaji", "pinyin", "pronunciation"]
        case .lockScreen: ["live wallpaper", "background", "unlock", "clock"]
        case .privacy: ["clear", "replay"]
        case .shortcuts: ["hotkey"]
        case .remote: ["websocket", "qr", "stream deck", "raycast", "lan"]
        case .connections: ["scrobble", "rich presence", "integrations"]
        case .network: ["http", "socks5"]
        case .pro: ["buy", "license", "key", "premium"]
        }
    }

    static func available(on platform: AppPlatform = .current) -> [SettingsPage] {
        allCases.filter { page in
            switch page {
            case .lockScreen: AppFeature.lockScreen.isAvailable(on: platform)
            case .shortcuts: AppFeature.globalShortcuts.isAvailable(on: platform)
            case .remote: AppFeature.phoneRemote.isAvailable(on: platform)
            case .pro: AppFeature.pro.isAvailable(on: platform)
            default: true
            }
        }
    }

    func matches(_ query: String, on platform: AppPlatform = .current) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return ([title] + contents(on: platform)).contains { String(localized: $0).localizedStandardContains(query) }
            || keywords.contains { $0.localizedStandardContains(query) }
    }
}

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @SceneStorage("settings.page") private var page = SettingsPage.account
    @State private var query = ""
    @State private var isImportShown = false
    @State private var isAudioLabsShown = false
    @State private var isConfirmingClearHistory = false
    @State private var historyMessage: LocalizedStringKey?
    @FocusState private var isSidebarFocused: Bool
    /// On a phone the page list shows only its icons, as the main sidebar does.
    @State private var isNarrow = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var pages: [SettingsPage] { SettingsPage.available().filter { $0.matches(query) } }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .padding(10)
            VStack(spacing: 0) {
                // A sheet on a touch screen has no window button to close it with.
                if SystemDevice.isTouch {
                    Button("Done") { dismiss() }
                        .fingerSized()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 24)
                        .padding(.top, 20)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(page.title)
                            .font(RushTheme.pageTitle(24))
                            .foregroundStyle(.white)
                            .padding(.leading, 14)
                            .accessibilityAddTraits(.isHeader)
                        if page.isLocked(signedIn: appState.isSignedIn, inUse: isPageInUse) {
                            SignInNotice()
                            VStack(alignment: .leading, spacing: 20) { content }
                                .disabled(true)
                                .opacity(0.45)
                        } else {
                            content
                        }
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 24)
                    .padding(.top, SystemDevice.isTouch ? 8 : 20)
                    .padding(.bottom, 24)
                }
                // A number pad has no key that closes it.
                .scrollDismissesKeyboard(.immediately)
                .id(page)
            }
        }
        .buttonStyle(.rush)
        .tint(appState.accent)
        .onGeometryChange(for: Bool.self) { $0.size.width < 600 } action: { narrow in
            isNarrow = narrow
            // The search field goes away, so what it hid must come back.
            if narrow { query = "" }
        }
        .sheetSize(width: 780, height: 600)
        .background { SongReactiveTranslucentBackdrop().ignoresSafeArea() }
        .defaultFocus($isSidebarFocused, true)
        .onChange(of: query) {
            if !pages.contains(page), let first = pages.first { page = first }
        }
        // Presented from the Settings root, outside the ScrollView and SettingsGroup,
        // so both the sheet and the alert work reliably across iPhone, iPad, and Mac.
        .sheet(isPresented: $isImportShown) {
            AlbumImportSheet()
                .environment(appState)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .sheet(isPresented: $isAudioLabsShown) {
            AudioLabsSheet()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .alert("Clear your listening history?", isPresented: $isConfirmingClearHistory) {
            Button("Clear History", role: .destructive) {
                Task {
                    historyMessage = await appState.clearListeningHistory() ? "History cleared" : "The history could not be cleared"
                }
            }
        } message: {
            Text("Replay starts again from zero. This cannot be undone.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !isNarrow { searchField }

            VStack(spacing: 2) {
                ForEach(pages) { item in
                    sidebarRow(item)
                }
            }
            .focusable()
            .focused($isSidebarFocused)
            .focusEffectDisabled()
            .arrowKeyMoves(move)

            if pages.isEmpty {
                Text("No Results")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(isNarrow ? 6 : 10)
        .frame(width: isNarrow ? 52 : 204)
        .rustGlassMaterial(
            .regular,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous),
            tint: appState.followsSongColor ? appState.palette.subtleGlassTint : nil,
            reduceTransparency: reduceTransparency,
            castsShadow: false
        )
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.62))
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .font(.kres(13))
                .foregroundStyle(.white)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.62))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                        .fingerSized()
                }
                .buttonStyle(.plain)
                .iconHelp("Clear Search")
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 32)
        .background(.white.opacity(0.10), in: Capsule())
    }

    private func sidebarRow(_ item: SettingsPage) -> some View {
        let isSelected = item == page
        return Button {
            page = item
            isSidebarFocused = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                if !isNarrow {
                    Text(item.title)
                        .font(.kres(13, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .foregroundStyle(isSelected ? appState.onAccent : .white.opacity(0.86))
            .padding(.horizontal, 10)
            .frame(height: isNarrow ? (SystemDevice.isTouch ? TouchDesign.fingerSize : 40) : 32)
            .background(isSelected ? appState.accentFill : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func move(by step: Int) {
        guard let index = pages.firstIndex(of: page), pages.indices.contains(index + step) else { return }
        page = pages[index + step]
    }

    private var isPageInUse: Bool {
        switch page {
        case .lockScreen: appState.lockScreenWallpaper
        case .remote: appState.remoteServerEnabled
        case .connections:
            appState.listenBrainzEnabled || appState.lastFmEnabled
                || (appState.discordEnabled && AppFeature.discord.isAvailable())
        default: false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .account: AccountSettings(onImport: { isImportShown = true })
        case .general: GeneralSettings()
        case .appearance: AppearanceSettings()
        case .playback: PlaybackSettings(onOpenAudioLabs: { isAudioLabsShown = true })
        case .lyrics: LyricsSettings()
        case .lockScreen: LockScreenSettings()
        case .privacy: PrivacySettings(historyMessage: historyMessage, onClearHistory: { isConfirmingClearHistory = true })
        case .shortcuts: ShortcutSettings()
        case .remote: RemoteSettings()
        case .connections: ConnectionSettings()
        case .network: NetworkSettings()
        case .pro: ProPage()
        }
    }
}
