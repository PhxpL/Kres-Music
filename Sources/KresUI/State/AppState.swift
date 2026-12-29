import Foundation
import Observation
import RushCore
import SwiftUI

enum SidebarDestination: Hashable {
    case home
    case explore
    case search
    case library
    case likedMusic
    case downloads
    case localLibrary
    case mediaServer
    case replay
    case party
    case playlist(PlaylistSummary)
    case album(PlaylistSummary)
    case artist(PlaylistSummary)

    /// Treats two summaries for the same playlist, album, or artist as the same page
    /// even when their subtitle or artwork URL differs (e.g. opened from a track menu).
    func isSamePage(as other: SidebarDestination) -> Bool {
        switch (self, other) {
        case (.playlist(let a), .playlist(let b)),
             (.album(let a), .album(let b)),
             (.artist(let a), .artist(let b)):
            return a.browseId == b.browseId
        default:
            return self == other
        }
    }
}

enum SidePanelMode: String, Hashable, CaseIterable, Identifiable {
    case lyrics = "Lyrics"
    case queue = "Queue"

    var id: String { rawValue }
}

enum LibrarySortMode: String, CaseIterable, Identifiable {
    case defaultOrder = "Default"
    case titleAZ = "A–Z"
    case titleZA = "Z–A"

    var id: String { rawValue }
}

/// What the end of Home shows: more rows coming, a problem, or nothing left.
enum HomeMoreState {
    case ready, failed, finished
}

struct ArtistPageData: Sendable, Hashable {
    let summary: PlaylistSummary
    let detail: PlaylistDetail
    let albums: [PlaylistSummary]
}

@MainActor
@Observable
final class AppState {
    static let shared = AppState()
    /// Set before the app starts. Stays empty on a phone.
    static var surfaces: (any AppSurfaces)?

    let engine = DualDeckAudioEngine.shared
    private var integrationsTask: Task<Void, Never>?
    let supportLinks: SupportLinks
    let extras: ExtraSettings
    let singing = SingingSession()

    // Navigation & Chrome
    var selectedDestination: SidebarDestination = .home {
        didSet {
            if selectedDestination != oldValue { showFullPlayerBar(at: 0) }
        }
    }
    /// The player bar is a slim pill at the side while the page scrolls down.
    private(set) var isPlayerBarSmall = false
    @ObservationIgnored private var playerBarRule = ScrollShrinkRule()
    @ObservationIgnored private var pagePosition = 0.0
    var navigationHistory: [SidebarDestination] = []
    var navigationForwardHistory: [SidebarDestination] = []
    var isNowPlayingExpanded: Bool = false {
        didSet {
            if !isNowPlayingExpanded && isCoverLyricsFullScreen {
                isCoverLyricsFullScreen = false
            }
        }
    }
    /// Pure Zen Full-Screen mode inside Now Playing: folds away all chrome/controls, leaving only Cover + Lyrics (Esc exits).
    var isCoverLyricsFullScreen: Bool = false

    func enterCoverLyricsFullScreen() {
        nowPlayingPane = .lyrics
        isNowPlayingExpanded = true
        isCoverLyricsFullScreen = true
    }

    func exitCoverLyricsFullScreen() {
        isCoverLyricsFullScreen = false
    }
    var nowPlayingPane = NowPlayingPane(saved: UserDefaults.standard.string(forKey: "rush.nowPlayingPane")) {
        didSet { UserDefaults.standard.set(nowPlayingPane.rawValue, forKey: "rush.nowPlayingPane") }
    }
    var sidePanel: SidePanelMode?
    /// Where on the screen the button is that opened the side panel.
    private(set) var sidePanelButton: CGPoint?
    var showAccountSwitcher: Bool = false
    var showLoginSheet: Bool = false
    var showAudioLabsSheet: Bool = false
    var showImportSheet: Bool = false
    var showTrackInfoSheet: Bool = false
    var trackInfoTarget: Track?
    /// Told in a small message over the page, after an action the page itself does not show.
    var actionNotice: ActionNotice?
    var isMiniPlayerVisible: Bool = false
    var isQuickSearchVisible: Bool = false
    var isSongRecognitionVisible: Bool = false
    var rustLibraryRefreshToken: Int = 0
    var sleepTimerSelection: Int = 0 // 0=Off, 15/30/60=minutes, -1=EndOfTrack
    var sleepTimerRemainingSecs: UInt64 = 0

    var palette: ArtworkPalette = .default

    /// The one accent for buttons, switches and selections: the song's colour while one plays,
    /// unless Settings keeps the app from following it.
    var accent: Color { followsSongColor ? palette.accent : RushTheme.playingAccent }
    var onAccent: Color { followsSongColor ? palette.onAccent : .white }
    /// The accent as a background, for `onAccent` to stand on.
    var accentFill: Color { followsSongColor ? palette.accentFill : ArtworkPalette.default.accentFill }
    var followsSongColor: Bool { songReactiveBackdropEnabled && engine.currentTrack != nil }

    // Browse Data
    var homeSections: [HomeSection] = []
    var isLoadingHome: Bool = false
    private(set) var hasLoadedHome: Bool = false
    private(set) var homeMoreState = HomeMoreState.ready
    var exploreSections: [HomeSection] = []
    var isLoadingExplore: Bool = false
    private(set) var hasLoadedExplore: Bool = false
    var recentsAsList: Bool {
        didSet { UserDefaults.standard.set(recentsAsList, forKey: "rush.recentsAsList") }
    }

    // Account & Auth
    var isSignedIn: Bool = false
    var accountInfo: YouTubeAccountInfo?
    var accounts: [YouTubeAccountInfo] = []
    var isSwitchingAccount: Bool = false
    var authErrorMessage: String?
    var sessionExpired: Bool = false

    // Library & Collections
    var userPlaylists: [PlaylistSummary] = [] {
        didSet { rebuildPlaylistCaches() }
    }
    var pinnedPlaylistIds: [String] = [] {
        didSet {
            UserDefaults.standard.set(pinnedPlaylistIds, forKey: "rush.pinnedPlaylistIds")
            rebuildSidebarPlaylistCache()
        }
    }
    var likedPlaylist: PlaylistDetail?
    var likedTrackIds: Set<String> = []
    var isLoadingLibrary: Bool = false
    var activePlaylistDetail: PlaylistDetail?
    var isLoadingPlaylist: Bool = false
    var activeArtistData: ArtistPageData?
    var isLoadingArtist: Bool = false
    var librarySortMode: LibrarySortMode = .defaultOrder {
        didSet { rebuildSortedPlaylistsCache() }
    }
    private(set) var orderedSidebarPlaylists: [PlaylistSummary] = []
    private(set) var sortedUserPlaylists: [PlaylistSummary] = []

    // Search
    var searchQuery: String = ""
    var searchFilter: SearchFilter = .all
    var searchSuggestions: [String] = []
    var searchResults: SearchResults = SearchResults()
    var searchError: String?
    var isSearching: Bool = false
    var recentSearches: [String] = []
    /// Songs of your own that match what is typed.
    var myMatches: [Track] = []
    /// The results on screen answer an earlier text.
    var areSearchResultsStale = false
    @ObservationIgnored private(set) var songIndex = SongIndex()
    @ObservationIgnored private var searchCache: [String: SearchResults] = [:]
    @ObservationIgnored private var searchCacheOrder: [String] = []
    /// When each search was made, to suggest the ones you make most.
    @ObservationIgnored private var searchUses: [String: [Date]] =
        (UserDefaults.standard.dictionary(forKey: "rush.searchUses") as? [String: [Date]]) ?? [:]
    /// Goes up each time Search is asked for, also when it is already the page.
    private(set) var searchFocusRequest = 0

    // Lyrics
    var currentLyrics: LyricDocument?
    /// The pronunciation and translation under the lyrics.
    let lyricExtras = LyricExtras()
    var isLoadingLyrics: Bool = false
    var lyricsOffsetSeconds: Double = 0.0
    /// The same, with the time it takes to move the song to another key.
    var sungOffsetSeconds: Double { lyricsOffsetSeconds - (engine.dspSettings.keyShift == 0 ? 0 : 0.12) }
    var defaultLyricsOffsetSeconds: Double {
        didSet {
            guard defaultLyricsOffsetSeconds != oldValue else { return }
            UserDefaults.standard.set(defaultLyricsOffsetSeconds, forKey: "rush.defaultLyricsOffset")
            lyricsOffsetSeconds = defaultLyricsOffsetSeconds
        }
    }

    /// The song and line being turned into a card, while that sheet is open.
    var lyricShare: LyricShareRequest?
    var isDesktopLyricsVisible: Bool {
        didSet {
            UserDefaults.standard.set(isDesktopLyricsVisible, forKey: "rush.desktopLyrics")
            Self.surfaces?.lyricsChanged(appState: self)
        }
    }
    /// Lets clicks through to whatever is under the desktop lyrics.
    var desktopLyricsIgnoreClicks: Bool {
        didSet {
            UserDefaults.standard.set(desktopLyricsIgnoreClicks, forKey: "rush.desktopLyricsIgnoreClicks")
            Self.surfaces?.lyricsChanged(appState: self)
        }
    }
    let desktopLyricsSettings = DesktopLyricsSettings()
    private(set) var isKaraokeActive = false

    // The song on the lock screen; see LockScreenWallpaper. Off until someone turns it on.
    var lockScreenWallpaper = UserDefaults.standard.bool(forKey: "rush.lockScreenWallpaper") {
        didSet { UserDefaults.standard.set(lockScreenWallpaper, forKey: "rush.lockScreenWallpaper") }
    }
    var lockScreenStyle = LockScreenStyle(saved: UserDefaults.standard.string(forKey: "rush.lockScreenStyle")) {
        didSet { UserDefaults.standard.set(lockScreenStyle.rawValue, forKey: "rush.lockScreenStyle") }
    }
    var lockScreenButtons = UserDefaults.standard.object(forKey: "rush.lockScreenButtons") as? Bool ?? true {
        didSet { UserDefaults.standard.set(lockScreenButtons, forKey: "rush.lockScreenButtons") }
    }
    var lockScreenStaysOn = UserDefaults.standard.bool(forKey: "rush.lockScreenStaysOn") {
        didSet { UserDefaults.standard.set(lockScreenStaysOn, forKey: "rush.lockScreenStaysOn") }
    }

    /// Resumable first-run / onboarding setup assistant state.
    let setupFlow = SetupFlowStore()

    /// Deep per-feature customization options exposed in Settings (no shortcuts required).
    let customization = FeatureCustomizationStore()

    // Notch / Dynamic Island Player settings (100% free).
    var isNotchPlayerEnabled = UserDefaults.standard.bool(forKey: "rush.notchPlayerEnabled") {
        didSet {
            UserDefaults.standard.set(isNotchPlayerEnabled, forKey: "rush.notchPlayerEnabled")
            Self.surfaces?.notchSettingsChanged(appState: self)
        }
    }
    var notchShowsLyrics = UserDefaults.standard.object(forKey: "rush.notchShowsLyrics") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notchShowsLyrics, forKey: "rush.notchShowsLyrics")
            Self.surfaces?.notchSettingsChanged(appState: self)
        }
    }
    var notchShowsArtwork = UserDefaults.standard.object(forKey: "rush.notchShowsArtwork") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notchShowsArtwork, forKey: "rush.notchShowsArtwork")
            Self.surfaces?.notchSettingsChanged(appState: self)
        }
    }
    var notchShowsEqualizer = UserDefaults.standard.object(forKey: "rush.notchShowsEqualizer") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notchShowsEqualizer, forKey: "rush.notchShowsEqualizer")
            Self.surfaces?.notchSettingsChanged(appState: self)
        }
    }
    var notchHideInFullScreen = UserDefaults.standard.object(forKey: "rush.notchHideInFullScreen") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(notchHideInFullScreen, forKey: "rush.notchHideInFullScreen")
            Self.surfaces?.notchSettingsChanged(appState: self)
        }
    }

    /// Optional Subsonic / Navidrome server configuration (stored in 0600 credentials store).
    private(set) var subsonicConfig: SubsonicServerConfig? = SubsonicStore.load()

    func saveSubsonicConfig(_ config: SubsonicServerConfig) {
        SubsonicStore.save(config)
        subsonicConfig = config
    }

    func clearSubsonicConfig() {
        SubsonicStore.clear()
        SubsonicFiles.clear()
        subsonicConfig = nil
        if selectedDestination == .mediaServer {
            navigate(to: .home)
        }
    }

    // Appearance & Liquid Glass Optical Tuning (`rust-glass` Theme::glass_tint, default 0.35)
    var glassTintLevel: Double {
        didSet { UserDefaults.standard.set(glassTintLevel, forKey: "rush.glassTintLevel") }
    }
    var translucentWindowEnabled: Bool {
        didSet { UserDefaults.standard.set(translucentWindowEnabled, forKey: "rush.translucentWindow") }
    }
    var songReactiveBackdropEnabled: Bool {
        didSet { UserDefaults.standard.set(songReactiveBackdropEnabled, forKey: "rush.songReactiveBackdrop") }
    }
    var backdropTransparency: Double {
        didSet { UserDefaults.standard.set(backdropTransparency, forKey: "rush.backdropTransparency") }
    }
    var reduceTransparencyOverride: Bool {
        didSet { UserDefaults.standard.set(reduceTransparencyOverride, forKey: "rush.reduceTransparency") }
    }
    var reduceMotionOverride: Bool {
        didSet { UserDefaults.standard.set(reduceMotionOverride, forKey: "rush.reduceMotion") }
    }

    // Desktop UX, Privacy & Remote Control
    var isPrivateSession: Bool = false {
        didSet {
            syncIntegrations()
            pushRemoteState()
            Self.surfaces?.songChanged(appState: self)
            reloadLyricsIfPrivacyChanged(from: oldValue && hidesLyricsLookups)
        }
    }
    /// In a Private Session, keeps the title and artist from the lyrics sites too.
    var hidesLyricsLookups: Bool {
        didSet {
            UserDefaults.standard.set(hidesLyricsLookups, forKey: "rush.hidesLyricsLookups")
            reloadLyricsIfPrivacyChanged(from: isPrivateSession && oldValue)
        }
    }
    var asksLyricsSites: Bool { !(isPrivateSession && hidesLyricsLookups) }
    /// Finding one gives Apple the title and artist, so a strict Private Session does without.
    var showsMovingCovers: Bool { movingCoversEnabled && asksLyricsSites }
    var movingCoversEnabled = UserDefaults.standard.object(forKey: "rush.movingCovers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(movingCoversEnabled, forKey: "rush.movingCovers") }
    }

    var availableUpdate: AppRelease?
    var checksForUpdates: Bool {
        didSet {
            UserDefaults.standard.set(checksForUpdates, forKey: "rush.checksForUpdates")
            scheduleUpdateChecks()
        }
    }
    var trackNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(trackNotificationsEnabled, forKey: "rush.trackNotifications")
            if trackNotificationsEnabled {
                Task { _ = await PlaybackNotificationService.shared.requestAuthorizationIfNeeded() }
            }
        }
    }
    var showMenuBarExtra: Bool {
        didSet { UserDefaults.standard.set(showMenuBarExtra, forKey: "rush.showMenuBarExtra") }
    }
    var keepScreenOnInNowPlaying: Bool {
        didSet { UserDefaults.standard.set(keepScreenOnInNowPlaying, forKey: "rush.keepScreenOnInNowPlaying") }
    }
    var showStatsForNerds: Bool {
        didSet { UserDefaults.standard.set(showStatsForNerds, forKey: "rush.showStatsForNerds") }
    }
    var showQueueHistory: Bool {
        didSet { UserDefaults.standard.set(showQueueHistory, forKey: "rush.showQueueHistory") }
    }
    var filterNonMusicLocalAudio: Bool {
        didSet { UserDefaults.standard.set(filterNonMusicLocalAudio, forKey: "rush.filterNonMusicLocalAudio") }
    }
    var remoteServerEnabled: Bool {
        didSet {
            UserDefaults.standard.set(remoteServerEnabled, forKey: "rush.remoteEnabled")
            syncRemoteServer()
        }
    }
    var remoteServerAllowLAN: Bool {
        didSet {
            UserDefaults.standard.set(remoteServerAllowLAN, forKey: "rush.remoteAllowLAN")
            syncRemoteServer()
        }
    }
    var remotePairingToken: String {
        didSet {
            guard remotePairingToken != oldValue else { return }
            let tok = remotePairingToken
            if !isHydratingSecrets {
                Task.detached(priority: .utility) {
                    KeychainStore.saveString(tok, forAccount: "rush.remoteToken")
                }
            }
            Task { await RemoteControlServer.shared.updatePIN(tok) }
        }
    }
    var remoteLANIP: String?
    private(set) var pairedPhones: [PairedPhone] = []
    /// The one-time code in the QR picture, while Settings shows it.
    private(set) var pairingCode: String?

    // Party Mode; see AppState+Party. Nothing of it is saved.
    /// Nil when no party is running.
    var party: PartyQueue?
    var partyGuests: [PartyGuest] = []
    var isPartyStageOpen = false
    var partyCheers: [ShownCheer] = []
    var partyCode: String?
    var removedPartyGuests: Set<UUID> = []
    var partyNetworkTask: Task<Void, Never>?

    // Integrations Settings
    var discordEnabled: Bool {
        didSet {
            UserDefaults.standard.set(discordEnabled, forKey: "rush.discordEnabled")
            syncIntegrations()
            if discordEnabled {
                Task { await refreshDiscordStatus() }
            } else {
                discordConnected = false
            }
        }
    }
    var discordAppId: String {
        didSet {
            UserDefaults.standard.set(discordAppId, forKey: "rush.discordAppId")
            syncIntegrations()
            if discordEnabled {
                Task { await refreshDiscordStatus() }
            }
        }
    }
    var discordStatusDisplay: DiscordStatusDisplay {
        didSet {
            UserDefaults.standard.set(discordStatusDisplay.rawValue, forKey: "rush.discordStatusDisplay")
            syncIntegrations()
        }
    }
    var discordConnected: Bool = false

    var listenBrainzEnabled: Bool {
        didSet { UserDefaults.standard.set(listenBrainzEnabled, forKey: "rush.lbEnabled") }
    }
    var listenBrainzToken: String {
        didSet {
            guard !isHydratingSecrets, listenBrainzToken != oldValue else { return }
            let value = listenBrainzToken
            Task.detached(priority: .utility) {
                KeychainStore.saveString(value, forAccount: "rush.lbToken")
            }
        }
    }

    var lastFmEnabled: Bool {
        didSet { UserDefaults.standard.set(lastFmEnabled, forKey: "rush.lastfmEnabled") }
    }
    var lastFmApiKey: String {
        didSet {
            guard !isHydratingSecrets, lastFmApiKey != oldValue else { return }
            let value = lastFmApiKey
            Task.detached(priority: .utility) {
                KeychainStore.saveString(value, forAccount: "rush.lastfmKey")
            }
        }
    }
    var lastFmApiSecret: String {
        didSet {
            guard !isHydratingSecrets, lastFmApiSecret != oldValue else { return }
            let value = lastFmApiSecret
            Task.detached(priority: .utility) {
                KeychainStore.saveString(value, forAccount: "rush.lastfmSecret")
            }
        }
    }
    var lastFmSessionKey: String {
        didSet {
            guard !isHydratingSecrets, lastFmSessionKey != oldValue else { return }
            let value = lastFmSessionKey
            Task.detached(priority: .utility) {
                KeychainStore.saveString(value, forAccount: "rush.lastfmSession")
            }
        }
    }
    var lastFmUsername: String {
        didSet { UserDefaults.standard.set(lastFmUsername, forKey: "rush.lastfmUser") }
    }

    private var searchTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var paletteTask: Task<Void, Never>?
    private var homeFeed: HomeFeed?
    private var homeMoreTask: Task<Void, Never>?
    private var collectionTask: Task<Void, Never>?
    private var artistTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var loadingPlaylistId: String?
    private var loadingArtistId: String?
    private var libraryPagingTask: Task<Void, Never>?
    /// Identifies the newest library load; results from older ones are ignored.
    private var libraryLoadID = 0
    /// The account and channel the loaded library belongs to.
    private var libraryOwner: String?
    private var likeChangesSinceLoad: [String: Bool] = [:]
    private var lastRemoteQueueKey: [String] = []
    private var remoteSyncTask: Task<Void, Never>?
    private var hadActiveIntegrations: Bool = false
    private var playTracker = PlayTracker()
    private var isHydratingSecrets: Bool = false
    /// Nothing is saved before the last queue is back, or an empty one would replace it.
    private var hasRestoredPlayback = false
    private var savedQueueRevision: UInt64?
    private var savedSpot: SavedSpot?

    var canGoBack: Bool { !navigationHistory.isEmpty }
    var canGoForward: Bool { !navigationForwardHistory.isEmpty }

    var activeChannel: YouTubeChannel? {
        accountInfo?.activeChannel
    }

    func isPlaylistPinned(_ playlistId: String) -> Bool {
        pinnedPlaylistIds.contains(playlistId)
    }

    func togglePinPlaylist(_ playlist: PlaylistSummary) {
        if let idx = pinnedPlaylistIds.firstIndex(of: playlist.id) {
            pinnedPlaylistIds.remove(at: idx)
        } else {
            pinnedPlaylistIds.insert(playlist.id, at: 0)
        }
    }

    private func rebuildPlaylistCaches() {
        rebuildSidebarPlaylistCache()
        rebuildSortedPlaylistsCache()
    }

    private func rebuildSidebarPlaylistCache() {
        let byId = Dictionary(userPlaylists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pinnedSet = Set(pinnedPlaylistIds)
        let pinned = pinnedPlaylistIds.compactMap { byId[$0] }
        let rest = userPlaylists.filter { !pinnedSet.contains($0.id) }
        orderedSidebarPlaylists = pinned + rest
    }

    func openTrackInfo(_ track: Track?) {
        guard let track = track ?? engine.currentTrack else { return }
        trackInfoTarget = track
        showTrackInfoSheet = true
    }

    private func rebuildSortedPlaylistsCache() {
        switch librarySortMode {
        case .defaultOrder:
            sortedUserPlaylists = userPlaylists
        case .titleAZ:
            sortedUserPlaylists = userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .titleZA:
            sortedUserPlaylists = userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }

    /// 26369 unless `defaults write` set another one, for a Mac where that port is taken.
    static let remotePort = UInt16(exactly: UserDefaults.standard.integer(forKey: "rush.remotePort"))
        .flatMap { $0 == 0 ? nil : $0 } ?? 26369

    /// The remote's address, without any secret in it.
    var remoteAddress: String {
        "http://\(remoteServerAllowLAN ? (remoteLANIP ?? "127.0.0.1") : "127.0.0.1"):\(Self.remotePort)"
    }

    /// What the QR picture holds. The code sits behind the #, which browsers never send along.
    var pairingLink: String? {
        guard remoteServerAllowLAN, remoteLANIP != nil, let pairingCode else { return nil }
        return "\(remoteAddress)/#pair=\(pairingCode)"
    }

    init() {
        let supportLinks = SupportLinks()
        self.supportLinks = supportLinks
        extras = ExtraSettings()
        MusicPulse.shared.follow(extras)
        // Created first: it holds network traffic until the saved proxy is loaded.
        _ = RustCoreBridge.shared
        let savedOffset = UserDefaults.standard.double(forKey: "rush.defaultLyricsOffset")
        self.recentsAsList = UserDefaults.standard.object(forKey: "rush.recentsAsList") as? Bool ?? true
        self.recentSearches = UserDefaults.standard.stringArray(forKey: "rush.recentSearches") ?? []
        self.pinnedPlaylistIds = UserDefaults.standard.stringArray(forKey: "rush.pinnedPlaylistIds") ?? []
        self.defaultLyricsOffsetSeconds = savedOffset
        self.lyricsOffsetSeconds = savedOffset
        self.glassTintLevel = UserDefaults.standard.object(forKey: "rush.glassTintLevel") as? Double ?? RustGlassMaterial.defaultGlassTint
        self.translucentWindowEnabled = UserDefaults.standard.object(forKey: "rush.translucentWindow") as? Bool ?? true
        self.songReactiveBackdropEnabled = UserDefaults.standard.object(forKey: "rush.songReactiveBackdrop") as? Bool ?? true
        self.backdropTransparency = UserDefaults.standard.object(forKey: "rush.backdropTransparency") as? Double ?? 0.42
        self.reduceTransparencyOverride = UserDefaults.standard.bool(forKey: "rush.reduceTransparency")
        self.reduceMotionOverride = UserDefaults.standard.bool(forKey: "rush.reduceMotion")

        self.isDesktopLyricsVisible = UserDefaults.standard.bool(forKey: "rush.desktopLyrics")
        self.desktopLyricsIgnoreClicks = UserDefaults.standard.bool(forKey: "rush.desktopLyricsIgnoreClicks")
        self.hidesLyricsLookups = UserDefaults.standard.bool(forKey: "rush.hidesLyricsLookups")
        self.checksForUpdates = UserDefaults.standard.object(forKey: "rush.checksForUpdates") as? Bool ?? true

        self.trackNotificationsEnabled = UserDefaults.standard.bool(forKey: "rush.trackNotifications")
        self.showMenuBarExtra = UserDefaults.standard.object(forKey: "rush.showMenuBarExtra") as? Bool ?? true
        self.keepScreenOnInNowPlaying = UserDefaults.standard.bool(forKey: "rush.keepScreenOnInNowPlaying")
        self.showStatsForNerds = UserDefaults.standard.object(forKey: "rush.showStatsForNerds") as? Bool ?? true
        self.showQueueHistory = UserDefaults.standard.object(forKey: "rush.showQueueHistory") as? Bool ?? true
        self.filterNonMusicLocalAudio = UserDefaults.standard.bool(forKey: "rush.filterNonMusicLocalAudio")
        self.remoteServerEnabled = UserDefaults.standard.bool(forKey: "rush.remoteEnabled")
        self.remoteServerAllowLAN = UserDefaults.standard.bool(forKey: "rush.remoteAllowLAN")
        self.remotePairingToken = ""
        self.pairedPhones = UserDefaults.standard.data(forKey: "rush.pairedPhones")
            .flatMap { try? JSONDecoder().decode([PairedPhone].self, from: $0) } ?? []

        self.discordEnabled = UserDefaults.standard.bool(forKey: "rush.discordEnabled")
        self.discordAppId = UserDefaults.standard.string(forKey: "rush.discordAppId") ?? ""
        self.discordStatusDisplay = (UserDefaults.standard.object(forKey: "rush.discordStatusDisplay") as? Int)
            .flatMap(DiscordStatusDisplay.init(rawValue:)) ?? .artist
        self.listenBrainzEnabled = UserDefaults.standard.bool(forKey: "rush.lbEnabled")
        self.listenBrainzToken = ""
        self.lastFmEnabled = UserDefaults.standard.bool(forKey: "rush.lastfmEnabled")
        self.lastFmApiKey = ""
        self.lastFmApiSecret = ""
        self.lastFmSessionKey = ""
        self.lastFmUsername = UserDefaults.standard.string(forKey: "rush.lastfmUser") ?? ""

        engine.onTrackChanged = { [weak self] track in
            self?.handleTrackChanged(track)
        }
        engine.onPlaybackStateChanged = { [weak self] track, isPlaying, pos, dur in
            self?.handlePlaybackStateChanged(track: track, isPlaying: isPlaying, position: pos, duration: dur)
        }

        engine.onTrackRepeated = { [weak self] in
            self?.handleTrackRepeated()
        }
        engine.onPausedAtTrackEnd = { [weak self] in
            self?.handleSleepAtTrackEnd()
        }
        engine.onRemoteLike = { [weak self] in
            guard let self, let track = self.engine.currentTrack else { return }
            self.toggleLike(track: track)
        }
        engine.isTrackDisliked = { [weak self] trackId in
            self?.isTrackDisliked(trackId) ?? false
        }

        Task { [weak self] in
            await self?.hydrateKeychainSecrets()
        }
        Task {
            await bootstrap()
        }
    }

    private func hydrateKeychainSecrets() async {
        let loaded = await Task.detached(priority: .utility) {
            let remoteToken: String = {
                if let existing = KeychainStore.loadString(forAccount: "rush.remoteToken"), !existing.isEmpty {
                    UserDefaults.standard.removeObject(forKey: "rush.remoteToken")
                    return existing
                }
                if let legacy = UserDefaults.standard.string(forKey: "rush.remoteToken"), !legacy.isEmpty {
                    if KeychainStore.saveData(Data(legacy.utf8), forAccount: "rush.remoteToken") {
                        UserDefaults.standard.removeObject(forKey: "rush.remoteToken")
                    }
                    return legacy
                }
                let fresh = RemoteControlServer.generateToken()
                KeychainStore.saveString(fresh, forAccount: "rush.remoteToken")
                return fresh
            }()
            return (
                lbToken: KeychainStore.loadString(forAccount: "rush.lbToken") ?? "",
                lastFmKey: KeychainStore.loadString(forAccount: "rush.lastfmKey") ?? "",
                lastFmSecret: KeychainStore.loadString(forAccount: "rush.lastfmSecret") ?? "",
                lastFmSession: KeychainStore.loadString(forAccount: "rush.lastfmSession") ?? "",
                remoteToken: remoteToken
            )
        }.value
        isHydratingSecrets = true
        if listenBrainzToken.isEmpty { listenBrainzToken = loaded.lbToken }
        if lastFmApiKey.isEmpty { lastFmApiKey = loaded.lastFmKey }
        if lastFmApiSecret.isEmpty { lastFmApiSecret = loaded.lastFmSecret }
        if lastFmSessionKey.isEmpty { lastFmSessionKey = loaded.lastFmSession }
        if remotePairingToken.isEmpty { remotePairingToken = loaded.remoteToken }
        isHydratingSecrets = false
    }

    // MARK: - Mini Player & Web Remote

    func toggleMiniPlayer() {
        Self.surfaces?.toggleMiniPlayer(appState: self)
    }

    func regenerateRemoteToken() {
        remotePairingToken = RemoteControlServer.generateToken()
    }

    /// Keeps a fresh pairing code until the task is cancelled, which happens when Settings closes.
    func offerPairingCodes() async {
        while !Task.isCancelled {
            pairingCode = await RemoteControlServer.shared.offerPairingCode()
            // Replaced a little early, so the picture on screen always works.
            try? await Task.sleep(for: .seconds(RemotePairing.codeLifetime - 10))
        }
        pairingCode = nil
        await RemoteControlServer.shared.withdrawPairingCode()
    }

    func removePhone(_ phone: PairedPhone) {
        Task { await RemoteControlServer.shared.removePhone(phone.id) }
    }

    private func phonesChanged(_ phones: [PairedPhone]) async {
        let wasPaired = phones.count > pairedPhones.count
        pairedPhones = phones
        UserDefaults.standard.set(try? JSONEncoder().encode(phones), forKey: "rush.pairedPhones")
        // The code on screen was just used up.
        if wasPaired, pairingCode != nil {
            pairingCode = await RemoteControlServer.shared.offerPairingCode()
        }
    }

    func syncRemoteServer() {
        guard AppFeature.phoneRemote.isAvailable() || AppFeature.party.isAvailable() else { return }
        let previous = remoteSyncTask
        remoteSyncTask = Task { [weak self] in
            // One at a time, so the newest settings are always the ones that stay.
            await previous?.value
            guard let self else { return }
            let (htmlData, tvHTMLData) = await Task.detached(priority: .utility) {
                (RemotePage.load(), RemotePage.loadTV())
            }.value
            let lanIP = await RemoteControlServer.shared.localLANIPAddress()
            if remoteLANIP != lanIP { remoteLANIP = lanIP }
            let cfg = RemoteControlConfig(
                isEnabled: RemoteControlConfig.allowed(saved: remoteServerEnabled),
                allowLAN: remoteServerAllowLAN,
                port: Self.remotePort,
                isParty: isPartyActive
            )
            await RemoteControlServer.shared.setPairing(pin: remotePairingToken, phones: pairedPhones) { [weak self] phones in
                await self?.phonesChanged(phones)
            }
            await RemoteControlServer.shared.configure(config: cfg, webRemoteHTML: htmlData, tvStageHTML: tvHTMLData) { [weak self] cmd in
                await MainActor.run { self?.handleRemoteCommand(cmd) }
            }
            pushRemoteState(includeQueueAndLyrics: true)
        }
    }

    private func handleRemoteCommand(_ command: RemoteCommand) {
        switch command {
        case .play: engine.resume()
        case .pause: engine.pause()
        case .playPause: engine.togglePlayPause()
        case .next: engine.next()
        case .previous: engine.previous()
        case .seek(let t): engine.seek(to: t)
        case .setVolume(let v): engine.volume = Float(v)
        case .toggleShuffle: engine.toggleShuffle()
        case .cycleRepeat: engine.cycleRepeatMode()
        case .toggleLike:
            if let track = engine.currentTrack { toggleLike(track: track) }
        case .togglePrivateSession:
            isPrivateSession.toggle()
        case .setPlaybackRate(let r):
            engine.playbackRate = Float(r)
        case .playQueueIndex(let idx):
            engine.playQueueItem(at: idx)
        case .moveQueueItem(let from, let to):
            if from > engine.currentIndex, to > engine.currentIndex,
               from < engine.queue.count, to < engine.queue.count {
                engine.moveQueueItem(from: from, to: to)
                pushRemoteState(includeQueueAndLyrics: true)
            }
        case .removeQueueItem(let idx):
            if idx > engine.currentIndex, idx < engine.queue.count {
                engine.removeFromQueue(at: idx)
                pushRemoteState(includeQueueAndLyrics: true)
            }
        case .getQueue, .getLyrics, .getState:
            pushRemoteState(includeQueueAndLyrics: true)
        }
    }

    func pushRemoteState(includeQueueAndLyrics: Bool = false) {
        syncPartyQueue()
        guard RemoteControlConfig.allowed(saved: remoteServerEnabled) || isPartyActive else { return }
        let track = engine.currentTrack
        let repeatLabel: String = switch engine.repeatMode {
        case .off: "off"
        case .all: "all"
        case .one: "one"
        }
        let snap = RemotePlaybackSnapshot(
            trackId: track?.id,
            title: track?.title ?? String(localized: "Not Playing"),
            artist: track?.artistDisplay ?? "KresMusic",
            album: track?.album?.name,
            artworkURL: track?.highResArtworkURL?.absoluteString,
            isPlaying: engine.isPlaying,
            position: engine.position,
            duration: engine.duration,
            volume: Double(engine.volume),
            playbackRate: Double(engine.playbackRate),
            isShuffle: engine.isShuffleEnabled,
            repeatMode: repeatLabel,
            isPrivateSession: isPrivateSession,
            isLiked: track.map { isTrackLiked($0.id) } ?? false
        )
        let qIdx = engine.currentIndex
        // Queue edits arrive as plain state changes, so detect them here.
        let owners = party?.owners ?? [:]
        let queueKey = engine.queue.map(\.id) + [String(qIdx)] + owners.map { "\($0.key) \($0.value.id)" }.sorted()
        let q = includeQueueAndLyrics || queueKey != lastRemoteQueueKey ? engine.queue : nil
        if q != nil { lastRemoteQueueKey = queueKey }
        let lyr = includeQueueAndLyrics ? currentLyrics : nil
        Task {
            if let q {
                await RemoteControlServer.shared.updateQueue(q, currentIndex: qIdx, owners: owners)
            }
            if includeQueueAndLyrics {
                await RemoteControlServer.shared.updateLyrics(lyr)
            }
            await RemoteControlServer.shared.broadcastState(snap)
        }
    }

    // MARK: - Sleep Timer (Rust kres-audio)

    func setSleepTimer(selection: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        engine.sleepFadeGain = 1

        sleepTimerSelection = selection
        engine.pauseAtTrackEnd = selection == -1
        RustCoreBridge.shared.setSleepTimerSelection(selection)

        guard selection > 0 else {
            sleepTimerRemainingSecs = 0
            return
        }

        sleepTimerRemainingSecs = UInt64(selection * 60)
        sleepTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { break }
                guard self.engine.isPlaying else { continue }
                guard let tick = RustCoreBridge.shared.tickSleepTimerValues(elapsedMs: 500) else { break }
                if self.sleepTimerRemainingSecs != tick.remainingSecs {
                    self.sleepTimerRemainingSecs = tick.remainingSecs
                }

                if tick.shouldPause {
                    self.engine.pause()
                    self.engine.sleepFadeGain = 1
                    self.sleepTimerSelection = 0
                    self.sleepTimerRemainingSecs = 0
                    break
                } else {
                    self.engine.sleepFadeGain = tick.gain
                }
            }
        }
    }

    // MARK: - Lifecycle & Auth Sync

    func bootstrap() async {
        Self.surfaces?.start(appState: self)
        scheduleUpdateChecks()
        syncRemoteServer()
        Task { await refreshDiscordStatus() }
        // Replay and the history can name a file before Local Library has been opened.
        if AppFeature.localLibrary.isAvailable() {
            Task { _ = await RustCoreBridge.shared.listLocalTracksAsync() }
        }
        await restorePlayback()
        await syncAuthSnapshot()

        // Home starts at once with the saved session. Checking that session takes two requests, and the
        // answer matters to Home only when the saved one had gone stale.
        async let home: Void = loadHome()
        if isSignedIn {
            do {
                if let refreshed = try await YouTubeAuthManager.shared.refreshSession() {
                    accountInfo = refreshed
                    sessionExpired = false
                }
            } catch YouTubeAuthError.sessionExpired {
                sessionExpired = true
            } catch {
                // Keep saved session for transient network errors.
            }
            await syncAuthSnapshot()
            async let library: Void = loadUserLibrary()
            await home
            if homeSections.isEmpty { await loadHome() }
            await library
        }
        await home
    }

    func clearSessionExpired() {
        sessionExpired = false
    }

    func syncAuthSnapshot() async {
        isSignedIn = await YouTubeAuthManager.shared.isSignedIn
        accountInfo = await YouTubeAuthManager.shared.accountInfo()
        accounts = await YouTubeAuthManager.shared.allAccounts()
    }

    func completeSignIn(_ info: YouTubeAccountInfo) {
        Task {
            authErrorMessage = nil
            sessionExpired = false
            accountInfo = info
            isSignedIn = true
            accounts = await YouTubeAuthManager.shared.allAccounts()
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            await loadUserLibrary()
            await loadHome(force: true)
        }
    }

    func completeLogin(session: YouTubeSession) {
        Task {
            authErrorMessage = nil
            sessionExpired = false
            if let info = try? await YouTubeAuthManager.shared.signIn(
                cookie: session.cookie,
                authUser: session.authUser,
                pageId: session.pageId,
                dataSyncId: session.dataSyncId
            ) {
                accountInfo = info
            } else {
                await YouTubeAuthManager.shared.saveSession(session)
            }
            await syncAuthSnapshot()
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            await loadUserLibrary()
            await loadHome(force: true)
        }
    }

    /// Advanced User: paste a YouTube Music `Cookie` / `SAPISID` token directly in Settings
    /// to authenticate and immediately hydrate `likedTrackIds` (favorite songs) across the entire app.
    func signInWithDirectToken(
        cookie rawCookie: String,
        authUser: String = "0",
        pageId: String? = nil
    ) async throws -> (accountName: String, likedCount: Int) {
        authErrorMessage = nil
        let normalized = YouTubeAuthManager.normalizeCookieHeader(rawCookie)
        guard !normalized.isEmpty else {
            throw NSError(
                domain: "KresMusicAuth",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "Cookie validation failed.")]
            )
        }
        let cleanAuthUser = authUser.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPageId = pageId?.trimmingCharacters(in: .whitespacesAndNewlines)

        let info = try await YouTubeAuthManager.shared.signIn(
            cookie: normalized,
            authUser: cleanAuthUser.isEmpty ? "0" : cleanAuthUser,
            pageId: (cleanPageId?.isEmpty == false) ? cleanPageId : nil,
            dataSyncId: nil
        )
        accountInfo = info
        isSignedIn = true
        sessionExpired = false
        accounts = await YouTubeAuthManager.shared.allAccounts()

        await InnerTubeClient.shared.resetSessionCache()
        await StreamResolver.shared.clearCache()
        await loadUserLibrary()
        await libraryPagingTask?.value
        pushRemoteState()
        Task { await loadHome(force: true) }

        return (accountName: info.name, likedCount: likedTrackIds.count)
    }

    /// Re-fetches Liked Music immediately so newly favorited songs sync across the app.
    func syncFavoritesNow() async -> Int {
        guard isSignedIn else { return 0 }
        await loadUserLibrary()
        await libraryPagingTask?.value
        pushRemoteState()
        return likedTrackIds.count
    }

    func switchChannel(_ channel: YouTubeChannel, in account: YouTubeAccountInfo) {
        Task {
            isSwitchingAccount = true
            authErrorMessage = nil
            defer { isSwitchingAccount = false }
            do {
                let updated = try await YouTubeAuthManager.shared.switchChannel(
                    channelId: channel.id,
                    accountId: account.id
                )
                accountInfo = updated
                accounts = await YouTubeAuthManager.shared.allAccounts()
                isSignedIn = true
                await InnerTubeClient.shared.resetSessionCache()
                await StreamResolver.shared.clearCache()
                await loadUserLibrary()
                await loadHome(force: true)
            } catch {
                authErrorMessage = error.localizedDescription
            }
        }
    }

    func switchAccount(_ account: YouTubeAccountInfo) {
        Task {
            isSwitchingAccount = true
            authErrorMessage = nil
            defer { isSwitchingAccount = false }
            do {
                let updated = try await YouTubeAuthManager.shared.switchAccount(accountId: account.id)
                accountInfo = updated
                accounts = await YouTubeAuthManager.shared.allAccounts()
                isSignedIn = true
                await InnerTubeClient.shared.resetSessionCache()
                await StreamResolver.shared.clearCache()
                await loadUserLibrary()
                await loadHome(force: true)
            } catch {
                authErrorMessage = error.localizedDescription
            }
        }
    }

    func refreshAccountSession() {
        Task {
            isSwitchingAccount = true
            authErrorMessage = nil
            defer { isSwitchingAccount = false }
            do {
                if let updated = try await YouTubeAuthManager.shared.refreshSession() {
                    accountInfo = updated
                    sessionExpired = false
                }
                await syncAuthSnapshot()
                await loadUserLibrary()
            } catch YouTubeAuthError.sessionExpired {
                sessionExpired = true
                authErrorMessage = YouTubeAuthError.sessionExpired.errorDescription
            } catch {
                authErrorMessage = error.localizedDescription
            }
        }
    }

    func signOutGoogle(accountId: String? = nil) {
        Task {
            if let accountId {
                await YouTubeAuthManager.shared.signOut(accountId: accountId)
            } else {
                await YouTubeAuthManager.shared.signOutAll()
            }
            sessionExpired = false
            await syncAuthSnapshot()
            if !isSignedIn { turnOffSignedInFeatures() }
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            await loadUserLibrary()
            await loadHome(force: true)
        }
    }

    /// Signing out turns off what only a signed-in person can turn on; see `SettingsPage.needsSignIn`.
    private func turnOffSignedInFeatures() {
        lockScreenWallpaper = false
        remoteServerEnabled = false
        discordEnabled = false
        listenBrainzEnabled = false
        lastFmEnabled = false
    }

    // MARK: - Navigation

    func pageScrolled(to position: Double, furthest: Double) {
        pagePosition = position
        // The Mac keeps the long bar at every scroll position.
        let small = playerBarRule.scrolled(to: position, furthest: furthest) && SystemDevice.isTouch
        if small != isPlayerBarSmall { isPlayerBarSmall = small }
    }

    func showFullPlayerBar() {
        showFullPlayerBar(at: pagePosition)
    }

    private func showFullPlayerBar(at position: Double) {
        playerBarRule.reset(at: position)
        if isPlayerBarSmall { isPlayerBarSmall = false }
    }

    func navigate(to destination: SidebarDestination, recordHistory: Bool = true) {
        if recordHistory && !destination.isSamePage(as: selectedDestination) {
            navigationHistory.append(selectedDestination)
            navigationForwardHistory.removeAll()
            if navigationHistory.count > 25 {
                navigationHistory.removeFirst()
            }
        }
        selectedDestination = destination
        if recordHistory && destination == .search { searchFocusRequest &+= 1 }

        switch destination {
        case .playlist(let summary), .album(let summary):
            if activePlaylistDetail?.id != summary.browseId {
                loadCollectionDetail(summary)
            }
        case .artist(let summary):
            if activeArtistData?.summary.browseId != summary.browseId {
                loadArtistDetail(summary)
            }
        case .explore:
            if exploreSections.isEmpty {
                Task { await loadExplore() }
            }
        default:
            break
        }
    }

    func goBack() {
        guard let previous = navigationHistory.popLast() else { return }
        navigationForwardHistory.append(selectedDestination)
        navigate(to: previous, recordHistory: false)
    }

    func goForward() {
        guard let nextDest = navigationForwardHistory.popLast() else { return }
        navigationHistory.append(selectedDestination)
        navigate(to: nextDest, recordHistory: false)
    }

    func toggleSidePanel(_ mode: SidePanelMode, from button: CGPoint? = nil) {
        sidePanelButton = button
        if sidePanel == mode {
            sidePanel = nil
        } else {
            sidePanel = mode
        }
    }

    func openPlaylist(_ summary: PlaylistSummary) {
        if summary.browseId.hasPrefix("UC") {
            navigate(to: .artist(summary))
        } else if summary.isAlbum {
            navigate(to: .album(summary))
        } else {
            navigate(to: .playlist(summary))
        }
    }

    func openArtist(id: String?, name: String) {
        guard let id, !id.isEmpty else {
            navigate(to: .search)
            performImmediateSearch(name)
            return
        }
        let summary = PlaylistSummary(id: id, title: name, subtitle: "Artist", artworkURL: nil, isAlbum: false, browseId: id)
        navigate(to: .artist(summary))
    }

    private func loadCollectionDetail(_ summary: PlaylistSummary) {
        if isLoadingPlaylist && loadingPlaylistId == summary.browseId { return }
        collectionTask?.cancel()
        activePlaylistDetail = nil
        loadingPlaylistId = summary.browseId
        // Set before the task starts so the page never renders an empty "failed" state first.
        isLoadingPlaylist = true
        collectionTask = Task {
            defer {
                // A cancelled load was replaced; the replacement owns the flag.
                if !Task.isCancelled {
                    isLoadingPlaylist = false
                    loadingPlaylistId = nil
                }
            }
            if let detail = try? await InnerTubeClient.shared.browsePlaylist(id: summary.browseId),
               !Task.isCancelled {
                activePlaylistDetail = detail
                // The page is usable now; longer playlists keep growing below.
                isLoadingPlaylist = false
                loadingPlaylistId = nil
                let urls = detail.tracks.prefix(20).compactMap(\.mediumArtworkURL)
                async let artwork: Void = ImageCache.shared.prefetch(urls: urls, maxPixelSize: 128)
                _ = await InnerTubeClient.shared.loadRemainingPages(of: detail) { grown in
                    await MainActor.run {
                        if !Task.isCancelled { self.activePlaylistDetail = grown }
                    }
                }
                await artwork
            }
        }
    }

    private func loadArtistDetail(_ summary: PlaylistSummary) {
        if isLoadingArtist && loadingArtistId == summary.browseId { return }
        artistTask?.cancel()
        activeArtistData = nil
        loadingArtistId = summary.browseId
        // Set before the task starts so the page never renders an empty "failed" state first.
        isLoadingArtist = true
        artistTask = Task {
            defer {
                // A cancelled load was replaced; the replacement owns the flag.
                if !Task.isCancelled {
                    isLoadingArtist = false
                    loadingArtistId = nil
                }
            }
            async let detailReq = InnerTubeClient.shared.browsePlaylist(id: summary.browseId)
            async let albumsReq = InnerTubeClient.shared.search(query: summary.title, filter: .albums)
            let detail = (try? await detailReq) ?? PlaylistDetail(
                id: summary.browseId,
                title: summary.title,
                subtitle: summary.subtitle,
                artworkURL: summary.artworkURL
            )
            let albums = (try? await albumsReq)?.albums ?? []
            guard !Task.isCancelled else { return }
            activeArtistData = ArtistPageData(summary: summary, detail: detail, albums: albums)
            let trackURLs = detail.tracks.prefix(16).compactMap(\.mediumArtworkURL)
            let albumURLs = albums.prefix(8).compactMap(\.highResArtworkURL)
            await ImageCache.shared.prefetch(urls: trackURLs, maxPixelSize: 128)
            await ImageCache.shared.prefetch(urls: albumURLs, maxPixelSize: 512)
        }
    }

    // MARK: - Browse & Library

    func loadHome(force: Bool = false) async {
        if !force && (!homeSections.isEmpty || isLoadingHome) { return }
        isLoadingHome = true
        defer {
            isLoadingHome = false
            hasLoadedHome = true
        }
        let feed = HomeFeed(favorites: await songsToStartMixes())
        guard let sections = try? await feed.start() else { return }
        homeFeed = feed
        homeMoreTask?.cancel()
        homeMoreTask = nil
        homeMoreState = .ready
        homeSections = sections
        await prefetchCovers(of: sections)
    }

    /// Adds the next rows to Home. Safe to call often; the view does so near the end of the page.
    func loadMoreHome() {
        guard let feed = homeFeed, homeMoreTask == nil, homeMoreState != .finished else { return }
        homeMoreState = .ready
        homeMoreTask = Task {
            do {
                let rows = try await feed.more()
                guard !Task.isCancelled else { return }
                homeMoreTask = nil
                homeSections += rows
                if rows.isEmpty { homeMoreState = .finished }
                await prefetchCovers(of: rows)
            } catch {
                guard !Task.isCancelled else { return }
                homeMoreTask = nil
                homeMoreState = .failed
            }
        }
    }

    /// Liked songs and the ones played most, in a new order each time. A Private Session uses neither.
    private func songsToStartMixes() async -> [Track] {
        guard !isPrivateSession else { return [] }
        let played = await RustCoreBridge.shared.computeReplayAsync(days: 30)?.topTracks ?? []
        let mostPlayed = played.filter { $0.key.count == 11 }.map {
            Track(id: $0.key, title: $0.label, artists: $0.subtitle.map { [ArtistRef(name: $0)] } ?? [])
        }
        return Array((mostPlayed + (likedPlaylist?.tracks.prefix(60) ?? [])).shuffled().prefix(30))
    }

    private func prefetchCovers(of sections: [HomeSection]) async {
        let urls = Array(sections.prefix(4).flatMap { $0.items.prefix(6).compactMap(\.artworkURL) }.prefix(16))
        await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 320, maxConcurrent: 2)
    }

    func loadExplore(force: Bool = false) async {
        if !force && (!exploreSections.isEmpty || isLoadingExplore) { return }
        isLoadingExplore = true
        defer {
            isLoadingExplore = false
            hasLoadedExplore = true
        }
        if let sections = try? await InnerTubeClient.shared.explore() {
            exploreSections = sections
            let urls = Array(sections.prefix(4).flatMap { $0.items.prefix(6).compactMap(\.artworkURL) }.prefix(16))
            await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 512)
        }
    }

    /// Loads playlists and the first page of Liked Music; `libraryPagingTask` fetches the rest.
    func loadUserLibrary() async {
        libraryPagingTask?.cancel()
        libraryPagingTask = nil
        libraryLoadID += 1
        let loadID = libraryLoadID
        isLoadingLibrary = true
        defer {
            if loadID == libraryLoadID { isLoadingLibrary = false }
        }

        let signedIn = await YouTubeAuthManager.shared.isSignedIn
        let account = await YouTubeAuthManager.shared.accountInfo()
        guard loadID == libraryLoadID else { return }
        isSignedIn = signedIn
        let owner = signedIn ? account.map { "\($0.id)/\($0.activeChannelId ?? "")" } : nil
        if owner == nil || owner != libraryOwner {
            // Never show one account's library under another.
            userPlaylists = []
            likedPlaylist = nil
            likedTrackIds = []
            libraryOwner = owner
        }
        guard signedIn else { return }
        likeChangesSinceLoad = [:]

        async let playlistsRequest = InnerTubeClient.shared.userPlaylists()
        async let likedRequest = InnerTubeClient.shared.likedMusic()
        let playlists = try? await playlistsRequest
        let liked = try? await likedRequest
        guard loadID == libraryLoadID else { return }

        // A failed request keeps what is already on screen.
        if let playlists { userPlaylists = playlists }
        if let liked {
            showLikedMusic(liked, loadID: loadID)
            libraryPagingTask = Task {
                _ = await InnerTubeClient.shared.loadRemainingPages(of: liked) { grown in
                    await self.showLikedMusic(grown, loadID: loadID)
                }
            }
        }
        let urls = userPlaylists.prefix(12).compactMap(\.highResArtworkURL)
        await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 512)
    }

    private func showLikedMusic(_ detail: PlaylistDetail, loadID: Int) {
        guard loadID == libraryLoadID else { return }
        let isComplete = detail.continuation == nil
        // While refreshing, a partial list must not shrink the longer one on screen.
        if isComplete || detail.tracks.count >= (likedPlaylist?.tracks.count ?? 0) {
            likedPlaylist = detail
        }
        likedTrackIds = LikedSongs.merge(
            loaded: Set(detail.tracks.map(\.id)),
            isComplete: isComplete,
            previous: likedTrackIds,
            changedWhileLoading: likeChangesSinceLoad
        )
    }

    /// Refreshes whichever page is currently visible (triggered by Cmd+R or pull-to-refresh).
    func refreshCurrentPage() {
        switch selectedDestination {
        case .home:
            Task { await loadHome(force: true) }
        case .explore:
            Task { await loadExplore(force: true) }
        case .search:
            let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                performImmediateSearch()
            }
        case .library, .likedMusic:
            Task { await loadUserLibrary() }
        case .downloads, .localLibrary, .mediaServer, .replay:
            rustLibraryRefreshToken &+= 1
        case .party:
            Task { await refreshPartyNetwork() }
        case .playlist(let summary), .album(let summary):
            loadCollectionDetail(summary)
        case .artist(let summary):
            loadArtistDetail(summary)
        }
    }

    private static let dislikedStorageKey = "rush.dislikedTrackIds"

    func isTrackDisliked(_ trackId: String) -> Bool {
        let saved = UserDefaults.standard.stringArray(forKey: Self.dislikedStorageKey) ?? []
        return saved.contains(trackId)
    }

    func toggleDislike(track: Track) {
        var saved = Set(UserDefaults.standard.stringArray(forKey: Self.dislikedStorageKey) ?? [])
        let nowDisliked: Bool
        if saved.contains(track.id) {
            saved.remove(track.id)
            nowDisliked = false
        } else {
            saved.insert(track.id)
            nowDisliked = true
        }
        UserDefaults.standard.set(Array(saved).sorted(), forKey: Self.dislikedStorageKey)
        if nowDisliked, !track.isLocalFile, !track.isSubsonicTrack, isSignedIn {
            Task {
                try? await InnerTubeClient.shared.setLikeStatus(videoId: track.id, status: .dislike)
            }
        }
    }

    func isTrackLiked(_ trackId: String) -> Bool {
        likedTrackIds.contains(trackId)
    }

    func toggleLike(track: Track) {
        // A file on this device is not on YouTube, so there is nothing to like.
        guard !track.isLocalFile, !track.isSubsonicTrack else { return }
        guard isSignedIn else {
            showLoginSheet = true
            return
        }
        let currentlyLiked = likedTrackIds.contains(track.id)
        if currentlyLiked {
            likedTrackIds.remove(track.id)
        } else {
            likedTrackIds.insert(track.id)
        }
        likeChangesSinceLoad[track.id] = !currentlyLiked
        NowPlayingBridge.shared.updateLiked(!currentlyLiked)
        pushRemoteState()
        Task {
            do {
                try await InnerTubeClient.shared.setLikeStatus(
                    videoId: track.id,
                    status: currentlyLiked ? .indifferent : .like
                )
            } catch {
                // Revert optimistic update on failure
                if currentlyLiked {
                    likedTrackIds.insert(track.id)
                } else {
                    likedTrackIds.remove(track.id)
                }
                likeChangesSinceLoad[track.id] = currentlyLiked
                NowPlayingBridge.shared.updateLiked(currentlyLiked)
                pushRemoteState()
            }
        }
    }

    // MARK: - Search

    func updateSearchQuery(_ query: String) {
        // A field writes its text back on submit, which would bring the suggestions up again.
        guard query != searchQuery else { return }
        searchQuery = query
        searchTask?.cancel()
        searchError = nil
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = SearchResults()
            areSearchResultsStale = false
            searchSuggestions = []
            myMatches = []
            isSearching = false
            return
        }
        // Your own songs and searches need no network, so they answer at once.
        myMatches = songIndex.matches(trimmed)
        searchSuggestions = SearchRanking.suggestions(for: trimmed, uses: searchUses, online: [])
        let cached = showCachedResults(for: trimmed)
        // Set before the wait, so "No Results" never flashes while typing.
        isSearching = !cached
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            async let online = InnerTubeClient.shared.searchSuggestions(query: trimmed)
            if !cached {
                await loadSearchResults(for: trimmed)
            }
            let fetched = (try? await online) ?? []
            guard !Task.isCancelled else { return }
            searchSuggestions = SearchRanking.suggestions(for: trimmed, uses: searchUses, online: fetched)
        }
    }

    func performImmediateSearch(_ query: String? = nil) {
        if let query, query != searchQuery {
            searchQuery = query
        }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addRecentSearch(trimmed)
        searchTask?.cancel()
        searchSuggestions = []
        searchError = nil
        myMatches = songIndex.matches(trimmed)
        // Asked on purpose, so asked again even when the answer is already here.
        _ = showCachedResults(for: trimmed)
        isSearching = true
        searchTask = Task { await loadSearchResults(for: trimmed) }
    }

    private func searchKey(_ query: String) -> String {
        "\(searchFilter.rawValue)\n\(query.lowercased())"
    }

    /// Shows an answer already received. Without one, what is on screen stays, dimmed, until the new one.
    private func showCachedResults(for query: String) -> Bool {
        guard let cached = searchCache[searchKey(query)] else {
            areSearchResultsStale = !searchResults.isEmpty
            return false
        }
        searchResults = cached
        areSearchResultsStale = false
        return true
    }

    private func loadSearchResults(for query: String) async {
        let key = searchKey(query)
        defer {
            // A cancelled search was replaced; the replacement owns the flag.
            if !Task.isCancelled {
                isSearching = false
            }
        }
        do {
            let found = try await InnerTubeClient.shared.search(query: query, filter: searchFilter)
            guard !Task.isCancelled else { return }
            let res = SearchResults(
                tracks: SearchRanking.reordered(found.tracks, for: query, scores: songIndex.scores),
                albums: found.albums, playlists: found.playlists, artists: found.artists
            )
            searchResults = res
            areSearchResultsStale = false
            searchError = nil
            searchCache[key] = res
            searchCacheOrder.removeAll { $0 == key }
            searchCacheOrder.append(key)
            if searchCacheOrder.count > 20 {
                searchCache[searchCacheOrder.removeFirst()] = nil
            }
            await ImageCache.shared.prefetch(urls: res.tracks.prefix(12).compactMap(\.mediumArtworkURL), maxPixelSize: 128)
            await ImageCache.shared.prefetch(urls: res.albums.prefix(6).compactMap(\.highResArtworkURL), maxPixelSize: 512)
        } catch {
            guard !Task.isCancelled else { return }
            searchResults = SearchResults()
            areSearchResultsStale = false
            searchError = error.localizedDescription
        }
    }

    /// Reads what you have played, liked and downloaded, for the matches shown while typing.
    func refreshSongIndex() async {
        let plays = await RustCoreBridge.shared.recentPlaysAsync()
        let downloads = await RustCoreBridge.shared.listDownloadsAsync()
        let liked = likedPlaylist?.tracks ?? []
        // A song that is not from YouTube has no video id to play.
        let downloaded = downloads.filter { $0.trackId.count == 11 }.map {
            Self.knownSong(id: $0.trackId, title: $0.title, artist: nil, artists: $0.artistsJson)
        }
        let played = plays.filter { $0.trackId.count == 11 }
        songIndex = SongIndex(
            songs: liked + downloaded + played.map {
                Self.knownSong(id: $0.trackId, title: $0.title, artist: $0.artist, artists: nil)
            },
            plays: played.map { ($0.trackId, Date(timeIntervalSince1970: TimeInterval($0.startedAt))) },
            liked: likedTrackIds
        )
        myMatches = songIndex.matches(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func knownSong(id: String, title: String, artist: String?, artists json: String?) -> Track {
        let names = json.flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) }
            ?? json.flatMap { try? JSONDecoder().decode([ArtistRef].self, from: Data($0.utf8)).map(\.name) }
            ?? artist.map { [$0] } ?? []
        return Track(
            id: id, title: title, artists: names.map { ArtistRef(name: $0) },
            // Only names are kept, so the cover comes from the song's id.
            artworkURL: URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
        )
    }

    func addRecentSearch(_ query: String) {
        guard !isPrivateSession else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 12 {
            recentSearches = Array(recentSearches.prefix(12))
        }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")

        let kept = searchUses.keys.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? trimmed
        searchUses[kept] = Array(((searchUses[kept] ?? []) + [Date()]).suffix(20))
        if searchUses.count > 100, let oldest = searchUses.min(by: { ($0.value.last ?? .distantPast) < ($1.value.last ?? .distantPast) }) {
            searchUses[oldest.key] = nil
        }
        UserDefaults.standard.set(searchUses, forKey: "rush.searchUses")
    }

    func removeRecentSearch(_ query: String) {
        recentSearches.removeAll { $0 == query }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")
        searchUses = searchUses.filter { $0.key.caseInsensitiveCompare(query) != .orderedSame }
        UserDefaults.standard.set(searchUses, forKey: "rush.searchUses")
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
        UserDefaults.standard.removeObject(forKey: "rush.recentSearches")
        searchUses = [:]
        UserDefaults.standard.removeObject(forKey: "rush.searchUses")
    }

    // MARK: - Lyrics & Integrations

    func refreshLyrics() {
        guard let track = engine.currentTrack else { return }
        loadLyrics(for: track)
    }

    private func loadLyrics(for track: Track) {
        lyricsTask?.cancel()
        // Set before the task starts so "No Lyrics" never flashes between songs.
        isLoadingLyrics = true
        lyricsTask = Task {
            let doc = await LyricsRepository.shared.fetchLyrics(for: track, asksLyricsSites: asksLyricsSites)
            // A cancelled load was replaced; the replacement owns the flag.
            guard !Task.isCancelled else { return }
            isLoadingLyrics = false
            if engine.currentTrack?.id == track.id {
                currentLyrics = doc
                engine.updateSmartMixLyrics(currentTrackId: track.id, current: doc, nextTrackId: nil, next: nil)
                pushRemoteState(includeQueueAndLyrics: true)
            }
        }
    }

    private func reloadLyricsIfPrivacyChanged(from wasHidden: Bool) {
        // Going back to normal brings the better lyrics; what is already shown needs no hiding.
        if wasHidden && asksLyricsSites { refreshLyrics() }
    }

    func shareLyrics(line: Int?) {
        guard let track = engine.currentTrack, let doc = currentLyrics,
              let start = ((line ?? 0)..<max(line ?? 0, doc.lines.count)).first(where: { LyricSnippet.canPick($0, in: doc) })
                ?? doc.lines.indices.first(where: { LyricSnippet.canPick($0, in: doc) }),
              let snippet = LyricSnippet(line: start, in: doc) else { return }
        lyricShare = LyricShareRequest(track: track, document: doc, snippet: snippet, palette: palette)
    }

    // MARK: - Karaoke

    func startKaraoke() {
        guard !isKaraokeActive else { return }
        // The song has one singer at a time, and that one is on the big screen.
        guard !isPartyStageOpen else { return openPartyStage() }
        isKaraokeActive = true
        Self.surfaces?.lyricsChanged(appState: self)
        engine.dspSettings.reducesVocals = true
    }

    func stopKaraoke() {
        guard isKaraokeActive else { return }
        isKaraokeActive = false
        Self.surfaces?.lyricsChanged(appState: self)
        engine.dspSettings.reducesVocals = false
        engine.dspSettings.keyShift = 0
        singing.end()
    }

    // MARK: - The queue of the last launch

    private func restorePlayback() async {
        let last = await PlaybackStore.shared.load()
        if let last, engine.restore(last.queue, at: last.spot), let track = engine.currentTrack {
            loadPalette(for: track)
            loadLyrics(for: track)
        }
        hasRestoredPlayback = true
    }

    /// Called about once a second while a song plays. The queue can be long, so it is written only
    /// after it changed. A Private Session leaves no trace.
    private func savePlayback() {
        guard hasRestoredPlayback, !isPrivateSession else { return }
        let spot = engine.savedSpot
        let isNewQueue = savedQueueRevision != engine.queueRevision
        guard isNewQueue || savedSpot?.isWorthReplacing(with: spot) ?? true else { return }
        savedSpot = spot
        savedQueueRevision = engine.queueRevision
        let queue = isNewQueue ? engine.savedQueue : nil
        let revision = engine.queueRevision
        Task(priority: .utility) { await PlaybackStore.shared.save(queue: queue, revision: revision, spot: spot) }
    }

    // MARK: - Listening history

    /// False when the history could not be deleted.
    func clearListeningHistory() async -> Bool {
        // The song playing now would otherwise be written right after.
        playTracker.restartCounting(isPlaying: engine.isPlaying)
        let isCleared = await RustCoreBridge.shared.clearHistoryAsync()
        clearRecentSearches()
        songIndex = SongIndex()
        myMatches = []
        searchCache = [:]
        searchCacheOrder = []
        rustLibraryRefreshToken &+= 1
        return isCleared
    }

    // MARK: - Updates

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Looks once at launch and then daily, for people who never quit the app.
    private func scheduleUpdateChecks() {
        updateTask?.cancel()
        guard checksForUpdates else {
            availableUpdate = nil
            return
        }
        updateTask = Task { [weak self] in
            while !Task.isCancelled {
                if let release = try? await UpdateChecker().newerRelease(than: Self.version),
                   release.version != UserDefaults.standard.string(forKey: "rush.dismissedUpdate") {
                    self?.availableUpdate = release
                }
                try? await Task.sleep(for: .seconds(24 * 60 * 60))
            }
        }
    }

    /// The person asked, so an update they dismissed is shown again.
    func checkForUpdatesNow() async throws -> AppRelease? {
        availableUpdate = try await UpdateChecker().newerRelease(than: Self.version)
        return availableUpdate
    }

    func dismissUpdate() {
        UserDefaults.standard.set(availableUpdate?.version, forKey: "rush.dismissedUpdate")
        availableUpdate = nil
    }

    func refreshDiscordStatus() async {
        guard AppFeature.discord.isAvailable() else { return }
        discordConnected = await DiscordIPCClient.shared.checkLocalDiscordAvailable(applicationId: discordAppId)
    }

    private func flushTrackedPlay() {
        guard let play = playTracker.finish(isPrivate: isPrivateSession, isParty: isPartyActive) else { return }
        Task {
            await RustCoreBridge.shared.recordPlayAsync(
                trackId: play.track.id,
                source: play.track.isLocalFile ? "local" : (play.track.isSubsonicTrack ? "subsonic" : "ytmusic"),
                title: play.track.title,
                artist: play.track.artistDisplay,
                album: play.track.album?.name,
                listenedMs: play.listenedMs,
                completed: play.completed,
                privateSession: false
            )
        }
    }

    private func beginTrackedPlay(_ track: Track) {
        playTracker.begin(track, isPlaying: engine.isPlaying, isPrivate: isPrivateSession, isParty: isPartyActive)
    }

    /// Repeat-one replays count as separate plays without reloading lyrics or notifying again.
    private func handleTrackRepeated() {
        flushTrackedPlay()
        if let track = engine.currentTrack { beginTrackedPlay(track) }
    }

    private func handleSleepAtTrackEnd() {
        _ = RustCoreBridge.shared.sleepTimerOnTrackEnded()
        sleepTimerSelection = 0
        sleepTimerRemainingSecs = 0
    }

    private func handleTrackChanged(_ track: Track?) {
        flushTrackedPlay()

        currentLyrics = nil
        lyricsOffsetSeconds = defaultLyricsOffsetSeconds
        lyricsTask?.cancel()
        paletteTask?.cancel()

        guard let track else {
            isLoadingLyrics = false
            palette = .default
            pushRemoteState(includeQueueAndLyrics: true)
            return
        }

        beginTrackedPlay(track)

        let notifEnabled = trackNotificationsEnabled && !isPrivateSession && AppFeature.songNotifications.isAvailable()
        Task {
            await PlaybackNotificationService.shared.notifyTrackChanged(track, enabled: notifEnabled)
        }
        loadPalette(for: track)
        loadLyrics(for: track)
        pushRemoteState(includeQueueAndLyrics: true)
    }

    private func loadPalette(for track: Track) {
        paletteTask?.cancel()
        paletteTask = Task {
            let extracted = await ArtworkColorExtractor.shared.palette(for: track.mediumArtworkURL ?? track.highResArtworkURL)
            guard !Task.isCancelled && engine.currentTrack?.id == track.id else { return }
            palette = extracted
        }
    }

    private func handlePlaybackStateChanged(track: Track?, isPlaying: Bool, position: TimeInterval, duration: TimeInterval) {
        Self.surfaces?.songChanged(appState: self)
        pushRemoteState(includeQueueAndLyrics: false)
        savePlayback()

        if let track, playTracker.track?.id == track.id {
            playTracker.update(duration: duration, isPlaying: isPlaying, isPrivate: isPrivateSession, isParty: isPartyActive)
        }

        let privateMode = isPrivateSession
        let dEnabled = discordEnabled && !privateMode && AppFeature.discord.isAvailable()
        let dAppId = discordAppId
        let dStatusDisplay = discordStatusDisplay
        let isPartySong = isPartyActive || playTracker.isPartySong
        let lbEnabled = listenBrainzEnabled && !privateMode && !isPartySong
        let lbToken = listenBrainzToken
        let lfEnabled = lastFmEnabled && !privateMode && !isPartySong
        let lfKey = lastFmApiKey
        let lfSecret = lastFmApiSecret
        let lfSession = lastFmSessionKey

        let anyIntegrationActive = dEnabled || lbEnabled || lfEnabled
        guard anyIntegrationActive || hadActiveIntegrations else { return }
        hadActiveIntegrations = anyIntegrationActive

        // Cancel superseded presence updates so slow IPC/network never builds an unbounded Task chain.
        integrationsTask?.cancel()
        integrationsTask = Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return }
            await DiscordIPCClient.shared.updatePresence(
                track: track,
                isPlaying: isPlaying,
                position: position,
                duration: duration,
                enabled: dEnabled,
                applicationId: dAppId,
                statusDisplay: dStatusDisplay
            )
            guard !Task.isCancelled else { return }
            await ScrobbleService.shared.onPlaybackStateChanged(
                track: track,
                isPlaying: isPlaying,
                duration: duration,
                listenBrainzEnabled: lbEnabled,
                listenBrainzToken: lbToken,
                lastFmEnabled: lfEnabled,
                lastFmApiKey: lfKey,
                lastFmApiSecret: lfSecret,
                lastFmSessionKey: lfSession
            )
        }
    }

    func syncIntegrations() {
        handlePlaybackStateChanged(
            track: engine.currentTrack,
            isPlaying: engine.isPlaying,
            position: engine.position,
            duration: engine.duration
        )
    }
}
