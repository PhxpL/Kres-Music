import Accessibility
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
        case (.playlist(let lhs), .playlist(let rhs)),
             (.album(let lhs), .album(let rhs)),
             (.artist(let lhs), .artist(let rhs)):
            return lhs.browseId == rhs.browseId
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

/// Scoped per-track UI state so track/play/like updates only invalidate rows for affected track IDs.
@MainActor
@Observable
final class TrackRowUIState {
    let trackId: String
    var isCurrent: Bool
    var isPlaying: Bool
    var isLiked: Bool

    init(trackId: String, isCurrent: Bool, isPlaying: Bool, isLiked: Bool) {
        self.trackId = trackId
        self.isCurrent = isCurrent
        self.isPlaying = isPlaying
        self.isLiked = isLiked
    }
}

@MainActor
@Observable
final class AppState {
    static let shared = AppState()
    /// Set before the app starts. Stays empty on a phone.
    static var surfaces: (any AppSurfaces)?

    let engine = DualDeckAudioEngine.shared
    @ObservationIgnored var integrationsTask: Task<Void, Never>?
    let supportLinks: SupportLinks
    let extras: ExtraSettings
    let powerAndData: PowerAndDataSaver
    var isBatterySaverActive: Bool { powerAndData.isBatterySaverActive }
    var isDataSaverActive: Bool { powerAndData.isDataSaverActive }
    var requestedSettingsPage: SettingsPage?
    let singing = SingingSession()

    // Navigation & Chrome
    var selectedDestination: SidebarDestination = .home {
        didSet { if selectedDestination != oldValue { showFullPlayerBar(at: 0) } }
    }
    var isPlayerBarSmall = false
    @ObservationIgnored var playerBarRule = ScrollShrinkRule()
    @ObservationIgnored var pagePosition = 0.0
    var navigationHistory: [SidebarDestination] = []
    var navigationForwardHistory: [SidebarDestination] = []
    var isNowPlayingExpanded: Bool = false {
        didSet { if !isNowPlayingExpanded && isCoverLyricsFullScreen { isCoverLyricsFullScreen = false } }
    }
    /// Pure Zen Full-Screen mode inside Now Playing: folds away all chrome/controls, leaving only Cover + Lyrics (Esc exits).
    var isCoverLyricsFullScreen: Bool = false
    var nowPlayingPane = NowPlayingPane(saved: UserDefaults.standard.string(forKey: "rush.nowPlayingPane")) {
        didSet { UserDefaults.standard.set(nowPlayingPane.rawValue, forKey: "rush.nowPlayingPane") }
    }
    var sidePanel: SidePanelMode?
    var sidePanelButton: CGPoint?
    var showAccountSwitcher: Bool = false
    var showLoginSheet: Bool = false
    var showSpotifyLoginSheet: Bool = false
    var showAudioLabsSheet: Bool = false
    var showImportSheet: Bool = false
    var showTrackInfoSheet: Bool = false
    var trackInfoTarget: Track?
    var actionNotice: ActionNotice?
    var dataSaverNotice: DataSaverNotice?
    var isMiniPlayerVisible: Bool = false
    var isQuickSearchVisible: Bool = false
    var isSongRecognitionVisible: Bool = false
    var rustLibraryRefreshToken: Int = 0
    var sleepTimerSelection: Int = 0 // 0=Off, 15/30/60=minutes, -1=EndOfTrack
    var sleepTimerRemainingSecs: UInt64 = 0

    var palette: ArtworkPalette = .default
    var accent: Color { followsSongColor ? palette.accent : RushTheme.playingAccent }
    var onAccent: Color { followsSongColor ? palette.onAccent : .white }
    var accentFill: Color { followsSongColor ? palette.accentFill : ArtworkPalette.default.accentFill }
    var followsSongColor: Bool { songReactiveBackdropEnabled && engine.currentTrack != nil && windowMaterialMode != .solid }

    // Browse Data
    var homeSections: [HomeSection] = []
    var isLoadingHome: Bool = false
    var hasLoadedHome: Bool = false
    var homeMoreState = HomeMoreState.ready
    var exploreSections: [HomeSection] = []
    var isLoadingExplore: Bool = false
    var hasLoadedExplore: Bool = false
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
    var isSpotifyConnected: Bool = false
    var spotifyDisplayName: String? = nil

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
    var likedTrackIds: Set<String> = [] {
        didSet {
            syncTrackRowLikedState(previous: oldValue, current: likedTrackIds)
        }
    }
    var dislikedTrackIds: Set<String>
    var isLoadingLibrary: Bool = false
    var activePlaylistDetail: PlaylistDetail?
    var isLoadingPlaylist: Bool = false
    var activeArtistData: ArtistPageData?
    var isLoadingArtist: Bool = false
    var librarySortMode: LibrarySortMode = .defaultOrder {
        didSet { rebuildSortedPlaylistsCache() }
    }
    var orderedSidebarPlaylists: [PlaylistSummary] = []
    var sortedUserPlaylists: [PlaylistSummary] = []

    // Search
    var searchQuery: String = ""
    var searchFilter: SearchFilter = .all
    var searchSuggestions: [String] = []
    var searchResults: SearchResults = SearchResults()
    var searchError: String?
    var resolvedLinkBanner: String?
    var isSearching: Bool = false
    var recentSearches: [String] = []
    var myMatches: [Track] = []
    var areSearchResultsStale = false
    @ObservationIgnored var songIndex = SongIndex()
    @ObservationIgnored var searchCache: [String: SearchResults] = [:]
    @ObservationIgnored var searchCacheOrder: [String] = []
    @ObservationIgnored var searchUses: [String: [Date]] =
        (UserDefaults.standard.dictionary(forKey: "rush.searchUses") as? [String: [Date]]) ?? [:]
    var searchFocusRequest = 0

    // Lyrics
    var currentLyrics: LyricDocument?
    var activeLyricLineIndex: Int?
    let lyricExtras = LyricExtras()
    var isLoadingLyrics: Bool = false
    var lyricsOffsetSeconds: Double = 0.0
    var sungOffsetSeconds: Double { lyricsOffsetSeconds - (engine.dspSettings.keyShift == 0 ? 0 : 0.12) }
    var defaultLyricsOffsetSeconds: Double {
        didSet {
            guard defaultLyricsOffsetSeconds != oldValue else { return }
            UserDefaults.standard.set(defaultLyricsOffsetSeconds, forKey: "rush.defaultLyricsOffset")
            lyricsOffsetSeconds = defaultLyricsOffsetSeconds
        }
    }
    var lyricShare: LyricShareRequest?
    var isKaraokeActive = false

    // Lock Screen, Setup & Notch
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
    let setupFlow = SetupFlowStore()
    let customization = FeatureCustomizationStore()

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

    var subsonicConfig: SubsonicServerConfig? = nil

    // Appearance & Liquid Glass Optical Tuning
    var uiDensity: UIDensity {
        didSet { UserDefaults.standard.set(uiDensity.rawValue, forKey: UIDensity.storageKey) }
    }
    var glassTintLevel: Double {
        didSet { UserDefaults.standard.set(glassTintLevel, forKey: "rush.glassTintLevel") }
    }
    var windowMaterialMode: WindowMaterialMode {
        didSet {
            UserDefaults.standard.set(windowMaterialMode.rawValue, forKey: WindowMaterialMode.storageKey)
            let legacyEnabled = windowMaterialMode != .solid
            if UserDefaults.standard.object(forKey: WindowMaterialMode.legacyTranslucentKey) as? Bool != legacyEnabled {
                UserDefaults.standard.set(legacyEnabled, forKey: WindowMaterialMode.legacyTranslucentKey)
            }
        }
    }
    var windowMaterialSmartAuto: Bool {
        didSet { UserDefaults.standard.set(windowMaterialSmartAuto, forKey: WindowMaterialMode.smartAutoStorageKey) }
    }
    /// Compatibility wrapper synced with `windowMaterialMode != .solid`.
    var translucentWindowEnabled: Bool {
        get { windowMaterialMode != .solid }
        set { windowMaterialMode = newValue ? .chromeGlass : .solid }
    }
    func effectiveWindowMaterialMode(reduceTransparency: Bool) -> WindowMaterialMode {
        windowMaterialMode.effectiveMode(
            reduceTransparency: reduceTransparency,
            batterySaver: isBatterySaverActive,
            isAppActive: AppFocusObserver.shared.isAppActive,
            smartAuto: windowMaterialSmartAuto,
            isAvailable: AppFeature.seeThroughWindow.isAvailable()
        )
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
    var hidesLyricsLookups: Bool {
        didSet {
            UserDefaults.standard.set(hidesLyricsLookups, forKey: "rush.hidesLyricsLookups")
            reloadLyricsIfPrivacyChanged(from: isPrivateSession && oldValue)
        }
    }
    var asksLyricsSites: Bool { !(isPrivateSession && hidesLyricsLookups) }
    /// Finding one gives Apple the title and artist, so a strict Private Session does without.
    /// Also disabled in Battery Saver and Data Saver modes.
    var showsMovingCovers: Bool {
        movingCoversEnabled && asksLyricsSites && !isBatterySaverActive && !isDataSaverActive
    }
    var movingCoversEnabled = UserDefaults.standard.object(forKey: "rush.movingCovers") as? Bool ?? true {
        didSet { UserDefaults.standard.set(movingCoversEnabled, forKey: "rush.movingCovers") }
    }

    var availableUpdate: AppRelease?
    var checksForUpdates: Bool {
        didSet { UserDefaults.standard.set(checksForUpdates, forKey: "rush.checksForUpdates"); scheduleUpdateChecks() }
    }
    var trackNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(trackNotificationsEnabled, forKey: "rush.trackNotifications")
            if trackNotificationsEnabled { Task { _ = await PlaybackNotificationService.shared.requestAuthorizationIfNeeded() } }
        }
    }
    var showMenuBarExtra: Bool { didSet { UserDefaults.standard.set(showMenuBarExtra, forKey: "rush.showMenuBarExtra") } }
    var keepScreenOnInNowPlaying: Bool {
        didSet { UserDefaults.standard.set(keepScreenOnInNowPlaying, forKey: "rush.keepScreenOnInNowPlaying") }
    }
    var showStatsForNerds: Bool { didSet { UserDefaults.standard.set(showStatsForNerds, forKey: "rush.showStatsForNerds") } }
    var showQueueHistory: Bool { didSet { UserDefaults.standard.set(showQueueHistory, forKey: "rush.showQueueHistory") } }
    var filterNonMusicLocalAudio: Bool {
        didSet { UserDefaults.standard.set(filterNonMusicLocalAudio, forKey: "rush.filterNonMusicLocalAudio") }
    }
    var remoteServerEnabled: Bool {
        didSet { UserDefaults.standard.set(remoteServerEnabled, forKey: "rush.remoteEnabled"); syncRemoteServer() }
    }
    var remoteServerAllowLAN: Bool {
        didSet { UserDefaults.standard.set(remoteServerAllowLAN, forKey: "rush.remoteAllowLAN"); syncRemoteServer() }
    }
    var remotePairingToken: String {
        didSet {
            guard remotePairingToken != oldValue else { return }
            let tok = remotePairingToken
            if !isHydratingSecrets {
                Task.detached(priority: .utility) { KeychainStore.saveString(tok, forAccount: "rush.remoteToken") }
            }
            Task { await RemoteControlServer.shared.updatePIN(tok) }
        }
    }
    var remoteLANIP: String?
    var pairedPhones: [PairedPhone] = []
    var pairingCode: String?

    // Party Mode (AppState+Party.swift)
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
            if discordEnabled { Task { await refreshDiscordStatus() } } else { discordConnected = false }
        }
    }
    var discordAppId: String {
        didSet {
            UserDefaults.standard.set(discordAppId, forKey: "rush.discordAppId")
            syncIntegrations()
            if discordEnabled { Task { await refreshDiscordStatus() } }
        }
    }
    var discordStatusDisplay: DiscordStatusDisplay {
        didSet { UserDefaults.standard.set(discordStatusDisplay.rawValue, forKey: "rush.discordStatusDisplay"); syncIntegrations() }
    }
    var discordConnected: Bool = false
    var listenBrainzEnabled: Bool { didSet { UserDefaults.standard.set(listenBrainzEnabled, forKey: "rush.lbEnabled") } }
    var listenBrainzToken: String {
        didSet {
            guard !isHydratingSecrets, listenBrainzToken != oldValue else { return }
            let value = listenBrainzToken
            Task.detached(priority: .utility) { KeychainStore.saveString(value, forAccount: "rush.lbToken") }
        }
    }
    var lastFmEnabled: Bool { didSet { UserDefaults.standard.set(lastFmEnabled, forKey: "rush.lastfmEnabled") } }
    var lastFmApiKey: String {
        didSet {
            guard !isHydratingSecrets, lastFmApiKey != oldValue else { return }
            let value = lastFmApiKey
            Task.detached(priority: .utility) { KeychainStore.saveString(value, forAccount: "rush.lastfmKey") }
        }
    }
    var lastFmApiSecret: String {
        didSet {
            guard !isHydratingSecrets, lastFmApiSecret != oldValue else { return }
            let value = lastFmApiSecret
            Task.detached(priority: .utility) { KeychainStore.saveString(value, forAccount: "rush.lastfmSecret") }
        }
    }
    var lastFmSessionKey: String {
        didSet {
            guard !isHydratingSecrets, lastFmSessionKey != oldValue else { return }
            let value = lastFmSessionKey
            Task.detached(priority: .utility) { KeychainStore.saveString(value, forAccount: "rush.lastfmSession") }
        }
    }
    var lastFmUsername: String { didSet { UserDefaults.standard.set(lastFmUsername, forKey: "rush.lastfmUser") } }

    @ObservationIgnored var searchTask: Task<Void, Never>?
    @ObservationIgnored var updateTask: Task<Void, Never>?
    @ObservationIgnored var lyricsTask: Task<Void, Never>?
    @ObservationIgnored var nextLyricsPrefetchTask: Task<Void, Never>?
    @ObservationIgnored var nextLyricsPrefetchTrackId: String?
    @ObservationIgnored var paletteTask: Task<Void, Never>?
    @ObservationIgnored var homeFeed: HomeFeed?
    @ObservationIgnored var homeMoreTask: Task<Void, Never>?
    @ObservationIgnored var homeMoreToken: UInt64 = 0
    @ObservationIgnored var homeLoadID: UInt64 = 0
    @ObservationIgnored var authGeneration: UInt64 = 0
    @ObservationIgnored var authCacheAccountId: String?
    @ObservationIgnored var authSwitchGeneration: UInt64 = 0
    @ObservationIgnored var collectionTask: Task<Void, Never>?
    @ObservationIgnored var artistTask: Task<Void, Never>?
    @ObservationIgnored var collectionDetailCache: [String: (detail: PlaylistDetail, loadedAt: Date)] = [:]
    @ObservationIgnored var artistDetailCache: [String: (data: ArtistPageData, loadedAt: Date)] = [:]
    @ObservationIgnored var sleepTimerTask: Task<Void, Never>?
    @ObservationIgnored var loadingPlaylistId: String?
    @ObservationIgnored var loadingArtistId: String?
    @ObservationIgnored var libraryPagingTask: Task<Void, Never>?
    @ObservationIgnored var libraryLoadID = 0
    @ObservationIgnored var libraryOwner: String?
    @ObservationIgnored var likeChangesSinceLoad: [String: Bool] = [:]
    @ObservationIgnored var lastRemoteQueueKey: [String] = []
    @ObservationIgnored var remoteSyncTask: Task<Void, Never>?
    @ObservationIgnored var hadActiveIntegrations: Bool = false
    @ObservationIgnored var playTracker = PlayTracker()
    @ObservationIgnored var isHydratingSecrets: Bool = false
    @ObservationIgnored var hasRestoredPlayback = false
    @ObservationIgnored var savedQueueRevision: UInt64?
    @ObservationIgnored var savedSpot: SavedSpot?
    @ObservationIgnored private var trackRowStates: [String: TrackRowUIState] = [:]
    @ObservationIgnored private var trackRowStateOrder: [String] = []
    @ObservationIgnored static let trackRowStateCapacity = 512
    @ObservationIgnored private var rowStateCurrentTrackId: String?
    @ObservationIgnored private var rowStateIsPlaying: Bool = false
    @ObservationIgnored private var rowStateLikedIds: Set<String> = []
    @ObservationIgnored var trackRowObservationTask: Task<Void, Never>?

    init() {
        let supportLinks = SupportLinks()
        self.supportLinks = supportLinks
        extras = ExtraSettings()
        powerAndData = PowerAndDataSaver()
        MusicPulse.shared.follow(extras)
        _ = RustCoreBridge.shared
        let savedOffset = UserDefaults.standard.double(forKey: "rush.defaultLyricsOffset")
        self.recentsAsList = UserDefaults.standard.object(forKey: "rush.recentsAsList") as? Bool ?? true
        self.recentSearches = UserDefaults.standard.stringArray(forKey: "rush.recentSearches") ?? []
        self.pinnedPlaylistIds = UserDefaults.standard.stringArray(forKey: "rush.pinnedPlaylistIds") ?? []
        self.dislikedTrackIds = Set(UserDefaults.standard.stringArray(forKey: Self.dislikedStorageKey) ?? [])
        self.defaultLyricsOffsetSeconds = savedOffset
        self.lyricsOffsetSeconds = savedOffset
        self.uiDensity = UIDensity.loadInitial()
        self.glassTintLevel = UserDefaults.standard.object(forKey: "rush.glassTintLevel") as? Double ?? RustGlassMaterial.defaultGlassTint
        self.windowMaterialMode = WindowMaterialMode.loadInitial()
        self.windowMaterialSmartAuto = UserDefaults.standard.object(forKey: WindowMaterialMode.smartAutoStorageKey) as? Bool ?? true
        self.songReactiveBackdropEnabled = UserDefaults.standard.object(forKey: "rush.songReactiveBackdrop") as? Bool ?? true
        self.backdropTransparency = UserDefaults.standard.object(forKey: "rush.backdropTransparency") as? Double ?? 0.42
        self.reduceTransparencyOverride = UserDefaults.standard.bool(forKey: "rush.reduceTransparency")
        self.reduceMotionOverride = UserDefaults.standard.bool(forKey: "rush.reduceMotion")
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

        engine.dataSaverEnabled = powerAndData.isDataSaverActive
        powerAndData.onChange = { [weak self] in
            guard let self else { return }
            self.engine.dataSaverEnabled = self.powerAndData.isDataSaverActive
            if !self.powerAndData.isDataSaverActive && self.dataSaverNotice != nil {
                self.dataSaverNotice = nil
            }
        }
        powerAndData.onDataSaverAutoActivated = { [weak self] isHotspot in
            guard let self else { return }
            let notice = DataSaverNotice(isHotspot: isHotspot)
            self.dataSaverNotice = notice
            AccessibilityNotification.Announcement("\(notice.title). \(notice.subtitle)").post()
        }

        rowStateCurrentTrackId = engine.currentTrack?.id
        rowStateIsPlaying = engine.isPlaying
        rowStateLikedIds = likedTrackIds
        wireEngineCallbacks()
        startTrackRowObservations()
        Task { [weak self] in
            async let subsonic = Task.detached(priority: .utility) { SubsonicStore.load() }.value
            await self?.hydrateKeychainSecrets()
            if let loadedSubsonic = await subsonic, let self, self.subsonicConfig == nil {
                self.subsonicConfig = loadedSubsonic
            }
        }
        Task { await bootstrap() }
    }
}

// MARK: - Navigation & Chrome Helpers

extension AppState {
    var canGoBack: Bool { !navigationHistory.isEmpty }
    var canGoForward: Bool { !navigationForwardHistory.isEmpty }

    func enterCoverLyricsFullScreen() {
        nowPlayingPane = .lyrics
        isNowPlayingExpanded = true
        isCoverLyricsFullScreen = true
    }

    func exitCoverLyricsFullScreen() {
        isCoverLyricsFullScreen = false
    }

    func openTrackInfo(_ track: Track?) {
        guard let track = track ?? engine.currentTrack else { return }
        trackInfoTarget = track
        showTrackInfoSheet = true
    }

    func pageScrolled(to position: Double, furthest: Double) {
        pagePosition = position
        _ = playerBarRule.scrolled(to: position, furthest: furthest)
        if isPlayerBarSmall { isPlayerBarSmall = false }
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
            if navigationHistory.count > 25 { navigationHistory.removeFirst() }
        }
        selectedDestination = destination
        if recordHistory && destination == .search { searchFocusRequest &+= 1 }

        switch destination {
        case .playlist(let summary), .album(let summary):
            if activePlaylistDetail?.id != summary.browseId { loadCollectionDetail(summary) }
        case .artist(let summary):
            if activeArtistData?.summary.browseId != summary.browseId { loadArtistDetail(summary) }
        case .explore:
            if exploreSections.isEmpty { Task { await loadExplore() } }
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
        sidePanel = (sidePanel == mode) ? nil : mode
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
}

// MARK: - Scoped Track Row UI State

extension AppState {
    var cachedTrackRowStateCount: Int { trackRowStates.count }

    /// Returns a per-track observable state object without subscribing the caller to `engine` or `likedTrackIds`.
    func trackRowState(for trackId: String) -> TrackRowUIState {
        if let existing = trackRowStates[trackId] {
            return existing
        }
        let isCurrent = rowStateCurrentTrackId == trackId
        let state = TrackRowUIState(
            trackId: trackId,
            isCurrent: isCurrent,
            isPlaying: isCurrent && rowStateIsPlaying,
            isLiked: rowStateLikedIds.contains(trackId)
        )
        trackRowStates[trackId] = state
        trackRowStateOrder.append(trackId)
        while trackRowStateOrder.count > Self.trackRowStateCapacity {
            let evicted = trackRowStateOrder.removeFirst()
            trackRowStates.removeValue(forKey: evicted)
        }
        return state
    }

    func startTrackRowObservations() {
        trackRowObservationTask?.cancel()
        let engine = self.engine
        trackRowObservationTask = Task { @MainActor [weak self] in
            for await snapshot in Observations({ (trackId: engine.currentTrack?.id, isPlaying: engine.isPlaying) }) {
                guard let self else { break }
                self.syncTrackRowPlaybackState(currentTrackId: snapshot.trackId, isPlaying: snapshot.isPlaying)
            }
        }
    }

    func syncTrackRowPlaybackState(currentTrackId: String?, isPlaying: Bool) {
        let oldId = rowStateCurrentTrackId
        let oldPlaying = rowStateIsPlaying
        guard oldId != currentTrackId || oldPlaying != isPlaying else { return }

        rowStateCurrentTrackId = currentTrackId
        rowStateIsPlaying = isPlaying

        if oldId != currentTrackId {
            if let oldId, let oldState = trackRowStates[oldId] {
                if oldState.isCurrent { oldState.isCurrent = false }
                if oldState.isPlaying { oldState.isPlaying = false }
            }
            if let currentTrackId, let newState = trackRowStates[currentTrackId] {
                if !newState.isCurrent { newState.isCurrent = true }
                if newState.isPlaying != isPlaying { newState.isPlaying = isPlaying }
            }
        } else if let currentTrackId, let currentState = trackRowStates[currentTrackId] {
            if currentState.isPlaying != isPlaying {
                currentState.isPlaying = isPlaying
            }
        }
    }

    private func syncTrackRowLikedState(previous: Set<String>, current: Set<String>) {
        guard previous != current else { return }
        rowStateLikedIds = current
        for entry in trackRowStates.values {
            let nowLiked = current.contains(entry.trackId)
            if entry.isLiked != nowLiked {
                entry.isLiked = nowLiked
            }
        }
    }
}
