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

    func bootstrap() async {
        Self.surfaces?.start(appState: self)
        scheduleUpdateChecks()
        syncRemoteServer()
        Task { await refreshDiscordStatus() }
        if AppFeature.localLibrary.isAvailable() {
            Task { _ = await RustCoreBridge.shared.listLocalTracksAsync() }
        }
        await restorePlayback()
        await syncAuthSnapshot()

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
            break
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
