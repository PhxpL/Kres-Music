import SwiftUI

enum SettingsCategory: String, CaseIterable, Identifiable {
    case updates, about, listening, connected, system

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .updates: "Software Update"
        case .about: "Support"
        case .listening: "Listening"
        case .connected: "Connected"
        case .system: "System"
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
        case .lyrics: "Timing, translation & desktop"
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
        case .quickSearch: only(.miniPlayer, ["Quick Search", "Spotlight", "Song Recognition", "Apple Shortcuts", "Recognize Music", "Shortcut"])
        case .miniPlayer: only(.miniPlayer, ["Mini Player", "Always Keep Above"]) + only(.trackpadBass, ["Feel the Bass", "Trackpad"])
        case .desktopPet: only(.desktopPet, ["Desktop Pet", "Pet Size", "Song Name Bubble"])
        case .appearance:
            ["Player Layout", "Classic", "Centered", "Art Transition", "Show Best Part",
             "Hide Volume Bar", "Hide Lyrics Preview", "Blur Unfocused Lyrics",
             "Glass Strength", "Follow the Song's Color", "Reduce Transparency", "Reduce Motion", "Explicit Badges"]
                + only(.seeThroughWindow, ["See-Through Window"]) + only(.visualizer, ["Visualizer", "Turntable"])
        case .playback:
            ["Streaming Quality", "Crossfade", "Dolby Atmos", "Even Out Volume", "Skip Silence", "Fade Out Before Pausing",
             "Don't Repeat in Session", "AutoPlay", "Mix Album Tracks", "Playback Speed", "Skip Step", "Time Display", "Audio Labs"]
        case .lyrics:
            ["Lyrics Timing", "Translate Lyrics Into", "Translate Without Google", "Blur Unfocused Lyrics"]
        case .lockScreen: only(.lockScreen, ["Music Wallpaper", "Playback Buttons", "Keep the Screen On", "Clock", "Visualizer", "Lock Screen Lyrics", "Dim Background"])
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
        case .general: ["update", "translation", "backup", "restore", "export", "import", "json", "stats", "queue", "history", "local", "awake", "setup", "onboarding", "battery", "power", "saver", "data", "hotspot", "metered", "cellular", "internet", "home", "recents", "top picks", "mood", "chips", "videos", "reset", "factory", "wipe"]
        case .notch: ["notch", "dynamic island", "camera", "pill", "menu bar"]
        case .quickSearch: ["spotlight", "quick search", "shazam", "recognize", "shortcuts", "listen", "shortcut"]
        case .miniPlayer: ["mini player", "floating", "pip", "trackpad", "haptic", "bass"]
        case .desktopPet: ["pet", "companion", "bubble", "cat", "dog"]
        case .appearance: ["theme", "background", "accessibility", "explicit", "glass", "visualizer", "turntable", "player layout", "classic", "centered", "art transition", "best part", "volume bar", "lyrics preview", "blur"]
        case .playback:
            ["audio", "bitrate", "gapless", "loudness", "silence", "atmos", "spatial", "fade", "repeat",
             "equalizer", "eq", "speed", "headphones", "end time", "remaining", "autoplay", "skip", "mix", "album"]
        case .lyrics:
            ["offset", "source", "karaoke", "romaji", "pinyin", "pronunciation", "translate",
             "desktop", "wallpaper", "floating", "font", "shadow", "alignment", "opacity", "blur", "unfocused", "preview"]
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
            sidebar(matchingPages: matchingPages)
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
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: item.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(appState.accent)
                    .frame(width: 34, height: 34)
                    .background(appState.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(appState.accent.opacity(0.24), lineWidth: RushTheme.hairlineWidth)
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(RushTheme.pageTitle(22))
                        .foregroundStyle(.white)
                    Text(item.subtitle)
                        .font(.kres(12.5))
                        .foregroundStyle(.white.opacity(0.58))
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 2)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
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

    private func sidebar(matchingPages: [SettingsPage]) -> some View {
        let groups = SettingsPage.sidebarSections(for: matchingPages)
        return VStack(alignment: .leading, spacing: 10) {
            sidebarProfileHeader(dimmed: isSearching && !matchingPages.contains(.account))
            if !isNarrow { searchField }

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(groups.enumerated()), id: \.element.category) { index, group in
                        if index > 0 {
                            if isNarrow {
                                Color.white.opacity(0.10)
                                    .frame(height: 0.5)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 6)
                            } else {
                                Text(group.category.title)
                                    .font(.kres(11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.58))
                                    .padding(.horizontal, 10)
                                    .padding(.top, 14)
                                    .padding(.bottom, 4)
                            }
                        } else if !isNarrow {
                            Text(group.category.title)
                                .font(.kres(11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.58))
                                .padding(.horizontal, 10)
                                .padding(.top, 6)
                                .padding(.bottom, 4)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(group.items) { item in
                                sidebarRow(item)
                            }
                        }
                    }
                }
            }
            .focusable()
            .focused($isSidebarFocused)
            .focusEffectDisabled()
            .arrowKeyMoves(move)

            if matchingPages.isEmpty {
                Text("No Results")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, SystemDevice.isTouch ? 12 : 42)
        .padding(.horizontal, isNarrow ? 6 : 12)
        .padding(.bottom, 12)
        .frame(width: isNarrow ? 56 : 224)
        .background {
            ZStack {
                Color.black.opacity(reduceTransparency ? 0.36 : 0.18)
                if appState.followsSongColor {
                    appState.palette.subtleGlassTint.opacity(0.28)
                }
            }
            .ignoresSafeArea()
        }
    }

    private func sidebarProfileHeader(dimmed: Bool) -> some View {
        let isSelected = page == .account
        let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL
        let initial = appState.accountInfo?.name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() }
        return Button {
            show(.account)
            isSidebarFocused = true
        } label: {
            HStack(spacing: 10) {
                Group {
                    if let url = avatarURL {
                        ArtworkImage(url: url, cornerRadius: 10, targetSize: 36)
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(appState.accentFill)
                            .frame(width: 36, height: 36)
                            .overlay {
                                if let initial {
                                    Text(verbatim: initial)
                                        .font(.kres(15, weight: .semibold))
                                        .foregroundStyle(appState.onAccent)
                                } else {
                                    Image(systemName: "person.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(appState.onAccent)
                                }
                            }
                    }
                }
                .accessibilityHidden(true)
                if !isNarrow {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: appState.accountInfo?.name ?? String(localized: "Guest"))
                            .font(.kres(13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(verbatim: appState.accountInfo?.email ?? appState.accountInfo?.handle ?? String(localized: "Sign in to sync"))
                            .font(.kres(11.5))
                            .foregroundStyle(.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, isNarrow ? 2 : 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: isNarrow ? .center : .leading)
            .background(
                isSelected ? Color.white.opacity(0.10) : .clear,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .opacity(dimmed ? 0.38 : 1)
        .accessibilityLabel(Text(SettingsPage.account.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(RushTheme.tertiaryText)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .font(.kres(12.5))
                .foregroundStyle(.white)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.56))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                        .fingerSized()
                }
                .buttonStyle(.plain)
                .iconHelp("Clear Search")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: .white.opacity(0.07))
    }

    private func sidebarRow(_ item: SettingsPage) -> some View {
        let isSelected = item == page
        let isSupportItem = item == .support
        let isUpdateItem = item == .update
        return Button {
            show(item)
            isSidebarFocused = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: isUpdateItem ? .semibold : .regular))
                    .foregroundStyle((isSupportItem || isUpdateItem) ? appState.accent : (isSelected ? .white : .white.opacity(0.56)))
                    .frame(width: 20)
                if !isNarrow {
                    Text(item.title)
                        .font(.kres(13.5, weight: (isSelected || isUpdateItem) ? .semibold : .regular))
                        .foregroundStyle((isSelected || isUpdateItem) ? .white : .white.opacity(0.68))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isUpdateItem, let update = appState.availableUpdate {
                        Text(verbatim: "v\(update.version)")
                            .font(.kres(11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(appState.onAccent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(appState.accentFill, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 10)
            .frame(height: isNarrow ? (SystemDevice.isTouch ? TouchDesign.fingerSize : 36) : 32)
            .background(
                isSelected ? Color.white.opacity(0.11) : (isUpdateItem ? appState.accent.opacity(0.12) : .clear),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                if isUpdateItem {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(appState.accent.opacity(0.35), lineWidth: RushTheme.hairlineWidth)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
