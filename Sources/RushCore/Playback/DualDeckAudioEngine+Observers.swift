import AVFoundation
import Foundation
import os

private let playbackLog = Logger(subsystem: "com.kresmusic.player", category: "Playback")

// MARK: - Loading & Observers

extension DualDeckAudioEngine {
    private struct PreparedItem {
        let asset: StreamAsset
        let item: AVPlayerItem
        let avAsset: AVURLAsset
        let audioTrack: AVAssetTrack?
        let pendingFormat: PendingAudioFormat
    }

    func handleDSPSettingsChange(oldValue: AudioDSPSettings) {
        let wasActive = oldValue.needsTap
        let nowActive = dspSettings.needsTap
        AudioDSPProcessor.shared.updateSettings(dspSettings)
        deviceProfileManager?.recordSettingsChange(dspSettings)
        guard nowActive && !wasActive else { return }
        if standbyAsset?.isHLS == true { invalidateStandby() }
        if !isLoading, let track = currentTrack, currentAsset?.isHLS == true {
            let resumeAt = position
            let wasPlaying = isPlaying
            startActiveLoad { [weak self] generation in
                await self?.reloadCurrentTrackForDSP(track: track, resumeAt: resumeAt, generation: generation)
            }
            playWhenReady = wasPlaying
        }
    }

    func applyDolbyAtmosMode() {
        UserDefaults.standard.set(dolbyAtmosMode.rawValue, forKey: "rush.dolbyAtmosMode")
        let formats = dolbyAtmosMode.spatializationFormats
        activeDeck.currentItem?.allowedAudioSpatializationFormats = formats
        standbyDeck.currentItem?.allowedAudioSpatializationFormats = formats
        if let liveAudioFormat {
            let passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: dolbyAtmosMode, format: liveAudioFormat)
            self.liveAudioFormat = liveAudioFormat.withSpatialPassthrough(passthrough)
        }
        if let standby = standbyAudioFormat { standbyAudioFormat = standby.applyingAtmosMode(dolbyAtmosMode) }
    }

    func applyAudioQuality(oldValue: AudioQuality) {
        UserDefaults.standard.set(audioQuality.rawValue, forKey: "rush.audioQuality")
        guard audioQuality != oldValue else { return }
        applyPeakBitRateLimit()
    }

    public func setStationAmbientVideoActive(_ active: Bool) {
        guard currentAsset?.isLive == true, let item = activeDeck.currentItem else {
            isStationAmbientVideoActive = false
            return
        }
        isStationAmbientVideoActive = active
        if active {
            if dataSaverEnabled {
                item.preferredMaximumResolution = CGSize(width: 1280, height: 720)
                item.preferredPeakBitRate = 2_500_000
            } else {
                // Full HD 1080p decoded via Apple Silicon hardware VideoToolbox engine;
                // caps above 1080p to avoid wasting bandwidth/memory on 4K backdrops.
                item.preferredMaximumResolution = CGSize(width: 1920, height: 1080)
                item.preferredPeakBitRate = 6_000_000
            }
        } else {
            item.preferredMaximumResolution = CGSize(width: 1, height: 1)
            item.preferredPeakBitRate = effectiveAudioQuality.hlsPeakBitRate
        }
        for track in item.tracks where track.assetTrack?.mediaType == .video {
            track.isEnabled = active
        }
    }

    func startActiveLoad(_ work: @escaping @MainActor (UInt64) async -> Void) {
        loadGeneration &+= 1
        let generation = loadGeneration
        hasRunOut = false
        playWhenReady = true
        activeLoadTask?.cancel()
        autoPlayTask?.cancel()
        autoPlayTask = nil
        activeLoadTask = Task { await work(generation) }
    }

    func loadAndPlay(track: Track, generation: UInt64, startAt: TimeInterval = 0) async {
        guard generation == loadGeneration, !Task.isCancelled else { return }
        let wasPlayingPrevious = prepareLoadTransition(for: track, startAt: startAt)
        do {
            let needMP4 = requiresProgressiveStream
            guard let prepared = try await resolveAndPrepareItem(for: track, needMP4: needMP4, generation: generation) else { return }
            try await commitPreparedPlayback(
                track: track, prepared: prepared, startAt: startAt,
                wasPlayingPrevious: wasPlayingPrevious, generation: generation
            )
            scheduleUpcomingPrefetchOrAutoPlay(for: track, needMP4: needMP4 || dspSettings.needsTap)
        } catch {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            handleLoadFailure(track: track, error: error)
        }
    }

    private func prepareLoadTransition(for track: Track, startAt: TimeInterval) -> Bool {
        cancelCrossfade()
        invalidateStandby()
        resetSponsorBlock()
        standbyFailedTrackId = nil
        cleanupActiveObservers()

        let wasPlayingPrevious = isPlaying && activeDeck.currentItem != nil
        if wasPlayingPrevious { fadeOutActiveDeck(duration: 0.14) }

        activeDeckIsRetired = true
        resetABLoopForTrackChange(to: track)
        currentTrack = track
        sessionPlayedIds.insert(track.id)
        isLoading = true
        errorMessage = nil
        position = startAt
        duration = startAt > 0 && duration > 0 ? duration : track.durationSeconds ?? 0
        lastAnchorPosition = startAt
        lastAnchorTimestamp = Date()
        onTrackChanged?(track)
        NowPlayingBridge.shared.update(
            track: track, isPlaying: false, position: startAt, duration: duration, playbackRate: playbackRate
        )
        return wasPlayingPrevious
    }

    private func resolveAndPrepareItem(for track: Track, needMP4: Bool, generation: UInt64) async throws -> PreparedItem? {
        await AppNetwork.shared.waitUntilConfigured()
        let quality = effectiveAudioQuality
        let preferProgressive = needMP4 || dspSettings.needsTap
        var asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: preferProgressive)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        if asset.isHLS && !preferProgressive && dspSettings.needsTap {
            asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: true)
            guard generation == loadGeneration, !Task.isCancelled else { return nil }
        }
        try rejectUnproxiable(asset)
        let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        let prepared = await makePlayerItem(playbackURL: playbackURL, asset: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        return PreparedItem(
            asset: asset,
            item: prepared.item,
            avAsset: prepared.avAsset,
            audioTrack: prepared.audioTrack,
            pendingFormat: prepared.pendingFormat
        )
    }

    private func commitPreparedPlayback(
        track: Track,
        prepared: PreparedItem,
        startAt: TimeInterval,
        wasPlayingPrevious: Bool,
        generation: UInt64
    ) async throws {
        cleanupActiveObservers()
        cancelMicroFades()
        activeDeck.replaceCurrentItem(with: prepared.item)
        activeDeck.volume = 0
        activeDeck.defaultRate = playbackRate
        if startAt > 0.5 {
            await activeDeck.seek(to: CMTime(seconds: startAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            guard generation == loadGeneration, !Task.isCancelled else { return }
        }
        activeDeckIsRetired = false
        activeLoudnessDb = prepared.asset.loudnessDb
        currentAsset = prepared.asset
        if prepared.asset.isLive {
            setStationAmbientVideoActive(false)
        } else {
            isStationAmbientVideoActive = false
        }
        liveAudioFormat = nil
        liveSampleRateHz = 0
        commitAudioFormat(prepared.pendingFormat)

        let targetVol = outputVolume * EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        let fadeIn = wasPlayingPrevious && playWhenReady
        activeDeck.volume = fadeIn ? 0 : targetVol
        if playWhenReady { activeDeck.playImmediately(atRate: playbackRate) }
        if fadeIn { fadeInActiveDeck(to: targetVol, duration: 0.18) }
        inspectAudioFormatAfterCommit(
            for: prepared.item,
            avAsset: prepared.avAsset,
            audioTrack: prepared.audioTrack,
            generation: generation
        )
        isPlaying = playWhenReady
        isLoading = false
        lastAnchorTimestamp = Date()
        seekRevision &+= 1
        attachObservers(to: activeDeck, item: prepared.item)
        refreshABLoopObserver()
        notifyObservers(force: true)
    }

    private func handleLoadFailure(track: Track, error: any Error) {
        cancelMicroFades()
        activeDeck.pause()
        activeDeck.replaceCurrentItem(with: nil)
        currentAsset = nil
        isLoading = false
        isPlaying = false
        errorMessage = error.localizedDescription
        notifyObservers(force: true)
        songFailed(track, canSkip: !Self.isConnectionLoss(error))
    }

    func reloadCurrentTrackForDSP(track: Track, resumeAt: TimeInterval, generation: UInt64) async {
        guard let asset = try? await streams.resolve(videoId: track.id, quality: effectiveAudioQuality, preferProgressiveMP4: true),
              !asset.isHLS, generation == loadGeneration, !Task.isCancelled, currentTrack?.id == track.id else {
            // With the old item already gone (route change), report it; `resume()` retries.
            if generation == loadGeneration, activeDeck.currentItem == nil {
                isPlaying = false
                errorMessage = String(localized: "Couldn't play this song")
                notifyObservers(force: true)
            }
            return
        }
        let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return }
        let prepared = await makePlayerItem(playbackURL: playbackURL, asset: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return }

        cancelCrossfade()
        invalidateStandby()
        cleanupActiveObservers()
        activeDeck.replaceCurrentItem(with: prepared.item)
        activeDeck.volume = 0
        if resumeAt > 0.5 {
            await activeDeck.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            guard generation == loadGeneration, !Task.isCancelled else { return }
        }
        activeDeckIsRetired = false
        activeLoudnessDb = asset.loudnessDb
        currentAsset = asset
        liveAudioFormat = nil
        liveSampleRateHz = 0
        commitAudioFormat(prepared.pendingFormat)
        applyDeckVolumes()
        attachObservers(to: activeDeck, item: prepared.item)
        refreshABLoopObserver()
        if playWhenReady {
            activeDeck.defaultRate = playbackRate
            activeDeck.playImmediately(atRate: playbackRate)
            isPlaying = true
            lastAnchorPosition = resumeAt
            lastAnchorTimestamp = Date()
        }
        inspectAudioFormatAfterCommit(
            for: prepared.item,
            avAsset: prepared.avAsset,
            audioTrack: prepared.audioTrack,
            generation: generation
        )
        seekRevision &+= 1
        notifyObservers(force: true)
    }

    /// The proxy changed: drop everything fetched over the old route and reload the current track.
    public func networkRouteChanged() {
        invalidateStandby(); standbyFailedTrackId = nil; cancelCrossfade(); cancelMicroFades()
        let track = currentTrack, resumeAt = position, wasPlaying = isPlaying, wasLoading = isLoading
        if track != nil {
            activeDeck.pause(); cleanupActiveObservers()
            activeDeck.replaceCurrentItem(with: nil); currentAsset = nil
        }
        startActiveLoad { [weak self, streams] generation in
            await InnerTubeClient.shared.resetSessionCache()
            await streams.clearCache()
            await RangeProxyServer.shared.reset()
            guard let track else { return }
            if wasLoading { await self?.loadAndPlay(track: track, generation: generation) } else {
                await self?.reloadCurrentTrackForDSP(track: track, resumeAt: resumeAt, generation: generation)
            }
        }
        if track != nil && !wasLoading { playWhenReady = wasPlaying }
    }

    func attachObservers(to player: AVPlayer, item: AVPlayerItem) {
        let observedItemId = ObjectIdentifier(item)
        activeStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard let engine = self else { return }
            let status = observedItem.status, errMsg = observedItem.error?.localizedDescription
            Task { @MainActor [weak engine] in
                guard let engine, let current = engine.activeDeck.currentItem,
                      ObjectIdentifier(current) == observedItemId else { return }
                engine.handleObservedItemStatus(status, item: current, errorMessage: errMsg)
            }
        }
        activeTimeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.handlePeriodicTick(time: time, item: item) }
        }
        activeEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { guard let self, !self.isCrossfading else { return }; self.handleEndOfTrack() }
        }
    }

    private func handleObservedItemStatus(_ status: AVPlayerItem.Status, item: AVPlayerItem, errorMessage errMsg: String?) {
        if status == .failed {
            playbackLog.error("AVPlayerItem failed err=\(errMsg ?? "unknown", privacy: .private)")
            if let trackId = currentTrack?.id { dropCachedStream(for: trackId) }
            isPlaying = false; isLoading = false
            errorMessage = String(localized: "Couldn't play this song")
            notifyObservers(force: true)
            if let track = currentTrack { songFailed(track, canSkip: position < 1) }
        } else if status == .readyToPlay {
            failuresInARow = 0
            if currentAsset?.isLive == true {
                setStationAmbientVideoActive(isStationAmbientVideoActive)
            }
            let dur = item.playableSeconds
            playbackLog.notice("AVPlayerItem readyToPlay dur=\(dur, privacy: .public)")
            if dur.isFinite && dur > 0 { duration = dur; notifyObservers(force: true) }
        }
    }

    private func handlePeriodicTick(time: CMTime, item: AVPlayerItem) {
        let sec = time.seconds
        if sec.isFinite {
            if abs(sec - position) > 0.001 { position = sec }
            lastAnchorPosition = sec; lastAnchorTimestamp = Date()
            updateSilenceAndTelemetry(at: sec)
            skipSponsorSegmentIfNeeded(at: sec)
            enforceABLoopIfNeeded(at: sec)
        }
        let previousDuration = duration
        let itemDur = item.playableSeconds
        if itemDur.isFinite && itemDur > 0 && abs(itemDur - duration) > 0.01 { duration = itemDur }
        let rate = Double(max(playbackRate, 0.5))
        let wallRemaining = (duration - position) / rate
        if duration > 5 && wallRemaining <= 15 { prepareStandbyNextIfNeeded() }
        let plannedFade = plannedCrossfadeSeconds()
        if isPlaying && plannedFade >= 1.0 && (duration / rate) > plannedFade + 2 && wallRemaining <= plannedFade {
            beginCrossfadeIfReady()
        }
        notifyObservers(force: previousDuration <= 0 && duration > 0)
    }

    func cleanupActiveObservers() {
        activeStatusObserver?.invalidate(); activeStatusObserver = nil
        if let obs = activeTimeObserver { activeDeck.removeTimeObserver(obs); activeTimeObserver = nil }
        removeABLoopObserver()
        if let endObs = activeEndObserver { NotificationCenter.default.removeObserver(endObs); activeEndObserver = nil }
    }

    func notifyObservers(force: Bool = false) {
        let now = Date()
        if !force, now.timeIntervalSince(lastObserverNotificationDate) < observerThrottleInterval { return }
        lastObserverNotificationDate = now
        NowPlayingBridge.shared.update(
            track: currentTrack, isPlaying: isPlaying, position: position, duration: duration, playbackRate: playbackRate
        )
        onPlaybackStateChanged?(currentTrack, isPlaying, position, duration)
    }
}
