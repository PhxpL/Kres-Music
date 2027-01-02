import SwiftUI

enum SettingsCategory: String, CaseIterable, Identifiable {
    case updates, about, listening, connected, system

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .updates: "Software Update"
        case .about: "Guide & Support"
        case .listening: "Audio & Display"
        case .connected: "Connections & Controls"
        case .system: "System & Power"
        }
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case update, account, general, appearance, playback, lyrics, notch, quickSearch, miniPlayer, desktopPet
    case lockScreen, privacy, shortcuts, remote, connections, network, support, howToUse

    static let sidebarOrder: [SettingsPage] = [
        .update,
        .account,
        .support, .howToUse,
        .playback, .appearance, .lyrics, .notch, .quickSearch, .miniPlayer, .desktopPet, .lockScreen,
        .connections, .remote, .shortcuts,
        .general, .privacy, .network
    ]

    var id: String { rawValue }

    var category: SettingsCategory {
        switch self {
        case .update: .updates
        case .playback, .appearance, .lyrics, .notch, .quickSearch, .miniPlayer, .desktopPet, .lockScreen: .listening
        case .connections, .remote, .shortcuts: .connected
        case .general, .privacy, .network: .system
        case .support, .howToUse, .account: .about
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .update: "New version available"
        case .account: "Account, channels, import"
        case .general: "Language, backup, updates"
        case .appearance: "Glass, colors, visuals"
        case .playback: "Quality, speed, audio"
        case .lyrics: "Timing & translation"
        case .notch: "Dynamic Island player"
        case .quickSearch: "Spotlight & song recognition"
        case .miniPlayer: "Floating player & trackpad"
        case .desktopPet: "Companion pet"
        case .lockScreen: "Music wallpaper"
        case .privacy: "Private session & history"
        case .shortcuts: "Global hotkeys"
        case .remote: "Phone & party control"
        case .connections: "Discord, scrobble, server"
        case .network: "Proxy"
        case .support: "Free MIT open source"
        case .howToUse: "Interactive guides"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .update: "Update Available"
        case .account: "Account"
        case .general: "General"
        case .appearance: "Appearance"
        case .playback: "Playback"
        case .lyrics: "Lyrics"
        case .notch: "Notch Player"
        case .quickSearch: "Quick Search"
        case .miniPlayer: "Mini Player"
        case .desktopPet: "Desktop Pet"
        case .lockScreen: "Lock Screen"
        case .privacy: "Privacy"
        case .shortcuts: "Shortcuts"
        case .remote: "Phone Remote"
        case .connections: "Connections"
        case .network: "Network"
        case .support: "Support KresMusic"
        case .howToUse: "How to Use"
        }
    }

    var symbol: String {
        switch self {
        case .update: "arrow.down.circle.fill"
        case .account: "person.crop.circle"
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .playback: "play.circle"
        case .lyrics: "quote.bubble"
        case .notch: "macbook"
        case .quickSearch: "sparkle.magnifyingglass"
        case .miniPlayer: "pip"
        case .desktopPet: "pawprint"
        case .lockScreen: "lock.display"
        case .privacy: "hand.raised"
        case .shortcuts: "keyboard"
        case .remote: "iphone"
        case .connections: "link"
        case .network: "network"
        case .support: "heart.fill"
        case .howToUse: "sparkles.rectangle.stack"
        }
    }

    /// The extras a guest cannot turn on. Playing, looks, privacy, the network and support stay open.
    var needsSignIn: Bool {
        switch self {
        case .remote, .connections: true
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
        case .update: ["Update Available", "Download Update", "Tell Me About New Versions"]
        case .account: ["Import from Apple Music or Spotify", "Channels", "Sign In with Google", "Sign In with a Cookie"]
        case .general:
            ["Language", "Battery Saver", "Data Saver", "Low Power Mode", "Hotspot",
             "Home & Content", "Hide Category Chips", "Hide Top Picks for You", "Hide Recents",
             "Hide Find Your Mood", "Hide Videos from Home",
             "Keep Screen Awake in Now Playing", "Show Stats for Nerds", "Show Queue History", "Filter Non-Music Local Audio",
             "Export Settings", "Import Settings", "Setup Assistant", "Tell Me About New Versions",
             "Reset Settings", "Reset All App Data"]
                + only(.songNotifications, ["Song Notifications"]) + only(.menuBarControls, ["Menu Bar Controls"])
        case .notch: only(.miniPlayer, ["Notch Player", "Dynamic Island", "Corner Roundness", "Lyrics"])
        case .quickSearch:
            only(.miniPlayer, ["Quick Search", "Spotlight", "Song Recognition", "Apple Shortcuts", "Recognize Music", "Shortcut"])
        case .miniPlayer:
            only(.miniPlayer, ["Mini Player", "Always Keep Above"]) + only(.trackpadBass, ["Feel the Bass", "Trackpad"])
        case .desktopPet: only(.desktopPet, ["Desktop Pet", "Pet Size", "Song Name Bubble"])
        case .appearance:
            ["Player Layout", "Classic", "Centered", "Art Transition", "Show Best Part",
             "Hide Volume Bar", "Hide Lyrics Preview", "Blur Unfocused Lyrics",
             "Station Live Video Background",
             "Glass Strength", "Follow the Song's Color", "Reduce Transparency", "Reduce Motion", "Explicit Badges"]
                + only(.seeThroughWindow, ["Window Material", "Solid", "Chrome Glass", "Full Window", "Smart Auto Material", "Transparency"]) + only(.visualizer, ["Visualizer", "Turntable"])
        case .playback:
            ["Streaming Quality", "Crossfade", "Dolby Atmos", "Even Out Volume", "Skip Silence",
             "Fade Out Before Pausing", "Don't Repeat in Session", "AutoPlay", "Mix Album Tracks",
             "Playback Speed", "Skip Step", "Time Display", "Audio Labs"]
        case .lyrics:
            ["Lyrics Timing", "Translate Lyrics Into", "Translate Without Google", "Blur Unfocused Lyrics"]
        case .lockScreen:
            only(.lockScreen, [
                "Music Wallpaper", "Playback Buttons", "Keep the Screen On",
                "Clock", "Visualizer", "Lock Screen Lyrics", "Dim Background"
            ])
        case .privacy: ["Private Session", "Strict Private Session", "Listening History"]
        case .shortcuts: ["Enable Global Shortcuts", "Play/Pause", "Next Song", "Volume Up", "Quick Search", "Notch Player", "Recognize Song"]
        case .remote: ["Remote Control", "Allow Phones on My Wi-Fi", "Pairing PIN", "Party Mode"]
        case .connections: ["Spotify", "Connect Spotify", "ListenBrainz", "Last.fm", "Subsonic", "Navidrome"] + only(.discord, ["Show My Music on Discord"])
        case .network: ["Proxy"]
        case .support: ["Desktop Pet", "Turntable", "Karaoke & Key Change", "Artist Cards", "Time Machine", "Star on GitHub"]
        case .howToUse:
            ["Sign In & Import", "Shortcuts", "Party Mode & QR", "Smart TV & Apple TV", "Karaoke Studio", "Dolby Atmos",
             "AutoEq & Feel the Bass", "Lyrics & Translation", "Turntable & Desktop Pet", "Lock Screen & Replay",
             "Phone Remote", "Discord & Backup"]
        }
    }

    /// Other words people try, in English only.
    private var keywords: [String] {
        switch self {
        case .update: ["update", "upgrade", "release", "new version", "github", "download"]
        case .account: ["youtube", "brand", "liked", "sign out", "token", "playlist"]
        case .general:
            ["update", "translation", "backup", "restore", "export", "import", "json", "stats",
             "queue", "history", "local", "awake", "setup", "onboarding",
             "battery", "power", "saver", "data", "hotspot", "metered", "cellular", "internet",
             "home", "recents", "top picks", "mood", "chips", "videos", "reset", "factory", "wipe"]
        case .notch: ["notch", "dynamic island", "camera", "pill", "menu bar"]
        case .quickSearch: ["spotlight", "quick search", "shazam", "recognize", "shortcuts", "listen", "shortcut"]
        case .miniPlayer: ["mini player", "floating", "pip", "trackpad", "haptic", "bass"]
        case .desktopPet: ["pet", "companion", "bubble", "cat", "dog"]
        case .appearance: ["theme", "background", "accessibility", "explicit", "glass", "visualizer", "turntable", "player layout", "classic", "centered", "art transition", "best part", "volume bar", "lyrics preview", "blur", "station", "ambient", "video"]
        case .playback:
            ["audio", "bitrate", "gapless", "loudness", "silence", "atmos", "spatial", "fade", "repeat",
             "equalizer", "eq", "speed", "headphones", "end time", "remaining", "autoplay", "skip", "mix", "album"]
        case .lyrics:
            ["offset", "source", "karaoke", "romaji", "pinyin", "pronunciation", "translate",
             "wallpaper", "blur", "unfocused", "preview"]
        case .lockScreen: ["live wallpaper", "background", "unlock", "clock", "dim", "lyrics"]
        case .privacy: ["clear", "replay"]
        case .shortcuts: ["hotkey", "disable"]
        case .remote: ["websocket", "qr", "stream deck", "raycast", "lan", "party", "join", "create"]
        case .connections: ["spotify", "scrobble", "rich presence", "integrations", "subsonic", "navidrome", "server", "self-hosted"]
        case .network: ["http", "socks5"]
        case .support: ["donate", "sponsor", "support", "open source", "mit", "github", "free"]
        case .howToUse: ["how to", "guide", "tutorial", "help", "manual", "infographic", "learn", "tv", "karaoke", "party"]
        }
    }

    /// Sidebar groups excluding `.account`, which is rendered as the top profile card.
    static func sidebarSections(for matchingPages: [SettingsPage]) -> [(category: SettingsCategory, items: [SettingsPage])] {
        SettingsCategory.allCases.compactMap { category in
            let items = sidebarOrder.filter { matchingPages.contains($0) && $0.category == category && $0 != .account }
            return items.isEmpty ? nil : (category, items)
        }
    }

    /// The section being read: the last one whose heading has reached the top of the scroll.
    static func current(in shown: [SettingsPage], passed: Set<SettingsPage>) -> SettingsPage? {
        shown.last(where: passed.contains) ?? shown.first
    }

    static func available(on platform: AppPlatform = .current, hasUpdate: Bool = false) -> [SettingsPage] {
        allCases.filter { page in
            switch page {
            case .update: hasUpdate
            case .notch, .quickSearch, .miniPlayer: AppFeature.miniPlayer.isAvailable(on: platform)
            case .desktopPet: AppFeature.desktopPet.isAvailable(on: platform)
            case .lockScreen: AppFeature.lockScreen.isAvailable(on: platform)
            case .shortcuts: AppFeature.globalShortcuts.isAvailable(on: platform)
            case .remote: AppFeature.phoneRemote.isAvailable(on: platform)
            case .support: AppFeature.support.isAvailable(on: platform)
            default: true
            }
        }
    }

    func matches(_ query: String, on platform: AppPlatform = .current) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        guard Self.available(on: platform, hasUpdate: true).contains(self) else { return false }
        return ([title] + contents(on: platform)).contains { String(localized: $0).localizedStandardContains(query) }
            || keywords.contains { $0.localizedStandardContains(query) }
    }
}

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @SceneStorage("settings.page") private var page = SettingsPage.playback
    @State private var query = ""
    @State private var isImportShown = false
    @State private var isAudioLabsShown = false
    @State private var isConfirmingClearHistory = false
    @State private var isConfirmingResetSettings = false
    @State private var isConfirmingResetAll = false
    @State private var historyMessage: LocalizedStringKey?
    @State private var resetMessage: LocalizedStringKey?
    @FocusState private var isSidebarFocused: Bool
    /// On a phone the page list shows only its icons, as the main sidebar does.
    @State private var isNarrow = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var visiblePages: [SettingsPage] {
        SettingsPage.available(hasUpdate: appState.availableUpdate != nil)
    }
    private var pages: [SettingsPage] { visiblePages.filter { $0.matches(query) } }

    var body: some View {
        let currentVisible = visiblePages
        let matchingPages = currentVisible.filter { $0.matches(query) }
        HStack(spacing: 0) {
            SettingsSidebarView(
                page: $page,
                query: $query,
                isSidebarFocused: $isSidebarFocused,
                isNarrow: isNarrow,
                isSearching: isSearching,
                pages: matchingPages,
                sidebarGroups: SettingsPage.sidebarSections(for: matchingPages),
                reduceTransparency: reduceTransparency,
                onMove: move
            )
            .ignoresSafeArea(.container, edges: SystemDevice.isTouch ? [] : .top)
            Color.white.opacity(0.10)
                .frame(width: 0.5)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                // A sheet on a touch screen has no window button to close it with.
                if SystemDevice.isTouch {
                    Button("Done") { dismiss() }
                        .fingerSized()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 24)
                        .padding(.top, 20)
                }
                sections(visiblePages: currentVisible, matchingPages: matchingPages)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if appState.effectiveWindowMaterialMode(reduceTransparency: reduceTransparency) == .solid {
                    RushTheme.baseBackground.ignoresSafeArea()
                } else {
                    Color.black.opacity(0.28).ignoresSafeArea()
                }
            }
            .clipped()
        }
        .buttonStyle(.rush)
        .tint(appState.accent)
        .onGeometryChange(for: Bool.self) { $0.size.width < 600 } action: { narrow in
            isNarrow = narrow
            // The search field goes away, so what it hid must come back.
            if narrow { query = "" }
        }
        .sheetSize(width: 860, height: 660)
        .background { SongReactiveTranslucentBackdrop().ignoresSafeArea() }
        .defaultFocus($isSidebarFocused, true)
        .onAppear {
            if let requested = appState.requestedSettingsPage {
                page = requested
                appState.requestedSettingsPage = nil
            }
        }
        .onChange(of: appState.requestedSettingsPage) {
            if let requested = appState.requestedSettingsPage {
                page = requested
                appState.requestedSettingsPage = nil
            }
        }
        .onChange(of: query) {
            if !pages.contains(page), let first = pages.first { page = first }
        }
        .onChange(of: appState.isSignedIn) {
            if !visiblePages.contains(page), let first = visiblePages.first { page = first }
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
        .alert("Reset settings to defaults?", isPresented: $isConfirmingResetSettings) {
            Button("Reset Settings") {
                appState.resetSettingsOnly()
                resetMessage = "Settings reset to defaults"
            }
        } message: {
            Text("Your accounts, playlists, listening history, and downloads will be kept.")
        }
        .alert("Reset all app data?", isPresented: $isConfirmingResetAll) {
            Button("Reset All App Data", role: .destructive) {
                Task {
                    await appState.resetAllAppData()
                    resetMessage = "All app data reset"
                    historyMessage = "History cleared"
                }
            }
        } message: {
            Text("Signs out YouTube and Spotify, resets all settings, wipes caches, and clears your listening history. This cannot be undone.")
        }
    }

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Shows the selected category cleanly; when searching, lists every matching page together.
    private func sections(visiblePages: [SettingsPage], matchingPages: [SettingsPage]) -> some View {
        let displayed = isSearching
            ? matchingPages
            : [visiblePages.contains(page) ? page : (visiblePages.first ?? .account)]
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if isSearching && matchingPages.isEmpty {
                    ContentUnavailableView(
                        "No Results",
                        systemImage: "magnifyingglass",
                        description: Text("Try a different word like equalizer, lyrics, or proxy.")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
                } else {
                    ForEach(displayed) { item in
                        section(item)
                            .id(item)
                    }
                }
            }
            .padding(.horizontal, SystemDevice.isTouch ? 18 : 32)
            .padding(.top, SystemDevice.isTouch ? 12 : 34)
            .padding(.bottom, 28)
        }
        // A number pad has no key that closes it.
        .scrollDismissesKeyboard(.immediately)
        .scrollEdgeEffectHidden(true, for: .top)
        .animation(appState.reduceMotionOverride ? nil : .easeOut(duration: 0.16), value: page)
        .task {
            if !visiblePages.contains(page), let first = visiblePages.first { page = first }
        }
    }

    private func section(_ item: SettingsPage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionHeader(item: item)
            if item.isLocked(signedIn: appState.isSignedIn, inUse: isInUse(item)) {
                if item == .connections {
                    SpotifyConnectionGroup()
                }
                SignInNotice()
                VStack(alignment: .leading, spacing: 20) {
                    if item == .connections {
                        ConnectionSettings(showSpotify: false)
                    } else {
                        content(of: item)
                    }
                }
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
    }

    private func move(by step: Int) {
        let matching = pages
        var ordered: [SettingsPage] = []
        if matching.contains(.account) { ordered.append(.account) }
        for item in SettingsPage.sidebarSections(for: matching).flatMap(\.items) where !ordered.contains(item) {
            ordered.append(item)
        }
        guard let index = ordered.firstIndex(of: page), ordered.indices.contains(index + step) else { return }
        show(ordered[index + step])
    }

    private func isInUse(_ item: SettingsPage) -> Bool {
        switch item {
        case .notch: appState.isNotchPlayerEnabled
        case .desktopPet: appState.extras.isPetVisible
        case .lockScreen: appState.lockScreenWallpaper
        case .remote: appState.remoteServerEnabled
        case .connections:
            appState.listenBrainzEnabled || appState.lastFmEnabled || appState.isSpotifyConnected
                || (appState.discordEnabled && AppFeature.discord.isAvailable())
        default: false
        }
    }

    @ViewBuilder
    private func content(of item: SettingsPage) -> some View {
        switch item {
        case .update: UpdateAvailableSettings()
        case .account: AccountSettings(onImport: { isImportShown = true })
        case .general:
            GeneralSettings(
                resetMessage: resetMessage,
                onResetSettings: { isConfirmingResetSettings = true },
                onResetAllAppData: { isConfirmingResetAll = true }
            )
        case .appearance: AppearanceSettings()
        case .playback: PlaybackSettings(onOpenAudioLabs: { isAudioLabsShown = true })
        case .lyrics: LyricsSettings()
        case .notch: NotchPlayerSettings()
        case .quickSearch: QuickSearchSettings()
        case .miniPlayer: MiniPlayerSettings()
        case .desktopPet: DesktopPetSettings()
        case .lockScreen: LockScreenSettings()
        case .privacy: PrivacySettings(historyMessage: historyMessage, onClearHistory: { isConfirmingClearHistory = true })
        case .shortcuts: ShortcutSettings()
        case .remote: RemoteSettings()
        case .connections: ConnectionSettings()
        case .network: NetworkSettings()
        case .support: SupportPage(onNavigate: { page = $0 }, onOpenAudioLabs: { isAudioLabsShown = true })
        case .howToUse:
            HowToUsePage(
                onNavigate: { page = $0 },
                onOpenAudioLabs: { isAudioLabsShown = true },
                onOpenImport: { isImportShown = true }
            )
        }
    }
}
