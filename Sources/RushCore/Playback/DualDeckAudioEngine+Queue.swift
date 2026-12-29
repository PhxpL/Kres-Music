import AVFoundation
import Foundation

extension DualDeckAudioEngine {
    // MARK: - Preferences & Remote Commands

    func restoreSavedPreferences() {
        if let savedVolume = UserDefaults.standard.object(forKey: "rush.volume") as? Float, savedVolume > 0 {
            volume = min(savedVolume, 1.0)
        }
        let savedCrossfade = UserDefaults.standard.double(forKey: "rush.crossfadeSeconds")
        crossfadeSeconds = min(max(savedCrossfade, 0.0), 12.0)
        smartMixEnabled = UserDefaults.standard.bool(forKey: "rush.smartMixEnabled")
        loudnessNormalization = UserDefaults.standard.object(forKey: "rush.loudnessNormalization") as? Bool ?? true
        skipSilence = UserDefaults.standard.bool(forKey: "rush.skipSilence")
        if let rawAtmos = UserDefaults.standard.string(forKey: "rush.dolbyAtmosMode"),
           let atmos = DolbyAtmosMode(rawValue: rawAtmos) {
            dolbyAtmosMode = atmos
        }
        noRepeatInSession = UserDefaults.standard.bool(forKey: "rush.noRepeatInSession")
        fadeOutOnPause = UserDefaults.standard.object(forKey: "rush.fadeOutOnPause") as? Bool ?? true
        let savedRate = UserDefaults.standard.float(forKey: "rush.playbackRate")
        playbackRate = savedRate >= 0.5 ? min(savedRate, 2.0) : 1.0
        if let rawQuality = UserDefaults.standard.string(forKey: "rush.audioQuality"),
           let quality = AudioQuality(rawValue: rawQuality) {
            audioQuality = quality
        }
        isAutoPlayEnabled = UserDefaults.standard.object(forKey: "rush.autoPlayEnabled") as? Bool ?? true
        isSmoothVolumeEnabled = UserDefaults.standard.object(forKey: "rush.smoothVolume") as? Bool ?? false
        isSponsorBlockEnabled = UserDefaults.standard.object(forKey: "rush.sponsorBlock") as? Bool ?? false
        isSkipDislikedEnabled = UserDefaults.standard.object(forKey: "rush.skipDisliked") as? Bool ?? false
        activeDeck.defaultRate = playbackRate
        standbyDeck.defaultRate = playbackRate
    }

    func configureNowPlayingCommands() {
        NowPlayingBridge.shared.configure(
            onPlay: { [weak self] in self?.resume() },
            onPause: { [weak self] in self?.pause() },
            onTogglePlayPause: { [weak self] in self?.togglePlayPause() },
            onNext: { [weak self] in self?.next() },
            onPrevious: { [weak self] in self?.previous() },
            onSeek: { [weak self] pos in self?.seek(to: pos) },
            onSkipForward: { [weak self] step in
                guard let self else { return }
                self.seek(to: min(self.duration > 0 ? self.duration : .greatestFiniteMagnitude, self.position + step))
            },
            onSkipBackward: { [weak self] step in
                guard let self else { return }
                self.seek(to: max(0, self.position - step))
            },
            onChangeRepeatMode: { [weak self] mode in
                guard let self else { return }
                switch mode {
                case .off: self.repeatMode = .off
                case .one: self.repeatMode = .one
                case .all: self.repeatMode = .all
                @unknown default: self.repeatMode = .off
                }
                NowPlayingBridge.shared.updateRepeatMode(mode)
            },
            onChangeShuffleMode: { [weak self] mode in
                guard let self else { return }
                self.isShuffleEnabled = (mode != .off)
                NowPlayingBridge.shared.updateShuffleMode(mode)
            },
            onChangePlaybackRate: { [weak self] rate in
                self?.playbackRate = rate
            },
            onLike: { [weak self] in
                self?.onRemoteLike?()
            }
        )
    }

    // MARK: - Queue Playback & Editing

    public func play(track: Track, inQueue newQueue: [Track]? = nil) {
        failuresInARow = 0
        let waiting = waitingHeld(except: track)
        releaseCurrent(for: track)
        if let newQueue, !newQueue.isEmpty {
            originalQueue = newQueue
            if isShuffleEnabled {
                var rest = newQueue
                if let matchIdx = rest.firstIndex(where: { $0.id == track.id }) {
                    rest.remove(at: matchIdx)
                }
                rest.shuffle()
                rest.insert(track, at: 0)
                queue = rest
                currentIndex = 0
            } else {
                queue = newQueue
                currentIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
            }
        } else if let existingIdx = queue.firstIndex(where: { $0.id == track.id }) {
            currentIndex = existingIdx
        } else {
            queue = [track]
            originalQueue = [track]
            currentIndex = 0
        }
        placeHeld(waiting)

        startActiveLoad { [weak self] generation in
            await self?.loadAndPlay(track: track, generation: generation)
        }
    }

    /// Jumps to an entry already in the queue without rebuilding or reshuffling it.
    public func playQueueItem(at index: Int) {
        guard queue.indices.contains(index) else { return }
        failuresInARow = 0
        let target = queue[index]
        let waiting = waitingHeld(except: target)
        releaseCurrent(for: target)
        currentIndex = index
        placeHeld(waiting)
        startActiveLoad { [weak self] generation in
            await self?.loadAndPlay(track: target, generation: generation)
        }
    }

    public func playNext(_ track: Track) {
        if queue.isEmpty {
            play(track: track)
            return
        }
        (queue, currentIndex) = Self.insertingPlayNext(
            track,
            queue: queue,
            currentIndex: currentIndex,
            incoming: isCrossfading ? standbyTrack : nil
        )
        if !isShuffleEnabled {
            originalQueue = queue
        } else if let cur = currentTrack,
                  let origIdx = originalQueue.firstIndex(where: { $0.id == cur.id }) {
            originalQueue.insert(track, at: min(origIdx + 1, originalQueue.count))
        } else {
            originalQueue.append(track)
        }
        if !isCrossfading {
            invalidateStandby()
        }
        notifyObservers(force: true)
    }

    public func addToQueue(_ track: Track) {
        if queue.isEmpty {
            play(track: track)
            return
        }
        let wasAtEnd = currentIndex == queue.count - 1
        queue.append(track)
        originalQueue.append(track)
        if wasAtEnd && !isCrossfading {
            invalidateStandby()
        }
        notifyObservers(force: true)
    }

    public func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index), index != currentIndex else { return }
        let removed = queue.remove(at: index)
        if !isShuffleEnabled {
            originalQueue = queue
        } else if let origIdx = originalQueue.firstIndex(where: { $0.id == removed.id }) {
            originalQueue.remove(at: origIdx)
        }
        if index < currentIndex {
            currentIndex = max(0, currentIndex - 1)
        }
        if isCrossfading, standbyTrack?.id == removed.id {
            cancelCrossfade()
            invalidateStandby()
            applyDeckVolumes()
        } else if !isCrossfading {
            invalidateStandby()
        }
        notifyObservers(force: true)
    }

    public func clearUpcomingQueue() {
        let nextIdx = currentIndex + 1
        guard nextIdx < queue.count else { return }
        if isCrossfading {
            cancelCrossfade()
            applyDeckVolumes()
        }
        queue.removeSubrange(nextIdx..<queue.count)
        originalQueue = queue
        invalidateStandby()
        notifyObservers(force: true)
    }

    public func moveQueueItem(from sourceIndex: Int, to destinationIndex: Int) {
        guard queue.indices.contains(sourceIndex),
              queue.indices.contains(destinationIndex),
              sourceIndex != destinationIndex,
              sourceIndex != currentIndex,
              destinationIndex != currentIndex else { return }
        let item = queue.remove(at: sourceIndex)
        queue.insert(item, at: destinationIndex)
        if heldTrackIds.contains(item.id), destinationIndex > sourceIndex {
            movedHeldIds.insert(item.id)
        } else {
            movedHeldIds.remove(item.id)
        }
        if sourceIndex < currentIndex && destinationIndex >= currentIndex {
            currentIndex -= 1
        } else if sourceIndex > currentIndex && destinationIndex <= currentIndex {
            currentIndex += 1
        }
        if !isShuffleEnabled { originalQueue = queue }
        if !isCrossfading { invalidateStandby() }
        notifyObservers(force: true)
    }

    public func toggleShuffle() {
        isShuffleEnabled.toggle()
        guard let current = currentTrack else { return }
        let waiting = waitingHeld(except: current)
        if isCrossfading {
            cancelCrossfade()
            applyDeckVolumes()
        }
        if isShuffleEnabled {
            if originalQueue.isEmpty { originalQueue = queue }
            var rest = queue
            if rest.indices.contains(currentIndex) {
                rest.remove(at: currentIndex)
            } else if let idx = rest.firstIndex(where: { $0.id == current.id }) {
                rest.remove(at: idx)
            }
            rest.shuffle()
            rest.insert(current, at: 0)
            queue = rest
            currentIndex = 0
        } else if !originalQueue.isEmpty {
            queue = originalQueue
            currentIndex = queue.firstIndex(where: { $0.id == current.id }) ?? 0
        }
        placeHeld(waiting)
        invalidateStandby()
        notifyObservers(force: true)
    }

    public func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        if !isCrossfading { invalidateStandby() }
        notifyObservers(force: true)
    }

    /// Inserts a "Play Next" track. During a crossfade the `incoming` song is already audible,
    /// so the new one goes after it.
    nonisolated static func insertingPlayNext(
        _ track: Track,
        queue: [Track],
        currentIndex: Int,
        incoming: Track?
    ) -> (queue: [Track], currentIndex: Int) {
        var queue = queue
        var currentIndex = currentIndex
        var insertIdx = min(currentIndex + 1, queue.count)
        if let incoming {
            if insertIdx < queue.count, queue[insertIdx].id == incoming.id {
                insertIdx += 1
            } else if insertIdx == queue.count, queue.first?.id == incoming.id {
                insertIdx = 1
                if currentIndex >= 1 { currentIndex += 1 }
            }
        }
        queue.insert(track, at: insertIdx)
        return (queue, currentIndex)
    }

    /// Moves on to the song that just faded in. If the queue was reordered meanwhile, that song is
    /// pulled forward so nothing placed before it gets skipped.
    nonisolated static func advancingCrossfade(
        to incoming: Track,
        queue: [Track],
        currentIndex: Int,
        repeatAll: Bool
    ) -> (queue: [Track], currentIndex: Int) {
        var queue = queue
        let nextIdx = currentIndex + 1
        if let idx = queue.indices.dropFirst(nextIdx).first(where: { queue[$0].id == incoming.id }) {
            queue.insert(queue.remove(at: idx), at: nextIdx)
            return (queue, nextIdx)
        }
        if repeatAll, queue.first?.id == incoming.id {
            return (queue, 0)
        }
        return (queue, queue.firstIndex { $0.id == incoming.id } ?? currentIndex)
    }

    // MARK: - Next, Previous & AutoPlay

    public func next() {
        guard !queue.isEmpty else { return }
        guard let targetIdx = nextPlayableIndex(startingAt: currentIndex + 1) else {
            if isAutoPlayEnabled, let seed = currentTrack {
                startActiveLoad { [weak self] generation in
                    await self?.appendAutoPlayAndAdvance(from: seed, generation: generation)
                }
            } else {
                stopAtQueueEnd()
            }
            return
        }
        releaseCurrent(for: queue[targetIdx])
        currentIndex = targetIdx
        let target = queue[currentIndex]
        if standbyTrack?.id == target.id,
           let asset = standbyAsset,
           let standbyItem = standbyDeck.currentItem,
           standbyItem.status != .failed {
            promoteStandbyToActive(track: target, asset: asset)
        } else {
            startActiveLoad { [weak self] generation in
                await self?.loadAndPlay(track: target, generation: generation)
            }
        }
    }

    public func previous() {
        if position > 3.0 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        let targetIndex: Int
        if currentIndex > 0 {
            targetIndex = currentIndex - 1
        } else if repeatMode == .all {
            targetIndex = queue.count - 1
        } else {
            seek(to: 0)
            return
        }
        playQueueItem(at: targetIndex)
    }

    private func nextPlayableIndex(startingAt start: Int) -> Int? {
        if let idx = firstNonDislikedIndex(from: start) {
            return idx
        }
        guard repeatMode == .all else { return nil }
        return firstNonDislikedIndex(from: 0) ?? 0
    }

    private func firstNonDislikedIndex(from start: Int) -> Int? {
        guard start < queue.count else { return nil }
        guard isSkipDislikedEnabled, let isTrackDisliked else { return start }
        return (start..<queue.count).first { !isTrackDisliked(queue[$0].id) }
    }

    private func appendAutoPlayAndAdvance(from seed: Track, generation: UInt64) async {
        let radioTracks = try? await InnerTubeClient.shared.nextQueue(videoId: seed.id).0
        guard generation == loadGeneration, !Task.isCancelled else { return }
        if let radioTracks {
            let existingIds = Set(queue.map(\.id))
            let extras = radioTracks.filter { !existingIds.contains($0.id) }
            queue.append(contentsOf: extras)
            originalQueue.append(contentsOf: extras)
        }
        guard let nextIdx = Self.indexAfterAutoPlay(currentIndex: currentIndex, count: queue.count) else {
            stopAtQueueEnd()
            return
        }
        currentIndex = nextIdx
        await loadAndPlay(track: queue[currentIndex], generation: generation)
    }

    /// The very next song, which may be one that was added while similar songs were being fetched.
    nonisolated static func indexAfterAutoPlay(currentIndex: Int, count: Int) -> Int? {
        currentIndex + 1 < count ? currentIndex + 1 : nil
    }

    private func stopAtQueueEnd() {
        pause()
        seek(to: 0)
        hasRunOut = true
    }

    func handleEndOfTrack() {
        if pauseAtTrackEnd {
            pauseAtTrackEnd = false
            pause()
            seek(to: 0)
            onPausedAtTrackEnd?()
        } else if abLoop.isActive {
            triggerABLoopJump()
        } else if repeatMode == .one {
            skippedSponsorSegmentIDs.removeAll()
            seek(to: 0)
            resume()
            onTrackRepeated?()
        } else {
            next()
        }
    }

    func scheduleUpcomingPrefetchOrAutoPlay(for track: Track, needMP4: Bool) {
        autoPlayTask?.cancel()
        if queue.count <= 1 && isAutoPlayEnabled {
            let trackId = track.id
            autoPlayTask = Task { [weak self] in
                if let (radioTracks, _) = try? await InnerTubeClient.shared.nextQueue(videoId: trackId) {
                    guard let self, !Task.isCancelled, self.currentTrack?.id == trackId else { return }
                    let rawExtras = radioTracks.filter { $0.id != trackId }
                    let filtered = self.noRepeatInSession
                        ? rawExtras.filter { !self.sessionPlayedIds.contains($0.id) }
                        : rawExtras
                    let extras = filtered.isEmpty ? rawExtras : filtered
                    if !extras.isEmpty && self.queue.count <= 1 && self.isAutoPlayEnabled {
                        self.queue.append(contentsOf: extras)
                        self.originalQueue = self.queue
                    }
                }
            }
        } else if !dataSaverEnabled {
            let upcoming = Array(queue.dropFirst(currentIndex + 1).prefix(2)).map(\.id)
            if !upcoming.isEmpty {
                let quality = effectiveAudioQuality
                Task(priority: .utility) {
                    await streams.prefetch(videoIds: upcoming, quality: quality, preferProgressiveMP4: needMP4)
                }
            }
        }
    }

    func songFailed(_ track: Track, canSkip: Bool = true) {
        guard playWhenReady else { return }
        hasRunOut = true
        failuresInARow += 1
        guard failuresInARow < Self.maxFailuresInARow else { return }
        if heldTrackIds.contains(track.id) {
            next()
            return
        }
        guard canSkip, hasSongAfterCurrent else { return }
        let generation = loadGeneration
        let pause = failedSongPause
        Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard let self, generation == self.loadGeneration, self.playWhenReady, self.hasRunOut else { return }
            self.next()
        }
    }

    private var hasSongAfterCurrent: Bool {
        currentIndex + 1 < queue.count || isAutoPlayEnabled || (repeatMode == .all && queue.count > 1)
    }

    /// Without a connection the next song would fail too, and the listener would lose their place.
    nonisolated static func isConnectionLoss(_ error: any Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed].contains(code)
    }

    // MARK: - The last launch

    /// What to keep for the next launch.
    public var savedQueue: SavedQueue {
        SavedQueue(tracks: queue, unshuffled: isShuffleEnabled ? originalQueue : nil)
    }

    public var savedSpot: SavedSpot {
        SavedSpot(
            trackId: queue.indices.contains(currentIndex) ? queue[currentIndex].id : nil,
            index: currentIndex,
            position: position,
            duration: duration > 0 ? duration : nil,
            isShuffled: isShuffleEnabled,
            repeatMode: repeatMode
        )
    }

    /// Brings back the queue of the last launch, paused. Nothing is fetched until someone presses play.
    /// False when a song was started in the meantime, which wins.
    @discardableResult
    public func restore(_ saved: SavedQueue, at spot: SavedSpot) -> Bool {
        guard queue.isEmpty, currentTrack == nil else { return false }
        isShuffleEnabled = spot.isShuffled
        repeatMode = spot.repeatMode
        guard let place = spot.place(in: saved.tracks) else { return true }
        queue = saved.tracks
        originalQueue = saved.unshuffled ?? saved.tracks
        currentIndex = place.index
        let track = queue[place.index]
        currentTrack = track
        duration = place.duration
        position = place.position
        lastAnchorPosition = place.position
        lastAnchorTimestamp = Date()
        seekRevision &+= 1
        playWhenReady = false
        notifyObservers(force: true)
        return true
    }

    // MARK: - Party guests' songs

    /// The song playing, or the one fading in.
    public var leadTrack: Track? {
        queue.indices.contains(leadIndex) ? queue[leadIndex] : nil
    }

    /// Guest songs that have not played yet, in order.
    public var upcomingHeld: [Track] {
        HeldSongs.upcoming(queue: queue, currentIndex: currentIndex, leadIndex: leadIndex, held: heldTrackIds)
    }

    private var leadIndex: Int {
        HeldSongs.leadIndex(queue: queue, currentIndex: currentIndex, incoming: isCrossfading ? standbyTrack : nil)
    }

    /// Adds a guest's song before the guest song that is `offset`th in line, or after the last one.
    public func insertHeld(_ track: Track, at offset: Int) {
        let held = heldTrackIds
        heldTrackIds.insert(track.id)
        movedHeldIds.remove(track.id)
        if queue.isEmpty {
            play(track: track)
            return
        }
        (queue, currentIndex) = HeldSongs.inserting(
            track,
            at: offset,
            queue: queue,
            currentIndex: currentIndex,
            held: held,
            moved: movedHeldIds,
            incoming: isCrossfading ? standbyTrack : nil
        )
        placeHeldInOriginalQueue(upcomingHeld)
        if !isCrossfading { invalidateStandby() }
        if hasRunOut { next() }
        notifyObservers(force: true)
    }

    /// Takes songs out again if they have not started yet.
    public func removeHeld(_ ids: Set<String>) {
        while let index = queue.indices.dropFirst(leadIndex + 1).first(where: {
            ids.contains(queue[$0].id) && $0 != currentIndex
        }) {
            removeFromQueue(at: index)
        }
    }

    private func waitingHeld(except track: Track) -> [Track] {
        var waiting = upcomingHeld
        if leadIndex != currentIndex, let lead = leadTrack, heldTrackIds.contains(lead.id) {
            waiting.insert(lead, at: 0)
        }
        return waiting.filter { $0.id != track.id }
    }

    func releaseCurrent(for next: Track) {
        guard queue.indices.contains(currentIndex), queue[currentIndex].id != next.id else { return }
        heldTrackIds.remove(queue[currentIndex].id)
    }

    private func placeHeld(_ waiting: [Track]) {
        movedHeldIds = []
        guard !waiting.isEmpty else { return }
        (queue, currentIndex) = HeldSongs.placing(waiting, in: queue, after: currentIndex)
        placeHeldInOriginalQueue(waiting)
    }

    private func placeHeldInOriginalQueue(_ waiting: [Track]) {
        guard isShuffleEnabled else {
            originalQueue = queue
            return
        }
        guard let current = originalQueue.firstIndex(where: { $0.id == queue[currentIndex].id }) else { return }
        originalQueue = HeldSongs.placing(waiting, in: originalQueue, after: current).queue
    }
}
