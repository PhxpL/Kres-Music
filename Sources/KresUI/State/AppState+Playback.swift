import Foundation
import RushCore

extension AppState {
    func wireEngineCallbacks() {
        engine.onTrackChanged = { [weak self] track in
            self?.handleTrackChanged(track)
        }
        engine.onPlaybackStateChanged = { [weak self] track, isPlaying, pos, dur in
            self?.syncTrackRowPlaybackState(currentTrackId: track?.id, isPlaying: isPlaying)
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
    }

    // MARK: - Lyrics & Karaoke

    func refreshLyrics() {
        guard let track = engine.currentTrack else { return }
        loadLyrics(for: track)
    }

    func loadLyrics(for track: Track) {
        lyricsTask?.cancel()
        // Keep an in-flight prefetch when the user advances into that exact song.
        if nextLyricsPrefetchTrackId != track.id {
            nextLyricsPrefetchTask?.cancel()
            nextLyricsPrefetchTask = nil
            nextLyricsPrefetchTrackId = nil
        }
        // Set before the task starts so "No Lyrics" never flashes between songs.
        if !isLoadingLyrics { isLoadingLyrics = true }
        let asksSites = asksLyricsSites
        lyricsTask = Task { [weak self] in
            let doc = await LyricsRepository.shared.fetchLyrics(for: track, asksLyricsSites: asksSites)
            // A cancelled load was replaced; the replacement owns the flag.
            guard !Task.isCancelled, let self else { return }
            if self.isLoadingLyrics { self.isLoadingLyrics = false }
            guard self.engine.currentTrack?.id == track.id else { return }
            self.currentLyrics = doc
            let nextTrack = self.engine.queue.indices.contains(self.engine.currentIndex + 1)
                ? self.engine.queue[self.engine.currentIndex + 1]
                : nil
            self.engine.updateSmartMixLyrics(currentTrackId: track.id, current: doc, nextTrackId: nil, next: nil)
            self.pushRemoteState(includeQueueAndLyrics: true)

            if self.engine.smartMixEnabled, let nextTrack {
                let currentTrackId = track.id
                let nextTrackId = nextTrack.id
                if self.nextLyricsPrefetchTrackId != nextTrackId || self.nextLyricsPrefetchTask == nil {
                    self.nextLyricsPrefetchTask?.cancel()
                    self.nextLyricsPrefetchTrackId = nextTrackId
                    self.nextLyricsPrefetchTask = Task(priority: .utility) { [weak self] in
                        let nextDoc = await LyricsRepository.shared.fetchLyrics(
                            for: nextTrack,
                            asksLyricsSites: asksSites
                        )
                        guard !Task.isCancelled, let self else { return }
                        if self.nextLyricsPrefetchTrackId == nextTrackId {
                            self.nextLyricsPrefetchTask = nil
                        }
                        guard self.engine.currentTrack?.id == currentTrackId else { return }
                        self.engine.updateSmartMixLyrics(
                            currentTrackId: currentTrackId,
                            current: doc,
                            nextTrackId: nextTrackId,
                            next: nextDoc
                        )
                    }
                }
            }
        }
    }

    func reloadLyricsIfPrivacyChanged(from wasHidden: Bool) {
        if wasHidden && asksLyricsSites { refreshLyrics() }
    }

    func shareLyrics(line: Int?) {
        guard let track = engine.currentTrack, let doc = currentLyrics,
              let start = ((line ?? 0)..<max(line ?? 0, doc.lines.count)).first(where: { LyricSnippet.canPick($0, in: doc) })
                ?? doc.lines.indices.first(where: { LyricSnippet.canPick($0, in: doc) }),
              let snippet = LyricSnippet(line: start, in: doc) else { return }
        lyricShare = LyricShareRequest(track: track, document: doc, snippet: snippet, palette: palette)
    }

    func startKaraoke() {
        guard !isKaraokeActive else { return }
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

    // MARK: - Playback Persistence

    func restorePlayback() async {
        let last = await PlaybackStore.shared.load()
        if let last, engine.restore(last.queue, at: last.spot), let track = engine.currentTrack {
            syncTrackRowPlaybackState(currentTrackId: track.id, isPlaying: engine.isPlaying)
            loadPalette(for: track)
            loadLyrics(for: track)
        }
        hasRestoredPlayback = true
    }

    func savePlayback() {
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

    // MARK: - Sleep Timer (Rust kres-audio)

    func setSleepTimer(selection: Int) {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        engine.sleepFadeGain = 1
        AmbientSoundscapeEngine.shared.sleepFadeGain = 1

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
                    AmbientSoundscapeEngine.shared.stop()
                    self.engine.sleepFadeGain = 1
                    self.sleepTimerSelection = 0
                    self.sleepTimerRemainingSecs = 0
                    break
                } else {
                    self.engine.sleepFadeGain = tick.gain
                    AmbientSoundscapeEngine.shared.sleepFadeGain = tick.gain
                }
            }
        }
    }

    // MARK: - Listening History & Play Tracking

    func clearListeningHistory() async -> Bool {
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

    func handleTrackRepeated() {
        flushTrackedPlay()
        if let track = engine.currentTrack { beginTrackedPlay(track) }
    }

    func handleSleepAtTrackEnd() {
        _ = RustCoreBridge.shared.sleepTimerOnTrackEnded()
        sleepTimerSelection = 0
        sleepTimerRemainingSecs = 0
    }

    func handleTrackChanged(_ track: Track?) {
        syncTrackRowPlaybackState(currentTrackId: track?.id, isPlaying: engine.isPlaying)
        flushTrackedPlay()

        if currentLyrics != nil { currentLyrics = nil }
        if activeLyricLineIndex != nil { activeLyricLineIndex = nil }
        if lyricsOffsetSeconds != defaultLyricsOffsetSeconds {
            lyricsOffsetSeconds = defaultLyricsOffsetSeconds
        }
        lyricsTask?.cancel()
        paletteTask?.cancel()

        guard let track else {
            nextLyricsPrefetchTask?.cancel()
            nextLyricsPrefetchTask = nil
            nextLyricsPrefetchTrackId = nil
            if isLoadingLyrics { isLoadingLyrics = false }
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
}
