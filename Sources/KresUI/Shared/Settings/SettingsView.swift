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

    /// The section being read: the last one whose heading has reached the top of the scroll.
    static func current(in shown: [SettingsPage], passed: Set<SettingsPage>) -> SettingsPage? {
        shown.last(where: passed.contains) ?? shown.first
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
    /// The section to scroll to, until the scroll has been asked.
    @State private var jump: SettingsPage?
    /// The sections whose heading is at the top or above it.
    @State private var passed: Set<SettingsPage> = []
    /// False until the scroll is back where it was left, so opening does not forget the place.
    @State private var isPlaced = false
    @State private var viewportHeight: CGFloat = 0
    /// On a phone the page list shows only its icons, as the main sidebar does.
    @State private var isNarrow = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var visiblePages: [SettingsPage] {
        SettingsPage.available().filter { !$0.isLocked(signedIn: appState.isSignedIn, inUse: isInUse($0)) }
    }
    private var pages: [SettingsPage] { visiblePages.filter { $0.matches(query) } }
    /// A search with no results leaves everything where it is.
    private var shown: [SettingsPage] { pages.isEmpty ? visiblePages : pages }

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
                sections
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
            jump = page
        }
        .onChange(of: appState.isSignedIn) {
            if !visiblePages.contains(page), let first = visiblePages.first { page = first }
            passed = passed.filter(visiblePages.contains)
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

    /// Every page one after another; the sidebar jumps between them and follows the scroll.
    private var sections: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    ForEach(shown) { item in
                        section(item)
                            // Room below the last one, so its heading can reach the top too.
                            .frame(minHeight: item == shown.last ? max(0, viewportHeight - 44) : nil, alignment: .top)
                            .id(item)
                            .onGeometryChange(for: Bool.self) {
                                $0.frame(in: .scrollView).minY <= 60
                            } action: { isPassed in
                                if isPassed { passed.insert(item) } else { passed.remove(item) }
                            }
                    }
                }
                .padding(.leading, 14)
                .padding(.trailing, 24)
                .padding(.top, SystemDevice.isTouch ? 8 : 20)
                .padding(.bottom, 24)
            }
            // A number pad has no key that closes it.
            .scrollDismissesKeyboard(.immediately)
            .scrollEdgeEffectHidden(true, for: .top)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            .onChange(of: jump) {
                guard let target = jump else { return }
                proxy.scrollTo(target, anchor: .top)
                jump = nil
            }
            .onChange(of: passed) {
                if isPlaced, let current = SettingsPage.current(in: shown, passed: passed) { page = current }
            }
            .task {
                if !visiblePages.contains(page), let first = visiblePages.first { page = first }
                // The sections need one layout before the scroll can find them.
                await Task.yield()
                proxy.scrollTo(page, anchor: .top)
                await Task.yield()
                isPlaced = true
            }
        }
    }

    private func section(_ item: SettingsPage) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(item.title)
                .font(RushTheme.pageTitle(24))
                .foregroundStyle(.white)
                .padding(.leading, 14)
                .accessibilityAddTraits(.isHeader)
            if item.isLocked(signedIn: appState.isSignedIn, inUse: isInUse(item)) {
                SignInNotice()
                VStack(alignment: .leading, spacing: 20) { content(of: item) }
                    .disabled(true)
                    .opacity(0.45)
            } else {
                content(of: item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func show(_ item: SettingsPage) {
        page = item
        jump = item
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
            show(item)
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
        show(pages[index + step])
    }

    private func isInUse(_ item: SettingsPage) -> Bool {
        switch item {
        case .lockScreen: appState.lockScreenWallpaper
        case .remote: appState.remoteServerEnabled
        case .connections:
            appState.listenBrainzEnabled || appState.lastFmEnabled
                || (appState.discordEnabled && AppFeature.discord.isAvailable())
        default: false
        }
    }

    @ViewBuilder
    private func content(of item: SettingsPage) -> some View {
        switch item {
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
