import Foundation
import RushCore

extension AppState {
    // MARK: - Subsonic & Updates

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

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Looks once at launch and then daily, for people who never quit the app.
    func scheduleUpdateChecks() {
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

    func checkForUpdatesNow() async throws -> AppRelease? {
        availableUpdate = try await UpdateChecker().newerRelease(than: Self.version)
        return availableUpdate
    }

    func dismissUpdate() {
        UserDefaults.standard.set(availableUpdate?.version, forKey: "rush.dismissedUpdate")
        availableUpdate = nil
    }

    // MARK: - Lifecycle & Auth Sync

    private static let sessionFreshnessInterval: TimeInterval = 15 * 60

    func bootstrap() async {
        powerAndData.start()
        Self.surfaces?.start(appState: self)
        scheduleUpdateChecks()
        syncRemoteServer()
        Task { await refreshDiscordStatus() }
        if AppFeature.localLibrary.isAvailable() {
            Task { _ = await RustCoreBridge.shared.listLocalTracksAsync() }
        }

        // Restore playback and Spotify status in parallel with reading auth + warming cached Home.
        async let playback: Void = restorePlayback()
        async let spotify: Void = syncSpotifySnapshot()
        let auth = await fetchAndApplyAuthSnapshot()
        let switchGen = authSwitchGeneration

        // Home starts immediately while cached Home warm-up, auth refresh (only if stale), and library load run concurrently.
        async let cacheWarm: Void = warmHomeCacheIfNeeded(auth: auth, switchGeneration: switchGen)
        async let home: Void = loadHome()
        if auth.isSignedIn {
            async let libraryRefresh: Void = refreshSessionIfStaleAndLoadLibrary(from: auth)
            _ = await (home, libraryRefresh, cacheWarm)
        } else {
            _ = await (home, cacheWarm)
        }
        _ = await (playback, spotify)
    }

    private func warmHomeCacheIfNeeded(auth: YouTubeAuthSnapshot, switchGeneration: UInt64) async {
        guard homeSections.isEmpty else { return }
        guard let cached = await HomeFeedCache.shared.load(
            accountId: auth.cacheAccountId,
            authGeneration: auth.authGeneration
        ) else { return }
        if homeSections.isEmpty && authSwitchGeneration == switchGeneration {
            homeSections = cached
        }
    }

    func syncSpotifySnapshot() async {
        let snapshot = await SpotifyAuthManager.shared.snapshot()
        if isSpotifyConnected != snapshot.isConnected { isSpotifyConnected = snapshot.isConnected }
        if spotifyDisplayName != snapshot.displayName { spotifyDisplayName = snapshot.displayName }
    }

    func signOutSpotify() async {
        await SpotifyAuthManager.shared.signOut()
        isSpotifyConnected = false
        spotifyDisplayName = nil
    }

    private func refreshSessionIfStaleAndLoadLibrary(from auth: YouTubeAuthSnapshot) async {
        let isFresh = auth.accountInfo?.lastValidatedAt.map {
            Date().timeIntervalSince($0) < Self.sessionFreshnessInterval
        } ?? false
        var latestAuth = auth
        if !isFresh {
            let startAccountId = auth.cacheAccountId
            do {
                if try await YouTubeAuthManager.shared.refreshSession() != nil {
                    let refreshed = await YouTubeAuthManager.shared.snapshot()
                    if refreshed.cacheAccountId == startAccountId {
                        applyAuthSnapshot(refreshed)
                        latestAuth = refreshed
                    }
                    if sessionExpired { sessionExpired = false }
                }
            } catch YouTubeAuthError.sessionExpired {
                if !sessionExpired { sessionExpired = true }
            } catch {
                // Keep saved session for transient network errors.
            }
        }
        await loadUserLibrary(auth: latestAuth)
    }

    func hydrateKeychainSecrets() async {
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

    func clearSessionExpired() {
        if sessionExpired { sessionExpired = false }
    }

    func syncAuthSnapshot() async {
        _ = await fetchAndApplyAuthSnapshot()
    }

    @discardableResult
    func fetchAndApplyAuthSnapshot() async -> YouTubeAuthSnapshot {
        let snapshot = await YouTubeAuthManager.shared.snapshot()
        applyAuthSnapshot(snapshot)
        return snapshot
    }

    func applyAuthSnapshot(_ snapshot: YouTubeAuthSnapshot) {
        if isSignedIn != snapshot.isSignedIn { isSignedIn = snapshot.isSignedIn }
        if accountInfo != snapshot.accountInfo { accountInfo = snapshot.accountInfo }
        if accounts != snapshot.accounts { accounts = snapshot.accounts }
        authGeneration = snapshot.authGeneration
        authCacheAccountId = snapshot.cacheAccountId
    }

    func resetHomeStateForAuthChange() {
        authSwitchGeneration &+= 1
        homeLoadID &+= 1
        homeMoreToken &+= 1
        homeMoreTask?.cancel()
        homeMoreTask = nil
        homeFeed = nil
        if !homeSections.isEmpty { homeSections = [] }
        if hasLoadedHome { hasLoadedHome = false }
        if isLoadingHome { isLoadingHome = false }
        if homeMoreState != .ready { homeMoreState = .ready }
    }

    func completeSignIn(_ info: YouTubeAccountInfo) {
        Task {
            authErrorMessage = nil
            if sessionExpired { sessionExpired = false }
            await HomeFeedCache.shared.wipe()
            resetHomeStateForAuthChange()
            let auth = await fetchAndApplyAuthSnapshot()
            if accountInfo != info { accountInfo = info }
            if !isSignedIn { isSignedIn = true }
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            async let library: Void = loadUserLibrary(auth: auth)
            async let home: Void = loadHome(force: true)
            _ = await (library, home)
        }
    }

    func completeLogin(session: YouTubeSession) {
        Task {
            authErrorMessage = nil
            if sessionExpired { sessionExpired = false }
            if let info = try? await YouTubeAuthManager.shared.signIn(
                cookie: session.cookie,
                authUser: session.authUser,
                pageId: session.pageId,
                dataSyncId: session.dataSyncId
            ) {
                if accountInfo != info { accountInfo = info }
            } else {
                await YouTubeAuthManager.shared.saveSession(session)
            }
            await HomeFeedCache.shared.wipe()
            resetHomeStateForAuthChange()
            let auth = await fetchAndApplyAuthSnapshot()
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            async let library: Void = loadUserLibrary(auth: auth)
            async let home: Void = loadHome(force: true)
            _ = await (library, home)
        }
    }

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
        await HomeFeedCache.shared.wipe()
        resetHomeStateForAuthChange()
        if sessionExpired { sessionExpired = false }
        let auth = await fetchAndApplyAuthSnapshot()

        await InnerTubeClient.shared.resetSessionCache()
        await StreamResolver.shared.clearCache()
        await loadUserLibrary(auth: auth)
        await libraryPagingTask?.value
        pushRemoteState()
        Task { await loadHome(force: true) }

        return (accountName: info.name, likedCount: likedTrackIds.count)
    }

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
                _ = try await YouTubeAuthManager.shared.switchChannel(
                    channelId: channel.id,
                    accountId: account.id
                )
                await HomeFeedCache.shared.wipe()
                resetHomeStateForAuthChange()
                let auth = await fetchAndApplyAuthSnapshot()
                await InnerTubeClient.shared.resetSessionCache()
                await StreamResolver.shared.clearCache()
                async let library: Void = loadUserLibrary(auth: auth)
                async let home: Void = loadHome(force: true)
                _ = await (library, home)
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
                _ = try await YouTubeAuthManager.shared.switchAccount(accountId: account.id)
                await HomeFeedCache.shared.wipe()
                resetHomeStateForAuthChange()
                let auth = await fetchAndApplyAuthSnapshot()
                await InnerTubeClient.shared.resetSessionCache()
                await StreamResolver.shared.clearCache()
                async let library: Void = loadUserLibrary(auth: auth)
                async let home: Void = loadHome(force: true)
                _ = await (library, home)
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
                if try await YouTubeAuthManager.shared.refreshSession() != nil {
                    if sessionExpired { sessionExpired = false }
                }
                let auth = await fetchAndApplyAuthSnapshot()
                await loadUserLibrary(auth: auth)
            } catch YouTubeAuthError.sessionExpired {
                if !sessionExpired { sessionExpired = true }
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
            await HomeFeedCache.shared.wipe()
            resetHomeStateForAuthChange()
            if sessionExpired { sessionExpired = false }
            let auth = await fetchAndApplyAuthSnapshot()
            if !auth.isSignedIn { turnOffSignedInFeatures() }
            await InnerTubeClient.shared.resetSessionCache()
            await StreamResolver.shared.clearCache()
            async let library: Void = loadUserLibrary(auth: auth)
            async let home: Void = loadHome(force: true)
            _ = await (library, home)
        }
    }

    /// Resets non-secret preferences to defaults while keeping accounts, playlists, history, and downloads.
    func resetSettingsOnly() {
        customization.resetAll()

        powerAndData.batterySaverAutoEnabled = true
        powerAndData.batterySaverManual = false
        powerAndData.dataSaverAutoEnabled = true
        powerAndData.dataSaverManual = false

        extras.visualizer = .off
        extras.coverStyle = .cover
        extras.record = .black
        extras.lockScreenClock = .standard
        extras.lockScreenVisualizer = .off
        extras.trackpadBass = false
        extras.trackpadBassStrength = 0.6
        extras.isPetVisible = false
        extras.petSkin = .cream
        extras.petSize = 1
        extras.petName = ""
        extras.karaokeScoring = false
        extras.karaokeDuet = false

        glassTintLevel = RustGlassMaterial.defaultGlassTint
        windowMaterialMode = .chromeGlass
        windowMaterialSmartAuto = true
        songReactiveBackdropEnabled = true
        backdropTransparency = 0.42
        reduceTransparencyOverride = false
        reduceMotionOverride = false
        movingCoversEnabled = true
        defaultLyricsOffsetSeconds = 0.0
        hidesLyricsLookups = false
        checksForUpdates = true
        trackNotificationsEnabled = false
        showMenuBarExtra = true
        keepScreenOnInNowPlaying = false
        showStatsForNerds = true
        showQueueHistory = true
        filterNonMusicLocalAudio = false
        recentsAsList = true
        nowPlayingPane = .cover
        lockScreenWallpaper = false
        lockScreenStyle = LockScreenStyle(saved: nil)
        lockScreenButtons = true
        lockScreenStaysOn = false
        isNotchPlayerEnabled = false
        notchShowsLyrics = true
        notchShowsArtwork = true
        notchShowsEqualizer = true
        notchHideInFullScreen = true

        engine.audioQuality = .high
        engine.crossfadeSeconds = 0
        engine.playbackRate = 1.0
        engine.isSmoothVolumeEnabled = false
        engine.isSponsorBlockEnabled = false
        engine.isSkipDislikedEnabled = false
        engine.dolbyAtmosMode = .automatic
        engine.isAutoPlayEnabled = true
        engine.loudnessNormalization = true
        engine.skipSilence = false
        engine.fadeOutOnPause = true
        engine.noRepeatInSession = false
        UserDefaults.standard.removeObject(forKey: PlayerTimeDisplayMode.storageKey)
    }

    /// Resets preferences, signs out YouTube and Spotify, wipes cached feeds, and clears listening history.
    func resetAllAppData() async {
        resetSettingsOnly()
        await YouTubeAuthManager.shared.signOutAll()
        await signOutSpotify()
        await HomeFeedCache.shared.wipe()
        await TrackMomentsStore.shared.wipeAll()
        await QueueSnapshotStore.shared.wipeAll()
        resetHomeStateForAuthChange()
        if sessionExpired { sessionExpired = false }
        let auth = await fetchAndApplyAuthSnapshot()
        turnOffSignedInFeatures()
        userPlaylists = []
        likedPlaylist = nil
        likedTrackIds = []
        dislikedTrackIds = []
        UserDefaults.standard.removeObject(forKey: Self.dislikedStorageKey)
        pinnedPlaylistIds = []
        await InnerTubeClient.shared.resetSessionCache()
        await StreamResolver.shared.clearCache()
        _ = await clearListeningHistory()
        await loadUserLibrary(auth: auth)
        await loadHome(force: true)
    }

    private func turnOffSignedInFeatures() {
        lockScreenWallpaper = false
        remoteServerEnabled = false
        discordEnabled = false
        listenBrainzEnabled = false
        lastFmEnabled = false
    }

    // MARK: - Mini Player & Web Remote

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

    func toggleMiniPlayer() {
        Self.surfaces?.toggleMiniPlayer(appState: self)
    }

    func regenerateRemoteToken() {
        remotePairingToken = RemoteControlServer.generateToken()
    }

    func offerPairingCodes() async {
        while !Task.isCancelled {
            pairingCode = await RemoteControlServer.shared.offerPairingCode()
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
        if wasPaired, pairingCode != nil {
            pairingCode = await RemoteControlServer.shared.offerPairingCode()
        }
    }

    func syncRemoteServer() {
        guard AppFeature.phoneRemote.isAvailable() || AppFeature.party.isAvailable() else { return }
        let previous = remoteSyncTask
        remoteSyncTask = Task { [weak self] in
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
        case .seek(let target): engine.seek(to: target)
        case .setVolume(let level): engine.volume = Float(level)
        case .setPlaybackRate(let rate): engine.playbackRate = Float(rate)
        default: handleModeOrQueueRemoteCommand(command)
        }
    }

    private func handleModeOrQueueRemoteCommand(_ command: RemoteCommand) {
        switch command {
        case .toggleShuffle: engine.toggleShuffle()
        case .cycleRepeat: engine.cycleRepeatMode()
        case .toggleLike:
            if let track = engine.currentTrack { toggleLike(track: track) }
        case .togglePrivateSession:
            isPrivateSession.toggle()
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
        default:
            handleABLoopRemoteCommand(command)
        }
    }

    private func handleABLoopRemoteCommand(_ command: RemoteCommand) {
        switch command {
        case .setABLoopStart: engine.setABLoopStart()
        case .setABLoopEnd: _ = engine.setABLoopEnd()
        case .toggleABLoop: engine.toggleABLoopEnabled()
        case .clearABLoop: engine.clearABLoop()
        default: return
        }
        pushRemoteState(includeQueueAndLyrics: false)
    }

    private func makeRemotePlaybackSnapshot() -> RemotePlaybackSnapshot {
        let track = engine.currentTrack
        let repeatLabel: String = switch engine.repeatMode {
        case .off: "off"
        case .all: "all"
        case .one: "one"
        }
        let loop = engine.abLoop
        let abLoopSnapshot = (loop.startSeconds != nil || loop.validRange != nil)
            ? RemoteABLoopSnapshot(
                startSeconds: loop.startSeconds,
                endSeconds: loop.endSeconds,
                isActive: loop.isActive,
                completedLoops: loop.completedLoops
            )
            : nil
        let deviceSnapshot = AudioDeviceProfileManager.shared.activeDevice.map {
            RemoteOutputDeviceSnapshot(name: $0.name, transportLabel: $0.transport.label, symbol: $0.displaySymbolName)
        }
        return RemotePlaybackSnapshot(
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
            isLiked: track.map { isTrackLiked($0.id) } ?? false,
            abLoop: abLoopSnapshot,
            outputDevice: deviceSnapshot
        )
    }

    func pushRemoteState(includeQueueAndLyrics: Bool = false) {
        syncPartyQueue()
        guard RemoteControlConfig.allowed(saved: remoteServerEnabled) || isPartyActive else { return }
        let snap = makeRemotePlaybackSnapshot()
        let queueIndex = engine.currentIndex
        let owners = party?.owners ?? [:]
        let queueKey = engine.queue.map(\.id) + [String(queueIndex)] + owners.map { "\($0.key) \($0.value.id)" }.sorted()
        let updatedQueue = includeQueueAndLyrics || queueKey != lastRemoteQueueKey ? engine.queue : nil
        if updatedQueue != nil { lastRemoteQueueKey = queueKey }
        let lyrics = includeQueueAndLyrics ? currentLyrics : nil
        Task {
            if let updatedQueue {
                await RemoteControlServer.shared.updateQueue(updatedQueue, currentIndex: queueIndex, owners: owners)
            }
            if includeQueueAndLyrics {
                await RemoteControlServer.shared.updateLyrics(lyrics)
            }
            await RemoteControlServer.shared.broadcastState(snap)
        }
    }

    // MARK: - Discord & Scrobbling

    func refreshDiscordStatus() async {
        guard AppFeature.discord.isAvailable() else { return }
        discordConnected = await DiscordIPCClient.shared.checkLocalDiscordAvailable(applicationId: discordAppId)
    }

    func handlePlaybackStateChanged(track: Track?, isPlaying: Bool, position: TimeInterval, duration: TimeInterval) {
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

        integrationsTask?.cancel()
        integrationsTask = Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return }
            await DiscordIPCClient.shared.updatePresence(
                track: track, isPlaying: isPlaying, position: position, duration: duration,
                enabled: dEnabled, applicationId: dAppId, statusDisplay: dStatusDisplay
            )
            guard !Task.isCancelled else { return }
            await ScrobbleService.shared.onPlaybackStateChanged(
                track: track, isPlaying: isPlaying, duration: duration,
                listenBrainzEnabled: lbEnabled, listenBrainzToken: lbToken,
                lastFmEnabled: lfEnabled, lastFmApiKey: lfKey, lastFmApiSecret: lfSecret, lastFmSessionKey: lfSession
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
