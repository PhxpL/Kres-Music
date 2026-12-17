import AVFoundation
import Foundation
import Observation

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

@MainActor
@Observable
public final class DualDeckAudioEngine {
    public static let shared = DualDeckAudioEngine()

    public private(set) var currentTrack: Track?
    public private(set) var currentAsset: StreamAsset?
    public private(set) var queue: [Track] = []
    public private(set) var currentIndex: Int = 0
    public private(set) var isPlaying: Bool = false
    public private(set) var isLoading: Bool = false
    public private(set) var position: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var errorMessage: String?

    public var volume: Float = 0.85 {
        didSet {
            let clamped = min(max(volume, 0.0), 1.0)
            if clamped != volume { volume = clamped; return }
            applyDeckVolumes()
            notifyObservers(force: false)
        }
    }
    public var playbackRate: Float = 1.0 {
        didSet {
            let clamped = min(max(playbackRate, 0.5), 2.0)
            if clamped != playbackRate { playbackRate = clamped; return }
            UserDefaults.standard.set(playbackRate, forKey: "rush.playbackRate")
            activeDeck.defaultRate = playbackRate
            if isPlaying { activeDeck.rate = playbackRate }
            notifyObservers(force: true)
        }
    }
    public var dspSettings: AudioDSPSettings = AudioDSPSettings.load() {
        didSet {
            let wasActive = oldValue.isAnyProcessingActive
            let nowActive = dspSettings.isAnyProcessingActive
            AudioDSPProcessor.shared.updateSettings(dspSettings)
            if nowActive && !wasActive, let track = currentTrack, currentAsset?.isHLS == true {
                let resumeAt = position
                let wasPlaying = isPlaying
                Task { await reloadCurrentTrackForDSP(track: track, resumeAt: resumeAt, shouldPlay: wasPlaying) }
            }
        }
    }
    public var crossfadeSeconds: Double = 0 { // 0 = Gapless
        didSet { UserDefaults.standard.set(crossfadeSeconds, forKey: "rush.crossfadeSeconds") }
    }
    public var loudnessNormalization: Bool = true {
        didSet { applyDeckVolumes() }
    }
    public var audioQuality: AudioQuality = .high {
        didSet { UserDefaults.standard.set(audioQuality.rawValue, forKey: "rush.audioQuality") }
    }
    public var repeatMode: RepeatMode = .off
    public var isShuffleEnabled: Bool = false
    public var isAutoPlayEnabled: Bool = true {
        didSet { UserDefaults.standard.set(isAutoPlayEnabled, forKey: "rush.autoPlayEnabled") }
    }

    private var originalQueue: [Track] = []
    private var activeDeck = AVPlayer()
    private var standbyDeck = AVPlayer()
    private var activeTimeObserver: Any?
    private var activeEndObserver: NSObjectProtocol?
    private var activeStatusObserver: NSKeyValueObservation?

    private var activeLoudnessDb: Double?
    private var standbyLoudnessDb: Double?
    private var standbyTrack: Track?
    private var standbyAsset: StreamAsset?
    private var standbyPreparedForTrackId: String?
    private var isCrossfading = false
    private var crossfadeStartDate: Date?
    private var crossfadeTimer: Timer?

    private var lastAnchorPosition: TimeInterval = 0
    private var lastAnchorTimestamp: Date = Date()
    private var lastObserverNotificationDate: Date = .distantPast
    private let observerThrottleInterval: TimeInterval = 1.0

    public var onTrackChanged: ((Track?) -> Void)?
    public var onPlaybackStateChanged: ((Track?, Bool, TimeInterval, TimeInterval) -> Void)?

    public init() {
        self.crossfadeSeconds = UserDefaults.standard.double(forKey: "rush.crossfadeSeconds")
        let savedRate = UserDefaults.standard.float(forKey: "rush.playbackRate")
        self.playbackRate = savedRate >= 0.5 ? min(savedRate, 2.0) : 1.0
        self.dspSettings = AudioDSPSettings.load()
        AudioDSPProcessor.shared.updateSettings(self.dspSettings)
        if let rawQ = UserDefaults.standard.string(forKey: "rush.audioQuality"),
           let q = AudioQuality(rawValue: rawQ) {
            self.audioQuality = q
        }
        self.isAutoPlayEnabled = UserDefaults.standard.object(forKey: "rush.autoPlayEnabled") as? Bool ?? true
        activeDeck.defaultRate = playbackRate
        standbyDeck.defaultRate = playbackRate
        NowPlayingBridge.shared.configure(
            onPlay: { [weak self] in self?.resume() },
            onPause: { [weak self] in self?.pause() },
            onTogglePlayPause: { [weak self] in self?.togglePlayPause() },
            onNext: { [weak self] in self?.next() },
            onPrevious: { [weak self] in self?.previous() },
            onSeek: { [weak self] pos in self?.seek(to: pos) }
        )
    }

    public func volumeUp(step: Float = 0.08) {
        volume = min(1.0, volume + step)
    }

    public func volumeDown(step: Float = 0.08) {
        volume = max(0.0, volume - step)
    }

    public func interpolatedPosition(at date: Date = Date()) -> TimeInterval {
        guard isPlaying, activeDeck.timeControlStatus == .playing || position > 0 else { return position }
        let delta = date.timeIntervalSince(lastAnchorTimestamp) * Double(playbackRate)
        let est = lastAnchorPosition + max(0, delta)
        return duration > 0 ? min(est, duration) : est
    }

    private func makePlayerItem(playbackURL: URL, asset: StreamAsset) async -> AVPlayerItem {
        let item: AVPlayerItem
        if asset.isHLS && !asset.mediaHeaders.isEmpty {
            let avAsset = AVURLAsset(url: playbackURL, options: ["AVURLAssetHTTPHeaderFieldsKey": asset.mediaHeaders])
            item = AVPlayerItem(asset: avAsset)
        } else {
            let avAsset = AVURLAsset(url: playbackURL)
            item = AVPlayerItem(asset: avAsset)
            if !asset.isHLS, let mix = await AudioDSPProcessor.shared.makeAudioMix(for: avAsset) {
                item.audioMix = mix
            }
        }
        item.audioTimePitchAlgorithm = .spectral
        return item
    }

    public func play(track: Track, inQueue newQueue: [Track]? = nil) {
        if let newQueue, !newQueue.isEmpty {
            originalQueue = newQueue
            if isShuffleEnabled {
                var rest = newQueue.filter { $0.id != track.id }.shuffled()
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

        Task {
            await loadAndPlay(track: track)
        }
    }

    public func playNext(_ track: Track) {
        if queue.isEmpty {
            play(track: track)
            return
        }
        let insertIdx = min(currentIndex + 1, queue.count)
        queue.insert(track, at: insertIdx)
        standbyPreparedForTrackId = nil
    }

    public func addToQueue(_ track: Track) {
        if queue.isEmpty {
            play(track: track)
            return
        }
        queue.append(track)
    }

    public func removeFromQueue(at index: Int) {
        guard queue.indices.contains(index), index != currentIndex else { return }
        queue.remove(at: index)
        if index < currentIndex {
            currentIndex = max(0, currentIndex - 1)
        }
        standbyPreparedForTrackId = nil
        notifyObservers(force: true)
    }

    public func clearUpcomingQueue() {
        let nextIdx = currentIndex + 1
        guard nextIdx < queue.count else { return }
        queue.removeSubrange(nextIdx..<queue.count)
        originalQueue = queue
        standbyPreparedForTrackId = nil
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
        if sourceIndex < currentIndex && destinationIndex >= currentIndex {
            currentIndex -= 1
        } else if sourceIndex > currentIndex && destinationIndex <= currentIndex {
            currentIndex += 1
        }
        standbyPreparedForTrackId = nil
        notifyObservers(force: true)
    }

    public func toggleShuffle() {
        isShuffleEnabled.toggle()
        guard let current = currentTrack else { return }
        if isShuffleEnabled {
            var rest = queue.filter { $0.id != current.id }.shuffled()
            rest.insert(current, at: 0)
            queue = rest
            currentIndex = 0
        } else if !originalQueue.isEmpty {
            queue = originalQueue
            currentIndex = queue.firstIndex(where: { $0.id == current.id }) ?? 0
        }
        standbyPreparedForTrackId = nil
        notifyObservers(force: true)
    }

    public func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
        notifyObservers(force: true)
    }

    public func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    public func pause() {
        activeDeck.pause()
        if isCrossfading { standbyDeck.pause() }
        isPlaying = false
        lastAnchorPosition = position
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    public func resume() {
        guard currentTrack != nil else { return }
        activeDeck.defaultRate = playbackRate
        activeDeck.playImmediately(atRate: playbackRate)
        if isCrossfading { standbyDeck.playImmediately(atRate: playbackRate) }
        isPlaying = true
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    public func seek(to seconds: TimeInterval) {
        let clamped = max(0, min(seconds, duration > 0 ? duration : seconds))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        activeDeck.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        position = clamped
        lastAnchorPosition = clamped
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    public func seekBy(_ delta: TimeInterval) {
        guard currentTrack != nil else { return }
        seek(to: position + delta)
    }

    public func stop() {
        pause()
        seek(to: 0)
    }

    public func next() {
        guard !queue.isEmpty else { return }
        if repeatMode == .one {
            seek(to: 0)
            resume()
            return
        }
        let nextIdx = currentIndex + 1
        if nextIdx < queue.count {
            currentIndex = nextIdx
        } else if repeatMode == .all {
            currentIndex = 0
        } else if isAutoPlayEnabled, let seed = currentTrack {
            Task { await appendAutoPlayAndAdvance(from: seed) }
            return
        } else {
            pause()
            seek(to: 0)
            return
        }
        let target = queue[currentIndex]
        if standbyPreparedForTrackId == target.id, let asset = standbyAsset {
            promoteStandbyToActive(track: target, asset: asset)
        } else {
            Task { await loadAndPlay(track: target) }
        }
    }

    private func appendAutoPlayAndAdvance(from seed: Track) async {
        let existingIds = Set(queue.map(\.id))
        if let (radioTracks, _) = try? await InnerTubeClient.shared.nextQueue(videoId: seed.id) {
            let extras = radioTracks.filter { !existingIds.contains($0.id) }
            if !extras.isEmpty {
                let nextIdx = queue.count
                queue.append(contentsOf: extras)
                originalQueue.append(contentsOf: extras)
                currentIndex = nextIdx
                await loadAndPlay(track: queue[currentIndex])
                return
            }
        }
        pause()
        seek(to: 0)
    }

    public func previous() {
        if position > 3.0 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        if currentIndex > 0 {
            currentIndex -= 1
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
        } else {
            seek(to: 0)
            return
        }
        let target = queue[currentIndex]
        Task { await loadAndPlay(track: target) }
    }

    // MARK: - Internal Loading & Dual Deck Transitions

    private func loadAndPlay(track: Track) async {
        cancelCrossfade()
        cleanupActiveObservers()

        currentTrack = track
        isLoading = true
        errorMessage = nil
        position = 0
        duration = track.durationSeconds ?? 0
        lastAnchorPosition = 0
        lastAnchorTimestamp = Date()
        standbyPreparedForTrackId = nil
        onTrackChanged?(track)
        NowPlayingBridge.shared.update(
            track: track,
            isPlaying: false,
            position: 0,
            duration: duration
        )

        do {
            let needMP4 = dspSettings.isAnyProcessingActive
            let asset = try await StreamResolver.shared.resolve(videoId: track.id, quality: audioQuality, preferProgressiveMP4: needMP4)
            guard currentTrack?.id == track.id else { return }

            let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
            let item = await makePlayerItem(playbackURL: playbackURL, asset: asset)
            activeDeck.replaceCurrentItem(with: item)
            activeLoudnessDb = asset.loudnessDb
            currentAsset = asset
            applyDeckVolumes()

            activeDeck.defaultRate = playbackRate
            activeDeck.playImmediately(atRate: playbackRate)
            isPlaying = true
            isLoading = false
            lastAnchorTimestamp = Date()
            attachObservers(to: activeDeck, item: item)
            notifyObservers(force: true)

            // Prefetch upcoming tracks & auto-populate radio queue if AutoPlay is enabled
            if queue.count <= 1 && isAutoPlayEnabled {
                Task {
                    if let (radioTracks, _) = try? await InnerTubeClient.shared.nextQueue(videoId: track.id) {
                        let extras = radioTracks.filter { $0.id != track.id }
                        if !extras.isEmpty && self.queue.count <= 1 && self.isAutoPlayEnabled {
                            self.queue.append(contentsOf: extras)
                            self.originalQueue = self.queue
                        }
                    }
                }
            } else {
                let upcoming = Array(queue.dropFirst(currentIndex + 1).prefix(2)).map(\.id)
                await StreamResolver.shared.prefetch(videoIds: upcoming, quality: audioQuality, preferProgressiveMP4: needMP4)
            }
        } catch {
            isLoading = false
            isPlaying = false
            errorMessage = error.localizedDescription
            notifyObservers(force: true)
        }
    }

    private func reloadCurrentTrackForDSP(track: Track, resumeAt: TimeInterval, shouldPlay: Bool) async {
        guard let asset = try? await StreamResolver.shared.resolve(videoId: track.id, quality: audioQuality, preferProgressiveMP4: true),
              !asset.isHLS,
              currentTrack?.id == track.id else { return }
        cancelCrossfade()
        cleanupActiveObservers()
        let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
        let item = await makePlayerItem(playbackURL: playbackURL, asset: asset)
        activeDeck.replaceCurrentItem(with: item)
        activeLoudnessDb = asset.loudnessDb
        currentAsset = asset
        applyDeckVolumes()
        attachObservers(to: activeDeck, item: item)
        if resumeAt > 0.5 {
            let cmTime = CMTime(seconds: resumeAt, preferredTimescale: 600)
            await activeDeck.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
        if shouldPlay {
            activeDeck.defaultRate = playbackRate
            activeDeck.playImmediately(atRate: playbackRate)
            isPlaying = true
        }
        notifyObservers(force: true)
    }

    private func prepareStandbyNextIfNeeded() {
        guard let nextTrack = peekNextTrack(),
              standbyPreparedForTrackId != nextTrack.id else { return }
        standbyPreparedForTrackId = nextTrack.id

        Task {
            do {
                let needMP4 = dspSettings.isAnyProcessingActive
                let asset = try await StreamResolver.shared.resolve(videoId: nextTrack.id, quality: audioQuality, preferProgressiveMP4: needMP4)
                guard standbyPreparedForTrackId == nextTrack.id else { return }
                let url = await RangeProxyServer.shared.proxiedURL(for: asset)
                let item = await makePlayerItem(playbackURL: url, asset: asset)
                standbyDeck.replaceCurrentItem(with: item)
                standbyDeck.volume = 0
                standbyTrack = nextTrack
                standbyAsset = asset
                standbyLoudnessDb = asset.loudnessDb
                standbyDeck.preroll(atRate: playbackRate) { _ in }
            } catch {
                standbyPreparedForTrackId = nil
            }
        }
    }

    private func beginCrossfadeIfReady() {
        guard !isCrossfading,
              crossfadeSeconds >= 1.0,
              let nextTrack = peekNextTrack(),
              standbyPreparedForTrackId == nextTrack.id,
              standbyDeck.currentItem != nil else { return }

        isCrossfading = true
        crossfadeStartDate = Date()
        standbyDeck.volume = 0
        standbyDeck.defaultRate = playbackRate
        standbyDeck.playImmediately(atRate: playbackRate)

        crossfadeTimer?.invalidate()
        crossfadeTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickCrossfade()
            }
        }
    }

    private func tickCrossfade() {
        guard isCrossfading, let start = crossfadeStartDate else { return }
        let elapsed = Date().timeIntervalSince(start)
        let progress = elapsed / max(crossfadeSeconds, 0.5)
        let gains = EqualPowerCrossfade.gains(progress: progress)

        let outNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        let inNorm = EqualPowerCrossfade.loudnessGain(loudnessDb: standbyLoudnessDb, enabled: loudnessNormalization)
        activeDeck.volume = volume * outNorm * gains.outgoing
        standbyDeck.volume = volume * inNorm * gains.incoming

        if progress >= 1.0, let nextTrack = standbyTrack, let nextAsset = standbyAsset {
            advanceIndexForCrossfade()
            promoteStandbyToActive(track: nextTrack, asset: nextAsset)
        }
    }

    private func promoteStandbyToActive(track: Track, asset: StreamAsset) {
        cancelCrossfade()
        cleanupActiveObservers()
        activeDeck.pause()
        activeDeck.replaceCurrentItem(with: nil)

        swap(&activeDeck, &standbyDeck)
        activeLoudnessDb = standbyLoudnessDb
        standbyLoudnessDb = nil
        standbyTrack = nil
        standbyAsset = nil
        standbyPreparedForTrackId = nil

        currentTrack = track
        currentAsset = asset
        applyDeckVolumes()
        activeDeck.defaultRate = playbackRate
        activeDeck.playImmediately(atRate: playbackRate)
        isPlaying = true
        position = activeDeck.currentTime().seconds.isFinite ? activeDeck.currentTime().seconds : 0
        duration = track.durationSeconds ?? 0
        lastAnchorPosition = position
        lastAnchorTimestamp = Date()

        if let item = activeDeck.currentItem {
            attachObservers(to: activeDeck, item: item)
        }
        onTrackChanged?(track)
        notifyObservers(force: true)
    }

    private func advanceIndexForCrossfade() {
        if currentIndex + 1 < queue.count {
            currentIndex += 1
        } else if repeatMode == .all {
            currentIndex = 0
        }
    }

    private func peekNextTrack() -> Track? {
        guard !queue.isEmpty, repeatMode != .one else { return nil }
        if currentIndex + 1 < queue.count {
            return queue[currentIndex + 1]
        }
        if repeatMode == .all {
            return queue[0]
        }
        return nil
    }

    private func cancelCrossfade() {
        crossfadeTimer?.invalidate()
        crossfadeTimer = nil
        isCrossfading = false
        crossfadeStartDate = nil
    }

    private func applyDeckVolumes() {
        if !isCrossfading {
            let norm = EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
            activeDeck.volume = volume * norm
        }
    }

    private func attachObservers(to player: AVPlayer, item: AVPlayerItem) {
        activeStatusObserver = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if observedItem.status == .failed {
                    self.isPlaying = false
                    self.isLoading = false
                    self.errorMessage = observedItem.error?.localizedDescription ?? "Playback failed"
                    self.notifyObservers(force: true)
                } else if observedItem.status == .readyToPlay {
                    let dur = observedItem.duration.seconds
                    if dur.isFinite && dur > 0 {
                        self.duration = dur
                        self.notifyObservers(force: true)
                    }
                }
            }
        }

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        activeTimeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite {
                    self.position = sec
                    self.lastAnchorPosition = sec
                    self.lastAnchorTimestamp = Date()
                }
                let previousDuration = self.duration
                let itemDur = item.duration.seconds
                if itemDur.isFinite && itemDur > 0 {
                    self.duration = itemDur
                }
                let remaining = self.duration - self.position
                if self.duration > 5 && remaining <= 15 {
                    self.prepareStandbyNextIfNeeded()
                }
                if self.crossfadeSeconds >= 1.0 && self.duration > self.crossfadeSeconds + 2 && remaining <= self.crossfadeSeconds {
                    self.beginCrossfadeIfReady()
                }
                let durationResolved = previousDuration <= 0 && self.duration > 0
                self.notifyObservers(force: durationResolved)
            }
        }

        activeEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isCrossfading else { return }
                self.next()
            }
        }
    }

    private func cleanupActiveObservers() {
        activeStatusObserver?.invalidate()
        activeStatusObserver = nil
        if let obs = activeTimeObserver {
            activeDeck.removeTimeObserver(obs)
            activeTimeObserver = nil
        }
        if let endObs = activeEndObserver {
            NotificationCenter.default.removeObserver(endObs)
            activeEndObserver = nil
        }
    }

    private func notifyObservers(force: Bool = false) {
        let now = Date()
        if !force, now.timeIntervalSince(lastObserverNotificationDate) < observerThrottleInterval {
            return
        }
        lastObserverNotificationDate = now
        NowPlayingBridge.shared.update(
            track: currentTrack,
            isPlaying: isPlaying,
            position: position,
            duration: duration
        )
        onPlaybackStateChanged?(currentTrack, isPlaying, position, duration)
    }
}
