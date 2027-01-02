import AVFoundation
import Foundation

public enum EqualPowerCrossfade {
    public static func gains(progress: Double) -> (outgoing: Float, incoming: Float) {
        let clamped = min(max(progress, 0.0), 1.0)
        let outGain = Float(cos(clamped * .pi / 2.0))
        let inGain = Float(sin(clamped * .pi / 2.0))
        return (outGain, inGain)
    }

    public static func loudnessGain(loudnessDb: Double?, enabled: Bool) -> Float {
        guard enabled, let db = loudnessDb else { return 1.0 }
        // Target -14 LUFS; YouTube loudnessDb is relative to -14 LUFS
        let linear = pow(10.0, (-db) / 20.0)
        return Float(min(max(linear, 0.25), 1.15))
    }
}

extension DualDeckAudioEngine {
    /// Deferred codec/sample-rate metadata produced while building an `AVPlayerItem` so
    /// standby prefetching never overwrites the currently playing track's format badge.
    struct PendingAudioFormat: Equatable, Sendable {
        let format: LiveAudioFormat?
        let sampleRateHz: Double?

        static let empty = PendingAudioFormat(format: nil, sampleRateHz: nil)

        static func from(inspected: LiveAudioFormat?, passthrough: Bool) -> PendingAudioFormat {
            guard let inspected else { return .empty }
            return PendingAudioFormat(
                format: inspected.withSpatialPassthrough(passthrough),
                sampleRateHz: inspected.sampleRateHz > 0 ? inspected.sampleRateHz : nil
            )
        }

        func applyingAtmosMode(_ mode: DolbyAtmosMode) -> PendingAudioFormat {
            guard let format else { return self }
            let passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: mode, format: format)
            return PendingAudioFormat(
                format: format.withSpatialPassthrough(passthrough),
                sampleRateHz: sampleRateHz
            )
        }
    }

    func commitAudioFormat(_ pending: PendingAudioFormat) {
        liveAudioFormat = pending.format
        if let rate = pending.sampleRateHz, rate > 0 {
            liveSampleRateHz = rate
        }
    }

    func makePlayerItem(
        playbackURL: URL,
        asset: StreamAsset
    ) async -> (item: AVPlayerItem, avAsset: AVURLAsset, audioTrack: AVAssetTrack?, pendingFormat: PendingAudioFormat) {
        let avAsset: AVURLAsset
        if asset.isHLS && !asset.mediaHeaders.isEmpty {
            avAsset = AVURLAsset(url: playbackURL, options: ["AVURLAssetHTTPHeaderFieldsKey": asset.mediaHeaders])
        } else {
            avAsset = AVURLAsset(url: playbackURL)
        }
        let item = AVPlayerItem(asset: avAsset)
        var loadedAudioTrack: AVAssetTrack?
        if !asset.isHLS {
            let mimePassthrough = dolbyAtmosMode != .off && LiveAudioFormat.isMultichannelMime(asset.mimeType)
            if !mimePassthrough, let audioTrack = try? await avAsset.loadTracks(withMediaType: .audio).first {
                loadedAudioTrack = audioTrack
                // Preserve genuine multichannel / Dolby Atmos tracks untouched by the stereo DSP tap.
                if let mix = AudioDSPProcessor.shared.makeAudioMix(for: audioTrack) {
                    item.audioMix = mix
                }
            }
        }
        item.allowedAudioSpatializationFormats = dolbyAtmosMode.spatializationFormats
        if asset.isHLS {
            item.preferredPeakBitRate = effectiveAudioQuality.hlsPeakBitRate
        }
        item.audioTimePitchAlgorithm = .spectral
        // AVPlayer reads YouTube's audio files as twice their length, then plays silence to the end.
        if let seconds = asset.durationSeconds {
            item.forwardPlaybackEndTime = CMTime(seconds: seconds, preferredTimescale: 600)
        }
        return (item, avAsset, loadedAudioTrack, .empty)
    }

    func inspectAudioFormatAfterCommit(
        for item: AVPlayerItem,
        avAsset: AVURLAsset,
        audioTrack: AVAssetTrack?,
        generation: UInt64
    ) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let inspected: LiveAudioFormat?
            if let audioTrack {
                inspected = await LiveAudioFormat.inspect(track: audioTrack)
            } else {
                inspected = await LiveAudioFormat.inspect(asset: avAsset)
            }
            guard !Task.isCancelled,
                  generation == self.loadGeneration,
                  self.activeDeck.currentItem === item else { return }
            let passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: self.dolbyAtmosMode, format: inspected)
            self.commitAudioFormat(PendingAudioFormat.from(inspected: inspected, passthrough: passthrough))
        }
    }

    // MARK: - Scratch & Output Volume

    public func volumeUp(step: Float = 0.08) { volume = min(1.0, volume + step) }
    public func volumeDown(step: Float = 0.08) { volume = max(0.0, volume - step) }

    public func toggleMute() {
        if volume > 0 {
            volumeBeforeMute = volume
            volume = 0
        } else {
            // Dragged to zero rather than muted: come back quietly.
            volume = volumeBeforeMute ?? 0.3
            volumeBeforeMute = nil
        }
    }

    public func beginScratch() {
        guard currentTrack != nil, !isScratching else { return }
        let time = interpolatedPosition()
        scratchTime = time
        if let ring = AudioDSPProcessor.shared.soundRings().first(where: { $0.clip(around: time, before: 0.1) != nil }),
           let clip = ring.clip(around: time, before: Self.scratchReach) {
            scratchPlayer = ScratchPlayer(clip: clip, at: time, sampleRate: ring.sampleRate, volume: heardVolume)
        }
        applyDeckVolumes()
    }

    public func scratch(by seconds: TimeInterval) {
        guard let time = scratchTime else { return }
        let moved = min(max(time + seconds, 0), duration > 0 ? duration : .greatestFiniteMagnitude)
        scratchTime = moved
        scratchPlayer?.move(to: moved)
    }

    public func endScratch() {
        guard let time = scratchTime else { return }
        scratchPlayer?.stop()
        scratchPlayer = nil
        scratchTime = nil
        seek(to: time)
        applyDeckVolumes()
    }

    func dropScratch() {
        guard isScratching else { return }
        scratchPlayer?.stop()
        scratchPlayer = nil
        scratchTime = nil
        applyDeckVolumes()
    }

    // MARK: - Standby Prefetch & Crossfade

    func invalidateStandby() {
        standbyGeneration &+= 1
        standbyLoadTask?.cancel()
        standbyLoadTask = nil
        standbyStatusObserver?.invalidate()
        standbyStatusObserver = nil
        standbyDeck.pause()
        standbyDeck.replaceCurrentItem(with: nil)
        standbyDeck.volume = 0
        standbyPreparedForTrackId = nil
        standbyTrack = nil
        standbyAsset = nil
        standbyLoudnessDb = nil
        standbyAudioFormat = nil
        standbyReady = false
    }

    func prepareStandbyNextIfNeeded() {
        guard !dataSaverEnabled,
              let nextTrack = peekNextTrack(),
              standbyPreparedForTrackId != nextTrack.id,
              standbyFailedTrackId != nextTrack.id else { return }
        invalidateStandby()
        standbyPreparedForTrackId = nextTrack.id
        let gen = standbyGeneration
        let quality = effectiveAudioQuality
        let needMP4 = requiresProgressiveStream

        standbyLoadTask = Task { [weak self, streams] in
            guard let self else { return }
            do {
                let asset = try await streams.resolve(videoId: nextTrack.id, quality: quality, preferProgressiveMP4: needMP4)
                guard self.standbyGeneration == gen, !Task.isCancelled else { return }
                try self.rejectUnproxiable(asset)

                let url = await RangeProxyServer.shared.proxiedURL(for: asset)
                guard self.standbyGeneration == gen, !Task.isCancelled else { return }

                let prepared = await self.makePlayerItem(playbackURL: url, asset: asset)
                guard self.standbyGeneration == gen, !Task.isCancelled else { return }
                self.installStandbyItem(
                    prepared.item,
                    avAsset: prepared.avAsset,
                    audioTrack: prepared.audioTrack,
                    format: prepared.pendingFormat,
                    track: nextTrack,
                    asset: asset,
                    gen: gen
                )
            } catch {
                if self.standbyGeneration == gen {
                    self.standbyPreparedForTrackId = nil
                    self.standbyFailedTrackId = nextTrack.id
                }
            }
        }
    }

    private func installStandbyItem(
        _ item: AVPlayerItem,
        avAsset: AVURLAsset,
        audioTrack: AVAssetTrack?,
        format: PendingAudioFormat,
        track: Track,
        asset: StreamAsset,
        gen: UInt64
    ) {
        standbyDeck.pause()
        standbyDeck.defaultRate = playbackRate
        standbyDeck.replaceCurrentItem(with: item)
        standbyDeck.volume = 0
        standbyTrack = track
        standbyAsset = asset
        standbyLoudnessDb = asset.loudnessDb
        standbyAudioFormat = format.format != nil ? format : nil
        standbyReady = false

        Task { @MainActor [weak self] in
            guard let self else { return }
            let inspected: LiveAudioFormat?
            if let audioTrack {
                inspected = await LiveAudioFormat.inspect(track: audioTrack)
            } else {
                inspected = await LiveAudioFormat.inspect(asset: avAsset)
            }
            guard !Task.isCancelled,
                  self.standbyGeneration == gen,
                  self.standbyDeck.currentItem === item else { return }
            let passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: self.dolbyAtmosMode, format: inspected)
            self.standbyAudioFormat = PendingAudioFormat.from(inspected: inspected, passthrough: passthrough)
        }

        let standbyItemId = ObjectIdentifier(item)
        standbyStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard let engine = self else { return }
            let status = observedItem.status
            Task { @MainActor [weak engine] in
                guard let engine,
                      engine.standbyGeneration == gen,
                      let currentStandby = engine.standbyDeck.currentItem,
                      ObjectIdentifier(currentStandby) == standbyItemId else { return }
                if status == .readyToPlay && !engine.standbyReady {
                    engine.standbyReady = true
                    engine.standbyDeck.preroll(atRate: engine.playbackRate) { _ in }
                } else if status == .failed {
                    engine.dropCachedStream(for: track.id)
                    engine.invalidateStandby()
                    engine.standbyFailedTrackId = track.id
                }
            }
        }
    }

    public func updateSmartMixLyrics(
        currentTrackId: String?,
        current: LyricDocument?,
        nextTrackId: String?,
        next: LyricDocument?
    ) {
        if let currentTrackId { currentLyricsCache = (currentTrackId, current) }
        if let nextTrackId { nextLyricsCache = (nextTrackId, next) }
    }

    func plannedCrossfadeSeconds() -> Double {
        guard smartMixEnabled else { return crossfadeSeconds }
        let nextTrack = peekNextTrack()
        let isSameAlbum: Bool
        if let curAlbum = currentTrack?.album, let nxtAlbum = nextTrack?.album {
            if let curId = curAlbum.id, let nxtId = nxtAlbum.id, !curId.isEmpty {
                isSameAlbum = curId == nxtId
            } else {
                isSameAlbum = !curAlbum.name.isEmpty && curAlbum.name == nxtAlbum.name
            }
        } else {
            isSameAlbum = false
        }
        let curLyrics = (currentLyricsCache?.trackId == currentTrack?.id) ? currentLyricsCache?.doc : nil
        let nxtLyrics = (nextLyricsCache?.trackId == nextTrack?.id) ? nextLyricsCache?.doc : nil
        return SmartTransitionPlanner.plan(
            configuredCrossfadeSeconds: crossfadeSeconds,
            smartMixEnabled: true,
            currentDuration: duration,
            currentLyrics: curLyrics,
            nextLyrics: nxtLyrics,
            isSameAlbumSequential: isSameAlbum
        ).crossfadeSeconds
    }

    func beginCrossfadeIfReady() {
        let targetCrossfade = plannedCrossfadeSeconds()
        guard isPlaying, !isCrossfading, !pauseAtTrackEnd, !abLoop.isActive, targetCrossfade >= 1.0,
              let nextTrack = peekNextTrack(), standbyTrack?.id == nextTrack.id,
              let standbyItem = standbyDeck.currentItem, standbyItem.status != .failed else { return }

        isCrossfading = true
        activeCrossfadeSeconds = targetCrossfade
        crossfadeElapsedBeforePause = 0
        crossfadeStartDate = Date()
        standbyDeck.volume = 0
        standbyDeck.defaultRate = playbackRate
        standbyDeck.playImmediately(atRate: playbackRate)
        scheduleCrossfadeTimer()
    }

    func scheduleCrossfadeTimer() {
        crossfadeTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickCrossfade()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        crossfadeTimer = timer
    }

    func currentCrossfadeProgress() -> Double {
        let activeElapsed = crossfadeStartDate.map { max(0, Date().timeIntervalSince($0)) } ?? 0
        let denom = activeCrossfadeSeconds >= 1.0 ? activeCrossfadeSeconds : crossfadeSeconds
        return (crossfadeElapsedBeforePause + activeElapsed) / max(denom, 0.5)
    }

    private func tickCrossfade() {
        guard isCrossfading, isPlaying else { return }
        let progress = currentCrossfadeProgress()
        let gains = EqualPowerCrossfade.gains(progress: progress)

        let outNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        let inNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: standbyLoudnessDb, enabled: loudnessNormalization)
        activeDeck.volume = outputVolume * outNorm * gains.outgoing
        standbyDeck.volume = outputVolume * inNorm * gains.incoming

        if progress >= 1.0, let nextTrack = standbyTrack, let nextAsset = standbyAsset {
            advanceIndexForCrossfade(to: nextTrack)
            promoteStandbyToActive(track: nextTrack, asset: nextAsset)
        }
    }

    func promoteStandbyToActive(track: Track, asset: StreamAsset) {
        resetPromotionBookkeeping()
        cancelCrossfade()
        cancelMicroFades()
        resetSponsorBlock()
        cleanupActiveObservers()
        activeDeck.pause()
        activeDeck.replaceCurrentItem(with: nil)

        swap(&activeDeck, &standbyDeck)
        activeDeckIsRetired = false
        activeLoudnessDb = standbyLoudnessDb
        let promotedFormat = standbyAudioFormat
        clearStandbyReferences()

        currentTrack = track
        resetABLoopForTrackChange(to: track)
        currentAsset = asset
        liveAudioFormat = nil
        liveSampleRateHz = 0
        if let promotedFormat {
            commitAudioFormat(promotedFormat)
        } else if let promotedItem = activeDeck.currentItem, let promotedAsset = promotedItem.asset as? AVURLAsset {
            inspectAudioFormatAfterCommit(for: promotedItem, avAsset: promotedAsset, audioTrack: nil, generation: loadGeneration)
        }
        isLoading = false
        errorMessage = nil
        applyDeckVolumes()
        activeDeck.defaultRate = playbackRate
        activeDeck.playImmediately(atRate: playbackRate)
        isPlaying = true

        let itemDur = activeDeck.currentItem?.playableSeconds
        position = activeDeck.currentTime().seconds.isFinite ? activeDeck.currentTime().seconds : 0
        duration = (itemDur.map { $0.isFinite && $0 > 0 } == true) ? (itemDur ?? 0) : (track.durationSeconds ?? 0)
        lastAnchorPosition = position
        lastAnchorTimestamp = Date()
        seekRevision &+= 1

        if let item = activeDeck.currentItem { attachObservers(to: activeDeck, item: item) }
        onTrackChanged?(track)
        notifyObservers(force: true)
        scheduleUpcomingPrefetchOrAutoPlay(for: track, needMP4: requiresProgressiveStream)
    }

    private func resetPromotionBookkeeping() {
        loadGeneration &+= 1
        hasRunOut = false
        failuresInARow = 0
        playWhenReady = true
        standbyFailedTrackId = nil
        activeLoadTask?.cancel()
        activeLoadTask = nil
        standbyGeneration &+= 1
        standbyLoadTask?.cancel()
        standbyLoadTask = nil
        standbyStatusObserver?.invalidate()
        standbyStatusObserver = nil
    }

    private func clearStandbyReferences() {
        standbyLoudnessDb = nil
        standbyAudioFormat = nil
        standbyTrack = nil
        standbyAsset = nil
        standbyPreparedForTrackId = nil
        standbyReady = false
    }

    func advanceIndexForCrossfade(to targetTrack: Track) {
        releaseCurrent(for: targetTrack)
        (queue, currentIndex) = Self.advancingCrossfade(
            to: targetTrack,
            queue: queue,
            currentIndex: currentIndex,
            repeatAll: repeatMode == .all
        )
        if !isShuffleEnabled {
            originalQueue = queue
        }
    }

    func peekNextTrack() -> Track? {
        guard !queue.isEmpty, repeatMode != .one else { return nil }
        if currentIndex + 1 < queue.count { return queue[currentIndex + 1] }
        return repeatMode == .all ? queue[0] : nil
    }

    func cancelCrossfade() {
        crossfadeTimer?.invalidate()
        crossfadeTimer = nil
        isCrossfading = false
        crossfadeStartDate = nil
        crossfadeElapsedBeforePause = 0
    }

    // MARK: - Micro-Fades & Output Gain

    func cancelMicroFades() {
        fadeOutTimer?.invalidate()
        fadeOutTimer = nil
        fadeInTimer?.invalidate()
        fadeInTimer = nil
    }

    func fadeOutActiveDeck(duration: TimeInterval, pauseOnComplete: Bool = false, restoreVolume: Float? = nil) {
        fadeOutTimer?.invalidate()
        fadeInTimer?.invalidate()
        let startVol = activeDeck.volume
        guard startVol > 0.005 else {
            if pauseOnComplete { activeDeck.pause() }
            return
        }
        let start = Date()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let progress = min(max(Date().timeIntervalSince(start) / max(duration, 0.05), 0.0), 1.0)
                self.activeDeck.volume = startVol * Float(cos(progress * .pi / 2.0))
                if progress >= 1.0 {
                    self.fadeOutTimer?.invalidate()
                    self.fadeOutTimer = nil
                    if pauseOnComplete {
                        self.activeDeck.pause()
                        if let restoreVolume { self.activeDeck.volume = restoreVolume }
                    }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeOutTimer = timer
    }

    func fadeInActiveDeck(to targetVol: Float, duration: TimeInterval) {
        fadeInTimer?.invalidate()
        guard targetVol > 0.005 else {
            activeDeck.volume = targetVol
            return
        }
        let start = Date()
        let normGain = EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard !self.isCrossfading else {
                    self.fadeInTimer?.invalidate()
                    self.fadeInTimer = nil
                    return
                }
                let progress = min(max(Date().timeIntervalSince(start) / max(duration, 0.05), 0.0), 1.0)
                let liveTarget = self.outputVolume * normGain
                self.activeDeck.volume = liveTarget * Float(sin(progress * .pi / 2.0))
                if progress >= 1.0 {
                    self.activeDeck.volume = liveTarget
                    self.fadeInTimer?.invalidate()
                    self.fadeInTimer = nil
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeInTimer = timer
    }

    /// A hand on the record silences the deck, which plays on underneath.
    var outputVolume: Float { isScratching ? 0 : heardVolume }
    var heardVolume: Float {
        let shaped = isSmoothVolumeEnabled ? VolumeCurve.linearToGain(volume) : volume
        let deviceSafe = AudioDeviceProfileManager.shared.clampedVolume(
            shaped,
            for: AudioDeviceProfileManager.shared.activeDevice?.id
        )
        return deviceSafe * min(max(sleepFadeGain, 0), 1)
    }

    public func refreshOutputVolume() {
        applyDeckVolumes()
    }

    func applyDeckVolumes() {
        guard !activeDeckIsRetired else { return }
        let outNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        if !isCrossfading {
            activeDeck.volume = outputVolume * outNorm
        } else {
            let gains = EqualPowerCrossfade.gains(progress: currentCrossfadeProgress())
            let inNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: standbyLoudnessDb, enabled: loudnessNormalization)
            activeDeck.volume = outputVolume * outNorm * gains.outgoing
            standbyDeck.volume = outputVolume * inNorm * gains.incoming
        }
    }

    // MARK: - SponsorBlock & Silence Skipper

    func resetSponsorBlock() {
        sponsorBlockTask?.cancel()
        sponsorBlockTask = nil
        sponsorBlockVideoId = nil
        activeSponsorSegments = []
        skippedSponsorSegmentIDs.removeAll()
    }

    func loadSponsorSegmentsIfNeeded(for videoId: String) {
        guard isSponsorBlockEnabled else { return }
        guard !videoId.isEmpty,
              !videoId.hasPrefix(LocalFiles.idPrefix),
              !videoId.hasPrefix(SubsonicFiles.idPrefix) else {
            resetSponsorBlock()
            return
        }
        guard sponsorBlockVideoId != videoId else { return }
        resetSponsorBlock()
        sponsorBlockVideoId = videoId
        sponsorBlockTask = Task { [weak self] in
            let segments = await SponsorBlockClient.shared.segments(for: videoId)
            guard !Task.isCancelled else { return }
            guard let self, self.sponsorBlockVideoId == videoId, self.isSponsorBlockEnabled else { return }
            self.activeSponsorSegments = segments
        }
    }

    func skipSponsorSegmentIfNeeded(at seconds: TimeInterval) {
        guard isSponsorBlockEnabled else { return }
        if let trackId = currentTrack?.id, sponsorBlockVideoId != trackId {
            loadSponsorSegmentsIfNeeded(for: trackId)
        }
        guard !activeSponsorSegments.isEmpty else { return }
        for segment in activeSponsorSegments where !skippedSponsorSegmentIDs.contains(segment.id) && segment.contains(seconds) {
            skippedSponsorSegmentIDs.insert(segment.id)
            seek(to: segment.endTime)
            break
        }
    }

    func resetSkipSilence() {
        silenceSkipper.reset()
        if isSkippingSilence {
            isSkippingSilence = false
            if isPlaying { activeDeck.rate = playbackRate }
        }
    }

    func updateSilenceAndTelemetry(at time: TimeInterval) {
        let rings = AudioDSPProcessor.shared.soundRings()
        if let rate = rings.first?.sampleRate, rate > 0, abs(rate - liveSampleRateHz) > 1 {
            liveSampleRateHz = rate
        }
        guard skipSilence, isPlaying, !isCrossfading, !isScratching else {
            if isSkippingSilence { resetSkipSilence() }
            return
        }
        for ring in rings where ring.read(endingAt: time, into: &silenceProbeBuffer) {
            let action = silenceProbeBuffer.withUnsafeBufferPointer {
                silenceSkipper.analyze(samples: $0, sampleRate: ring.sampleRate)
            }
            switch action {
            case .skip(let multiplier):
                if !isSkippingSilence { isSkippingSilence = true }
                let targetRate = min(playbackRate * multiplier, 3.0)
                if abs(activeDeck.rate - targetRate) > 0.05 { activeDeck.rate = targetRate }
            case .normal:
                if isSkippingSilence {
                    isSkippingSilence = false
                    activeDeck.rate = playbackRate
                }
            }
            return
        }
    }

    var requiresProgressiveStream: Bool { dspSettings.needsTap || AppNetwork.shared.isProxied }

    func rejectUnproxiable(_ asset: StreamAsset) throws {
        if asset.isHLS && AppNetwork.shared.isProxied {
            throw InnerTubeError.unplayable(String(localized: "Songs that are only offered as HLS won't play through a proxy."))
        }
    }

    func dropCachedStream(for videoId: String) {
        Task { [streams] in await streams.invalidate(videoId: videoId) }
    }
}

extension AVPlayerItem {
    /// Where playback stops, which can be before the end the file claims.
    var playableSeconds: Double {
        let end = forwardPlaybackEndTime
        guard end.isNumeric, duration.isNumeric else { return duration.seconds }
        return min(end, duration).seconds
    }
}
