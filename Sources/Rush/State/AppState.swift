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
    case playlist(PlaylistSummary)
    case album(PlaylistSummary)
    case artist(PlaylistSummary)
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

struct ArtistPageData: Sendable, Hashable {
    let summary: PlaylistSummary
    let detail: PlaylistDetail
    let albums: [PlaylistSummary]
}

@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    let engine = DualDeckAudioEngine.shared

    // Navigation & Chrome
    var selectedDestination: SidebarDestination = .home
    var navigationHistory: [SidebarDestination] = []
    var navigationForwardHistory: [SidebarDestination] = []
    var isNowPlayingExpanded: Bool = false
    var nowPlayingPane: SidePanelMode = .lyrics
    var sidePanel: SidePanelMode? = nil
    var showQueuePopover: Bool = false
    var showAccountSwitcher: Bool = false
    var showLoginSheet: Bool = false
    var showAudioLabsSheet: Bool = false
    var showTrackInfoSheet: Bool = false
    var trackInfoTarget: Track? = nil
    var isMiniPlayerVisible: Bool = false

    var palette: ArtworkPalette = .default

    // Browse Data
    var homeSections: [HomeSection] = []
    var isLoadingHome: Bool = false
    var exploreSections: [HomeSection] = []
    var isLoadingExplore: Bool = false
    var recentsAsList: Bool {
        didSet { UserDefaults.standard.set(recentsAsList, forKey: "rush.recentsAsList") }
    }

    // Account & Auth
    var isSignedIn: Bool = false
    var accountInfo: YouTubeAccountInfo?
    var accounts: [YouTubeAccountInfo] = []
    var isSwitchingAccount: Bool = false
    var authErrorMessage: String?

    // Library & Collections
    var userPlaylists: [PlaylistSummary] = []
    var pinnedPlaylistIds: [String] = [] {
        didSet { UserDefaults.standard.set(pinnedPlaylistIds, forKey: "rush.pinnedPlaylistIds") }
    }
    var likedPlaylist: PlaylistDetail?
    var likedTrackIds: Set<String> = []
    var isLoadingLibrary: Bool = false
    var activePlaylistDetail: PlaylistDetail?
    var isLoadingPlaylist: Bool = false
    var activeArtistData: ArtistPageData?
    var isLoadingArtist: Bool = false
    var librarySortMode: LibrarySortMode = .defaultOrder

    // Search
    var searchQuery: String = ""
    var searchFilter: SearchFilter = .all
    var searchSuggestions: [String] = []
    var searchResults: SearchResults = SearchResults()
    var isSearching: Bool = false
    var recentSearches: [String] = []

    // Lyrics
    var currentLyrics: LyricDocument?
    var isLoadingLyrics: Bool = false
    var lyricsOffsetSeconds: Double = 0.0
    var defaultLyricsOffsetSeconds: Double {
        didSet { UserDefaults.standard.set(defaultLyricsOffsetSeconds, forKey: "rush.defaultLyricsOffset") }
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
            UserDefaults.standard.set(remotePairingToken, forKey: "rush.remoteToken")
            let tok = remotePairingToken
            Task { await RemoteControlServer.shared.updateToken(tok) }
        }
    }
    var remoteLANIP: String? = nil

    // Integrations Settings
    var discordEnabled: Bool {
        didSet {
            UserDefaults.standard.set(discordEnabled, forKey: "rush.discordEnabled")
            syncIntegrations()
        }
    }
    var discordAppId: String {
        didSet { UserDefaults.standard.set(discordAppId, forKey: "rush.discordAppId") }
    }
    var discordConnected: Bool = false

    var listenBrainzEnabled: Bool {
        didSet { UserDefaults.standard.set(listenBrainzEnabled, forKey: "rush.lbEnabled") }
    }
    var listenBrainzToken: String {
        didSet { KeychainStore.saveString(listenBrainzToken, forAccount: "rush.lbToken") }
    }

    var lastFmEnabled: Bool {
        didSet { UserDefaults.standard.set(lastFmEnabled, forKey: "rush.lastfmEnabled") }
    }
    var lastFmApiKey: String {
        didSet { KeychainStore.saveString(lastFmApiKey, forAccount: "rush.lastfmKey") }
    }
    var lastFmApiSecret: String {
        didSet { KeychainStore.saveString(lastFmApiSecret, forAccount: "rush.lastfmSecret") }
    }
    var lastFmSessionKey: String {
        didSet { KeychainStore.saveString(lastFmSessionKey, forAccount: "rush.lastfmSession") }
    }
    var lastFmUsername: String {
        didSet { UserDefaults.standard.set(lastFmUsername, forKey: "rush.lastfmUser") }
    }

    private var searchTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var collectionTask: Task<Void, Never>?
    private var artistTask: Task<Void, Never>?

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

    var orderedSidebarPlaylists: [PlaylistSummary] {
        let pinnedSet = Set(pinnedPlaylistIds)
        let pinned = pinnedPlaylistIds.compactMap { pid in userPlaylists.first(where: { $0.id == pid }) }
        let rest = userPlaylists.filter { !pinnedSet.contains($0.id) }
        return pinned + rest
    }

    func openTrackInfo(_ track: Track?) {
        guard let track = track ?? engine.currentTrack else { return }
        trackInfoTarget = track
        showTrackInfoSheet = true
    }

    var sortedUserPlaylists: [PlaylistSummary] {
        switch librarySortMode {
        case .defaultOrder:
            return userPlaylists
        case .titleAZ:
            return userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .titleZA:
            return userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }

    var remoteWebURLString: String {
        var comps = URLComponents()
        comps.scheme = "http"
        comps.host = remoteServerAllowLAN ? (remoteLANIP ?? "127.0.0.1") : "127.0.0.1"
        comps.port = 26369
        comps.path = "/"
        if remoteServerAllowLAN {
            comps.queryItems = [URLQueryItem(name: "token", value: remotePairingToken)]
        }
        return comps.string ?? ""
    }

    init() {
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

        self.trackNotificationsEnabled = UserDefaults.standard.bool(forKey: "rush.trackNotifications")
        self.showMenuBarExtra = UserDefaults.standard.object(forKey: "rush.showMenuBarExtra") as? Bool ?? true
        self.remoteServerEnabled = UserDefaults.standard.bool(forKey: "rush.remoteEnabled")
        self.remoteServerAllowLAN = UserDefaults.standard.bool(forKey: "rush.remoteAllowLAN")
        self.remotePairingToken = UserDefaults.standard.string(forKey: "rush.remoteToken") ?? RemoteControlServer.generateToken()

        self.discordEnabled = UserDefaults.standard.bool(forKey: "rush.discordEnabled")
        self.discordAppId = UserDefaults.standard.string(forKey: "rush.discordAppId") ?? DiscordIPCClient.defaultApplicationId
        self.listenBrainzEnabled = UserDefaults.standard.bool(forKey: "rush.lbEnabled")
        self.listenBrainzToken = KeychainStore.loadString(forAccount: "rush.lbToken") ?? ""
        self.lastFmEnabled = UserDefaults.standard.bool(forKey: "rush.lastfmEnabled")
        self.lastFmApiKey = KeychainStore.loadString(forAccount: "rush.lastfmKey") ?? ""
        self.lastFmApiSecret = KeychainStore.loadString(forAccount: "rush.lastfmSecret") ?? ""
        self.lastFmSessionKey = KeychainStore.loadString(forAccount: "rush.lastfmSession") ?? ""
        self.lastFmUsername = UserDefaults.standard.string(forKey: "rush.lastfmUser") ?? ""

        engine.onTrackChanged = { [weak self] track in
            self?.handleTrackChanged(track)
        }
        engine.onPlaybackStateChanged = { [weak self] track, isPlaying, pos, dur in
            self?.handlePlaybackStateChanged(track: track, isPlaying: isPlaying, position: pos, duration: dur)
        }

        Task {
            await bootstrap()
        }
    }

    // MARK: - Mini Player & Web Remote

    func toggleMiniPlayer() {
        MiniPlayerWindowController.shared.toggle(appState: self)
    }

    func regenerateRemoteToken() {
        remotePairingToken = RemoteControlServer.generateToken()
    }

    func syncRemoteServer() {
        let cfg = RemoteControlConfig(
            isEnabled: remoteServerEnabled,
            allowLAN: remoteServerAllowLAN,
            port: 26369,
            pairingToken: remotePairingToken
        )
        let htmlData = loadBundledWebRemoteHTML()
        Task {
            remoteLANIP = await RemoteControlServer.shared.localLANIPAddress()
            await RemoteControlServer.shared.configure(config: cfg, webRemoteHTML: htmlData) { [weak self] cmd in
                await MainActor.run { self?.handleRemoteCommand(cmd) }
            }
            pushRemoteState()
        }
    }

    private func loadBundledWebRemoteHTML() -> Data? {
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "WebRemote"),
           let data = try? Data(contentsOf: url) {
            return data
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("WebRemote/index.html")
        return try? Data(contentsOf: devPath)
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
            if idx >= 0 && idx < engine.queue.count {
                engine.play(track: engine.queue[idx], inQueue: engine.queue)
            }
        case .getQueue, .getLyrics, .getState:
            pushRemoteState()
        }
    }

    private func pushRemoteState() {
        guard remoteServerEnabled else { return }
        let track = engine.currentTrack
        let repeatLabel: String = switch engine.repeatMode {
        case .off: "off"
        case .all: "all"
        case .one: "one"
        }
        let snap = RemotePlaybackSnapshot(
            trackId: track?.id,
            title: track?.title ?? "Not Playing",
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
        let q = engine.queue
        let qIdx = engine.currentIndex
        let lyr = currentLyrics
        Task {
            await RemoteControlServer.shared.updateQueue(q, currentIndex: qIdx)
            await RemoteControlServer.shared.updateLyrics(lyr)
            await RemoteControlServer.shared.broadcastState(snap)
        }
    }

    // MARK: - Lifecycle & Auth Sync

    func bootstrap() async {
        ShortcutManager.shared.registerHandlers(appState: self)
        syncRemoteServer()
        await syncAuthSnapshot()
        if isSignedIn {
            if let refreshed = try? await YouTubeAuthManager.shared.refreshSession() {
                accountInfo = refreshed
            }
            await syncAuthSnapshot()
        }
        await refreshDiscordStatus()
        await loadHome()
        if isSignedIn {
            await loadUserLibrary()
        }
    }

    func syncAuthSnapshot() async {
        isSignedIn = await YouTubeAuthManager.shared.isSignedIn
        accountInfo = await YouTubeAuthManager.shared.accountInfo()
        accounts = await YouTubeAuthManager.shared.allAccounts()
    }

    func completeSignIn(_ info: YouTubeAccountInfo) {
        Task {
            authErrorMessage = nil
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
                userInfo: [NSLocalizedDescriptionKey: "Paste a valid YouTube Music Cookie header (must contain SAPISID or __Secure-3PAPISID)."]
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
        accounts = await YouTubeAuthManager.shared.allAccounts()

        await InnerTubeClient.shared.resetSessionCache()
        await StreamResolver.shared.clearCache()
        await loadUserLibrary()
        pushRemoteState()
        Task { await loadHome(force: true) }

        return (accountName: info.name, likedCount: likedTrackIds.count)
    }

    /// Re-fetches Liked Music immediately so newly favorited songs sync across the app.
    func syncFavoritesNow() async -> Int {
        guard isSignedIn else { return 0 }
        await loadUserLibrary()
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
                }
                await syncAuthSnapshot()
                await loadUserLibrary()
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
            await syncAuthSnapshot()
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            if !isSignedIn {
                userPlaylists = []
                likedPlaylist = nil
                likedTrackIds = []
            } else {
                await loadUserLibrary()
            }
            await loadHome(force: true)
        }
    }

    // MARK: - Navigation

    func navigate(to destination: SidebarDestination, recordHistory: Bool = true) {
        if recordHistory && destination != selectedDestination {
            navigationHistory.append(selectedDestination)
            navigationForwardHistory.removeAll()
            if navigationHistory.count > 25 {
                navigationHistory.removeFirst()
            }
        }
        selectedDestination = destination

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

    func toggleSidePanel(_ mode: SidePanelMode) {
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
        collectionTask?.cancel()
        activePlaylistDetail = nil
        collectionTask = Task {
            isLoadingPlaylist = true
            defer { isLoadingPlaylist = false }
            if let detail = try? await InnerTubeClient.shared.browsePlaylist(id: summary.browseId),
               !Task.isCancelled {
                activePlaylistDetail = detail
                let urls = detail.tracks.prefix(24).compactMap(\.mediumArtworkURL)
                await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 128)
            }
        }
    }

    private func loadArtistDetail(_ summary: PlaylistSummary) {
        artistTask?.cancel()
        activeArtistData = nil
        artistTask = Task {
            isLoadingArtist = true
            defer { isLoadingArtist = false }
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
            let urls = detail.tracks.prefix(20).compactMap(\.mediumArtworkURL) + albums.prefix(12).compactMap(\.highResArtworkURL)
            await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 256)
        }
    }

    // MARK: - Browse & Library

    func loadHome(force: Bool = false) async {
        if !force && !homeSections.isEmpty { return }
        isLoadingHome = true
        defer { isLoadingHome = false }
        if let sections = try? await InnerTubeClient.shared.home() {
            homeSections = sections
            let urls = sections.flatMap { $0.items.prefix(10).compactMap(\.artworkURL) }
            await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 256)
        }
    }

    func loadExplore(force: Bool = false) async {
        if !force && !exploreSections.isEmpty { return }
        isLoadingExplore = true
        defer { isLoadingExplore = false }
        if let sections = try? await InnerTubeClient.shared.explore() {
            exploreSections = sections
            let urls = sections.flatMap { $0.items.prefix(10).compactMap(\.artworkURL) }
            await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 256)
        }
    }

    func loadUserLibrary() async {
        isLoadingLibrary = true
        defer { isLoadingLibrary = false }
        isSignedIn = await YouTubeAuthManager.shared.isSignedIn
        guard isSignedIn else {
            userPlaylists = []
            likedPlaylist = nil
            likedTrackIds = []
            return
        }
        async let playlists = InnerTubeClient.shared.userPlaylists()
        async let liked = InnerTubeClient.shared.likedMusic()
        userPlaylists = (try? await playlists) ?? []
        let likedDetail = try? await liked
        likedPlaylist = likedDetail
        likedTrackIds = Set(likedDetail?.tracks.map(\.id) ?? [])
        let urls = userPlaylists.prefix(16).compactMap(\.highResArtworkURL)
        await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 256)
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
        case .playlist(let summary), .album(let summary):
            loadCollectionDetail(summary)
        case .artist(let summary):
            loadArtistDetail(summary)
        }
    }

    func isTrackLiked(_ trackId: String) -> Bool {
        likedTrackIds.contains(trackId)
    }

    func toggleLike(track: Track) {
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
                pushRemoteState()
            }
        }
    }

    // MARK: - Search

    func updateSearchQuery(_ query: String) {
        searchQuery = query
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchSuggestions = []
            searchResults = SearchResults()
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            isSearching = true
            async let suggestions = InnerTubeClient.shared.searchSuggestions(query: trimmed)
            async let results = InnerTubeClient.shared.search(query: trimmed, filter: searchFilter)
            searchSuggestions = (try? await suggestions) ?? []
            if !Task.isCancelled {
                let res = (try? await results) ?? SearchResults()
                searchResults = res
                isSearching = false
                let urls = res.tracks.prefix(12).compactMap(\.mediumArtworkURL)
                    + res.albums.prefix(8).compactMap(\.highResArtworkURL)
                await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 256)
            }
        }
    }

    func performImmediateSearch(_ query: String? = nil) {
        if let query { searchQuery = query }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addRecentSearch(trimmed)
        searchTask?.cancel()
        searchTask = Task {
            isSearching = true
            defer { isSearching = false }
            let res = (try? await InnerTubeClient.shared.search(query: trimmed, filter: searchFilter)) ?? SearchResults()
            if !Task.isCancelled {
                searchResults = res
            }
        }
    }

    func addRecentSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 12 {
            recentSearches = Array(recentSearches.prefix(12))
        }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")
    }

    func removeRecentSearch(_ query: String) {
        recentSearches.removeAll { $0 == query }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
        UserDefaults.standard.removeObject(forKey: "rush.recentSearches")
    }

    // MARK: - Lyrics & Integrations

    func refreshLyrics() {
        guard let track = engine.currentTrack else { return }
        lyricsTask?.cancel()
        lyricsTask = Task {
            isLoadingLyrics = true
            defer { isLoadingLyrics = false }
            let doc = await LyricsRepository.shared.fetchLyrics(for: track)
            if !Task.isCancelled && engine.currentTrack?.id == track.id {
                currentLyrics = doc
                pushRemoteState()
            }
        }
    }

    func refreshDiscordStatus() async {
        discordConnected = await DiscordIPCClient.shared.checkLocalDiscordAvailable(applicationId: discordAppId)
    }

    private func handleTrackChanged(_ track: Track?) {
        currentLyrics = nil
        lyricsOffsetSeconds = defaultLyricsOffsetSeconds
        lyricsTask?.cancel()
        guard let track else {
            palette = .default
            pushRemoteState()
            return
        }
        let notifEnabled = trackNotificationsEnabled
        Task {
            await PlaybackNotificationService.shared.notifyTrackChanged(track, enabled: notifEnabled)
        }
        Task {
            palette = await ArtworkColorExtractor.shared.palette(for: track.highResArtworkURL)
        }
        lyricsTask = Task {
            isLoadingLyrics = true
            defer { isLoadingLyrics = false }
            let doc = await LyricsRepository.shared.fetchLyrics(for: track)
            if !Task.isCancelled && engine.currentTrack?.id == track.id {
                currentLyrics = doc
                pushRemoteState()
            }
        }
        pushRemoteState()
    }

    private func handlePlaybackStateChanged(track: Track?, isPlaying: Bool, position: TimeInterval, duration: TimeInterval) {
        pushRemoteState()

        let privateMode = isPrivateSession
        let dEnabled = discordEnabled && !privateMode
        let dAppId = discordAppId
        let lbEnabled = listenBrainzEnabled && !privateMode
        let lbToken = listenBrainzToken
        let lfEnabled = lastFmEnabled && !privateMode
        let lfKey = lastFmApiKey
        let lfSecret = lastFmApiSecret
        let lfSession = lastFmSessionKey

        Task.detached(priority: .utility) {
            await DiscordIPCClient.shared.updatePresence(
                track: track,
                isPlaying: isPlaying,
                position: position,
                duration: duration,
                enabled: dEnabled,
                applicationId: dAppId
            )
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

    private func syncIntegrations() {
        handlePlaybackStateChanged(
            track: engine.currentTrack,
            isPlaying: engine.isPlaying,
            position: engine.position,
            duration: engine.duration
        )
    }
}
