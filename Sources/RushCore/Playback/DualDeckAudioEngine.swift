import AVFoundation
import Foundation
import Observation
import os

private let playbackLog = Logger(subsystem: "com.kresmusic.player", category: "Playback")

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

    public private(set) var currentTrack: Track? {
        didSet { if currentTrack?.id != oldValue?.id { dropScratch() } }
    }
    public private(set) var currentAsset: StreamAsset?
    public private(set) var queue: [Track] = [] {
        didSet { queueRevision &+= 1 }
    }
    /// Goes up whenever the queue may have changed, so it is saved only then.
    @ObservationIgnored public private(set) var queueRevision: UInt64 = 0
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
            // Muting is not remembered, so the app never opens silent.
            if volume > 0 { UserDefaults.standard.set(volume, forKey: "rush.volume") }
            applyDeckVolumes()
            notifyObservers(force: false)
        }
    }
    /// Extra output gain for the sleep-timer fade; `volume` keeps the listener's own level.
    public var sleepFadeGain: Float = 1.0 {
        didSet { applyDeckVolumes() }
    }
    private var volumeBeforeMute: Float?
    public var playbackRate: Float = 1.0 {
        didSet {
            let clamped = min(max(playbackRate, 0.5), 2.0)
            if clamped != playbackRate { playbackRate = clamped; return }
            UserDefaults.standard.set(playbackRate, forKey: "rush.playbackRate")
            activeDeck.defaultRate = playbackRate
            standbyDeck.defaultRate = playbackRate
            if isPlaying {
                activeDeck.rate = playbackRate
                if isCrossfading {
                    standbyDeck.rate = playbackRate
                }
            }
            notifyObservers(force: true)
        }
    }
    public var dspSettings: AudioDSPSettings = AudioDSPProcessor.shared.currentSettings() {
        didSet {
            let wasActive = oldValue.needsTap
            let nowActive = dspSettings.needsTap
            AudioDSPProcessor.shared.updateSettings(dspSettings)
            if nowActive && !wasActive {
                if standbyAsset?.isHLS == true {
                    invalidateStandby()
                }
                // A load still in flight re-checks DSP itself; restarting here would strand it.
                if !isLoading, let track = currentTrack, currentAsset?.isHLS == true {
                    let resumeAt = position
                    let wasPlaying = isPlaying
                    startActiveLoad { [weak self] generation in
                        await self?.reloadCurrentTrackForDSP(
                            track: track,
                            resumeAt: resumeAt,
                            generation: generation
                        )
                    }
                    playWhenReady = wasPlaying
                }
            }
        }
    }
    public var crossfadeSeconds: Double = 0 { // 0 = Gapless, 1...12 = Equal-Power Crossfade
        didSet {
            let clamped = min(max(crossfadeSeconds, 0.0), 12.0)
            if clamped != crossfadeSeconds { crossfadeSeconds = clamped; return }
            UserDefaults.standard.set(crossfadeSeconds, forKey: "rush.crossfadeSeconds")
        }
    }
    /// Times crossfades to vocal-free outro & intro windows using synced lyrics and keeps same-album tracks gapless.
    public var smartMixEnabled: Bool = false {
        didSet { UserDefaults.standard.set(smartMixEnabled, forKey: "rush.smartMixEnabled") }
    }
    private var activeCrossfadeSeconds: Double = 0
    private var currentLyricsCache: (trackId: String, doc: LyricDocument?)?
    private var nextLyricsCache: (trackId: String, doc: LyricDocument?)?
    public var loudnessNormalization: Bool = true {
        didSet {
            UserDefaults.standard.set(loudnessNormalization, forKey: "rush.loudnessNormalization")
            applyDeckVolumes()
        }
    }
    public var skipSilence: Bool = false {
        didSet {
            UserDefaults.standard.set(skipSilence, forKey: "rush.skipSilence")
            if !skipSilence {
                resetSkipSilence()
            }
        }
    }
    public var dolbyAtmosMode: DolbyAtmosMode = .automatic {
        didSet {
            UserDefaults.standard.set(dolbyAtmosMode.rawValue, forKey: "rush.dolbyAtmosMode")
            let formats = dolbyAtmosMode.spatializationFormats
            activeDeck.currentItem?.allowedAudioSpatializationFormats = formats
            standbyDeck.currentItem?.allowedAudioSpatializationFormats = formats
            if let liveAudioFormat {
                let passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: dolbyAtmosMode, format: liveAudioFormat)
                self.liveAudioFormat = liveAudioFormat.withSpatialPassthrough(passthrough)
            }
            if let standby = standbyAudioFormat {
                standbyAudioFormat = standby.applyingAtmosMode(dolbyAtmosMode)
            }
        }
    }
    public private(set) var liveAudioFormat: LiveAudioFormat?
    public var noRepeatInSession: Bool = false {
        didSet { UserDefaults.standard.set(noRepeatInSession, forKey: "rush.noRepeatInSession") }
    }
    public var fadeOutOnPause: Bool = true {
        didSet { UserDefaults.standard.set(fadeOutOnPause, forKey: "rush.fadeOutOnPause") }
    }
    @ObservationIgnored private var sessionPlayedIds: Set<String> = []
    public private(set) var isSkippingSilence: Bool = false
    public private(set) var liveSampleRateHz: Double = 0
    @ObservationIgnored internal private(set) var standbyAudioFormat: PendingAudioFormat?
    @ObservationIgnored private var silenceSkipper = SilenceSkipper()
    @ObservationIgnored private var silenceProbeBuffer = [Float](repeating: 0, count: 4096)
    public var audioQuality: AudioQuality = .high {
        didSet {
            UserDefaults.standard.set(audioQuality.rawValue, forKey: "rush.audioQuality")
            guard audioQuality != oldValue else { return }
            applyPeakBitRateLimit()
        }
    }
    /// Runtime override driven by Data Saver mode; never overwrites saved ``audioQuality``.
    public var dataSaverEnabled: Bool = false {
        didSet {
            guard dataSaverEnabled != oldValue else { return }
            applyPeakBitRateLimit()
        }
    }
    public var effectiveAudioQuality: AudioQuality {
        dataSaverEnabled ? .low : audioQuality
    }
    private func applyPeakBitRateLimit() {
        let peak = effectiveAudioQuality.hlsPeakBitRate
        if currentAsset?.isHLS == true {
            activeDeck.currentItem?.preferredPeakBitRate = peak
        }
        if standbyAsset?.isHLS == true {
            standbyDeck.currentItem?.preferredPeakBitRate = peak
        }
    }
    public var repeatMode: RepeatMode = .off
    public var isShuffleEnabled: Bool = false
    public var isAutoPlayEnabled: Bool = true {
        didSet { UserDefaults.standard.set(isAutoPlayEnabled, forKey: "rush.autoPlayEnabled") }
    }
    /// Applies ``VolumeCurve`` power mapping (`x^2.5`) so low volume steps are finer.
    public var isSmoothVolumeEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isSmoothVolumeEnabled, forKey: "rush.smoothVolume")
            applyDeckVolumes()
        }
    }
    /// Automatically skips SponsorBlock intro/outro/non-music segments on YouTube tracks.
    public var isSponsorBlockEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isSponsorBlockEnabled, forKey: "rush.sponsorBlock")
            if !isSponsorBlockEnabled {
                resetSponsorBlock()
            } else if let id = currentTrack?.id {
                loadSponsorSegmentsIfNeeded(for: id)
            }
        }
    }
    /// Automatically skips tracks marked disliked when advancing the queue.
    public var isSkipDislikedEnabled: Bool = false {
        didSet { UserDefaults.standard.set(isSkipDislikedEnabled, forKey: "rush.skipDisliked") }
    }
    /// Host hook for remote command center Like action (Control Center / Lock Screen).
    public var onRemoteLike: (@MainActor () -> Void)?
    /// Host hook to check whether a track is disliked (used by Skip Disliked Songs).
    public var isTrackDisliked: (@MainActor (String) -> Bool)?

    private var activeSponsorSegments: [SponsorBlockSegment] = []
    private var skippedSponsorSegmentIDs: Set<String> = []
    private var sponsorBlockVideoId: String?
    private var sponsorBlockTask: Task<Void, Never>?

    /// Set by the sleep timer: stop when the current track finishes instead of advancing.
    public var pauseAtTrackEnd = false

    /// Songs added by party guests. They stay right after the current song when the rest of the
    /// queue is replaced or shuffled.
    public var heldTrackIds: Set<String> = []
    /// Guest songs the host dragged further down.
    private var movedHeldIds: Set<String> = []
    /// Songs in a row that would not play. Without a connection none would.
    private var failuresInARow = 0
    private static let maxFailuresInARow = 3
    /// How long the error stays on screen before the next song starts.
    var failedSongPause: Duration = .milliseconds(1500)

    private var originalQueue: [Track] = []
    /// Playback stopped because nothing was left or a song would not play, not because someone paused it.
    private var hasRunOut = false
    /// Play/pause intent while a load is in flight.
    private var playWhenReady = true
    private var standbyFailedTrackId: String?
    private let streams: any StreamResolving
    private(set) var activeDeck = AVPlayer()
    /// The active deck still holds the previous song while the next one loads; it must stay silent.
    private var activeDeckIsRetired = false
    private var standbyDeck = AVPlayer()
    private var activeTimeObserver: Any?
    private var activeEndObserver: NSObjectProtocol?
    private var activeStatusObserver: NSKeyValueObservation?
    private var standbyStatusObserver: NSKeyValueObservation?

    private var activeLoudnessDb: Double?
    private var standbyLoudnessDb: Double?
    private var standbyTrack: Track?
    private var standbyAsset: StreamAsset?
    private var standbyPreparedForTrackId: String?
    private var standbyReady = false
    private var isCrossfading = false
    private var crossfadeStartDate: Date?
    private var crossfadeElapsedBeforePause: TimeInterval = 0
    private var crossfadeTimer: Timer?
    private var fadeInTimer: Timer?
    private var fadeOutTimer: Timer?

    private var loadGeneration: UInt64 = 0
    private var standbyGeneration: UInt64 = 0
    private var activeLoadTask: Task<Void, Never>?
    private var standbyLoadTask: Task<Void, Never>?
    private var autoPlayTask: Task<Void, Never>?

    private var lastAnchorPosition: TimeInterval = 0
    private var lastAnchorTimestamp: Date = Date()
    private var lastObserverNotificationDate: Date = .distantPast
    private let observerThrottleInterval: TimeInterval = 1.0

    public var onTrackChanged: ((Track?) -> Void)?
    public var onPlaybackStateChanged: ((Track?, Bool, TimeInterval, TimeInterval) -> Void)?
    public var onPausedAtTrackEnd: (() -> Void)?
    public var onTrackRepeated: (() -> Void)?

    public convenience init() {
        self.init(streams: StreamResolver.shared)
    }

    init(streams: any StreamResolving) {
        self.streams = streams
        if let savedVolume = UserDefaults.standard.object(forKey: "rush.volume") as? Float, savedVolume > 0 {
            self.volume = min(savedVolume, 1.0)
        }
        let savedCrossfade = UserDefaults.standard.double(forKey: "rush.crossfadeSeconds")
        self.crossfadeSeconds = min(max(savedCrossfade, 0.0), 12.0)
        self.smartMixEnabled = UserDefaults.standard.bool(forKey: "rush.smartMixEnabled")
        self.loudnessNormalization = UserDefaults.standard.object(forKey: "rush.loudnessNormalization") as? Bool ?? true
        self.skipSilence = UserDefaults.standard.bool(forKey: "rush.skipSilence")
        if let rawAtmos = UserDefaults.standard.string(forKey: "rush.dolbyAtmosMode"),
           let atmos = DolbyAtmosMode(rawValue: rawAtmos) {
            self.dolbyAtmosMode = atmos
        }
        self.noRepeatInSession = UserDefaults.standard.bool(forKey: "rush.noRepeatInSession")
        self.fadeOutOnPause = UserDefaults.standard.object(forKey: "rush.fadeOutOnPause") as? Bool ?? true
        let savedRate = UserDefaults.standard.float(forKey: "rush.playbackRate")
        self.playbackRate = savedRate >= 0.5 ? min(savedRate, 2.0) : 1.0
        if let rawQ = UserDefaults.standard.string(forKey: "rush.audioQuality"),
           let q = AudioQuality(rawValue: rawQ) {
            self.audioQuality = q
        }
        self.isAutoPlayEnabled = UserDefaults.standard.object(forKey: "rush.autoPlayEnabled") as? Bool ?? true
        self.isSmoothVolumeEnabled = UserDefaults.standard.object(forKey: "rush.smoothVolume") as? Bool ?? false
        self.isSponsorBlockEnabled = UserDefaults.standard.object(forKey: "rush.sponsorBlock") as? Bool ?? false
        self.isSkipDislikedEnabled = UserDefaults.standard.object(forKey: "rush.skipDisliked") as? Bool ?? false
        activeDeck.defaultRate = playbackRate
        standbyDeck.defaultRate = playbackRate
        #if os(iOS)
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, policy: .longFormAudio)
            try audioSession.setActive(true)
        } catch {
            playbackLog.error("Failed to configure AVAudioSession: \(error.localizedDescription)")
        }
        #endif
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

    public func volumeUp(step: Float = 0.08) {
        volume = min(1.0, volume + step)
    }

    public func volumeDown(step: Float = 0.08) {
        volume = max(0.0, volume - step)
    }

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

    public func interpolatedPosition(at date: Date = Date()) -> TimeInterval {
        // A buffering player is not advancing, so neither is the clock.
        guard isPlaying, activeDeck.timeControlStatus == .playing else { return position }
        // Reports arrive every quarter second. Guessing much further ahead than that means
        // the anchor is stale, as just after a stall.
        let elapsed = min(max(0, date.timeIntervalSince(lastAnchorTimestamp)), 0.5)
        let est = lastAnchorPosition + elapsed * Double(playbackRate)
        return duration > 0 ? min(est, duration) : est
    }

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

    private func commitAudioFormat(_ pending: PendingAudioFormat) {
        liveAudioFormat = pending.format
        if let rate = pending.sampleRateHz, rate > 0 {
            liveSampleRateHz = rate
        }
    }

    private func makePlayerItem(
        playbackURL: URL,
        asset: StreamAsset
    ) async -> (item: AVPlayerItem, pendingFormat: PendingAudioFormat) {
        let item: AVPlayerItem
        let inspected: LiveAudioFormat?
        let passthrough: Bool
        if asset.isHLS && !asset.mediaHeaders.isEmpty {
            let avAsset = AVURLAsset(url: playbackURL, options: ["AVURLAssetHTTPHeaderFieldsKey": asset.mediaHeaders])
            inspected = await LiveAudioFormat.inspect(asset: avAsset)
            passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: dolbyAtmosMode, format: inspected)
            item = AVPlayerItem(asset: avAsset)
        } else {
            let avAsset = AVURLAsset(url: playbackURL)
            inspected = await LiveAudioFormat.inspect(asset: avAsset)
            passthrough = LiveAudioFormat.shouldPassthroughAtmos(mode: dolbyAtmosMode, format: inspected)
            item = AVPlayerItem(asset: avAsset)
            // Preserve genuine multichannel / Dolby Atmos tracks untouched by the stereo DSP tap.
            if !asset.isHLS && !passthrough, let mix = await AudioDSPProcessor.shared.makeAudioMix(for: avAsset) {
                item.audioMix = mix
            }
        }
        item.allowedAudioSpatializationFormats = dolbyAtmosMode.spatializationFormats
        let pendingFormat = PendingAudioFormat.from(inspected: inspected, passthrough: passthrough)
        if asset.isHLS {
            item.preferredPeakBitRate = effectiveAudioQuality.hlsPeakBitRate
        }
        item.audioTimePitchAlgorithm = .spectral
        // AVPlayer reads YouTube's audio files as twice their length, then plays silence to the end.
        if let seconds = asset.durationSeconds {
            item.forwardPlaybackEndTime = CMTime(seconds: seconds, preferredTimescale: 600)
        }
        return (item, pendingFormat)
    }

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
        if !isCrossfading {
            invalidateStandby()
        }
        if hasRunOut {
            next()
        }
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

    /// Guest songs that must survive a change of queue. One that was only fading in counts too,
    /// since the change cuts it off.
    private func waitingHeld(except track: Track) -> [Track] {
        var waiting = upcomingHeld
        if leadIndex != currentIndex, let lead = leadTrack, heldTrackIds.contains(lead.id) {
            waiting.insert(lead, at: 0)
        }
        return waiting.filter { $0.id != track.id }
    }

    /// A guest's song has had its turn once playback moves on, even if it is in the queue again.
    private func releaseCurrent(for next: Track) {
        guard queue.indices.contains(currentIndex), queue[currentIndex].id != next.id else { return }
        heldTrackIds.remove(queue[currentIndex].id)
    }

    /// A song that will not play is passed over, so one of them never ends the music. A guest's song
    /// goes at once, since guests cannot press Next; any other shows its error for a moment first.
    private func songFailed(_ track: Track, canSkip: Bool = true) {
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
            // Anything the listener did meanwhile wins.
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
        if !isShuffleEnabled {
            originalQueue = queue
        }
        if !isCrossfading {
            invalidateStandby()
        }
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
            if originalQueue.isEmpty {
                originalQueue = queue
            }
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
        if !isCrossfading {
            invalidateStandby()
        }
        notifyObservers(force: true)
    }

    public func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    public func pause() {
        playWhenReady = false
        isPlaying = false
        if isCrossfading {
            standbyDeck.pause()
            if let start = crossfadeStartDate {
                crossfadeElapsedBeforePause += max(0, Date().timeIntervalSince(start))
                crossfadeStartDate = nil
            }
            crossfadeTimer?.invalidate()
            crossfadeTimer = nil
        }
        if fadeOutOnPause && activeDeck.timeControlStatus == .playing && activeDeck.volume > 0.005 {
            let resumeVolume = activeDeck.volume
            fadeOutActiveDeck(duration: 0.3, pauseOnComplete: true, restoreVolume: resumeVolume)
        } else {
            cancelMicroFades()
            activeDeck.pause()
        }
        lastAnchorPosition = position
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    public func resume() {
        guard let track = currentTrack else { return }
        hasRunOut = false
        playWhenReady = true
        if isLoading {
            // The deck still holds the previous item; the pending load starts playback.
            isPlaying = true
            notifyObservers(force: true)
            return
        }
        if activeDeck.currentItem == nil || activeDeck.currentItem?.status == .failed {
            failuresInARow = 0
            // A queue from the last launch, or a song that broke off, goes on where it was.
            let startAt = position
            startActiveLoad { [weak self] generation in
                await self?.loadAndPlay(track: track, generation: generation, startAt: startAt)
            }
            return
        }
        activeDeck.defaultRate = playbackRate
        activeDeck.playImmediately(atRate: playbackRate)
        if isCrossfading {
            standbyDeck.defaultRate = playbackRate
            standbyDeck.playImmediately(atRate: playbackRate)
            crossfadeStartDate = Date()
            scheduleCrossfadeTimer()
        }
        isPlaying = true
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    public func seek(to seconds: TimeInterval) {
        hasRunOut = false
        resetSkipSilence()
        if isCrossfading {
            cancelCrossfade()
            invalidateStandby()
            applyDeckVolumes()
        }
        // The upper bound keeps absurd remote values away from integer conversions.
        let clamped = max(0, min(seconds, duration > 0 ? duration : 86_400))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 90_000)
        activeDeck.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
        position = clamped
        lastAnchorPosition = clamped
        lastAnchorTimestamp = Date()
        notifyObservers(force: true)
    }

    // MARK: - A hand on the record

    public var isScratching: Bool { scratchTime != nil }
    /// Where the hand holds the song, while there is one.
    public private(set) var scratchTime: TimeInterval?
    @ObservationIgnored private var scratchPlayer: ScratchPlayer?
    private static let scratchReach: TimeInterval = 9

    /// Without the sound of the last seconds the record still turns, silently.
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

    /// The song goes on from where the record was let go.
    public func endScratch() {
        guard let time = scratchTime else { return }
        scratchPlayer?.stop()
        scratchPlayer = nil
        scratchTime = nil
        seek(to: time)
        applyDeckVolumes()
    }

    /// Another song is on: the old record is not there any more.
    private func dropScratch() {
        guard isScratching else { return }
        scratchPlayer?.stop()
        scratchPlayer = nil
        scratchTime = nil
        applyDeckVolumes()
    }

    public func seekBy(_ delta: TimeInterval) {
        guard currentTrack != nil else { return }
        seek(to: position + delta)
    }

    public func stop() {
        if isCrossfading {
            cancelCrossfade()
            invalidateStandby()
            applyDeckVolumes()
        }
        pause()
        seek(to: 0)
    }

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
        startActiveLoad { [weak self] generation in
            await self?.loadAndPlay(track: target, generation: generation)
        }
    }

    // MARK: - Internal Loading & Dual Deck Transitions

    private func handleEndOfTrack() {
        if pauseAtTrackEnd {
            pauseAtTrackEnd = false
            pause()
            seek(to: 0)
            onPausedAtTrackEnd?()
        } else if repeatMode == .one {
            skippedSponsorSegmentIDs.removeAll()
            seek(to: 0)
            resume()
            onTrackRepeated?()
        } else {
            next()
        }
    }

    private func startActiveLoad(_ work: @escaping @MainActor (UInt64) async -> Void) {
        loadGeneration &+= 1
        let generation = loadGeneration
        hasRunOut = false
        playWhenReady = true
        activeLoadTask?.cancel()
        autoPlayTask?.cancel()
        autoPlayTask = nil
        activeLoadTask = Task {
            await work(generation)
        }
    }

    private func loadAndPlay(track: Track, generation: UInt64, startAt: TimeInterval = 0) async {
        guard generation == loadGeneration, !Task.isCancelled else { return }
        cancelCrossfade()
        invalidateStandby()
        standbyFailedTrackId = nil
        cleanupActiveObservers()

        let wasPlayingPrevious = isPlaying && activeDeck.currentItem != nil
        if wasPlayingPrevious {
            fadeOutActiveDeck(duration: 0.14)
        }

        activeDeckIsRetired = true
        currentTrack = track
        sessionPlayedIds.insert(track.id)
        isLoading = true
        errorMessage = nil
        position = startAt
        // Going on halfway, the length is already known.
        duration = startAt > 0 && duration > 0 ? duration : track.durationSeconds ?? 0
        lastAnchorPosition = startAt
        lastAnchorTimestamp = Date()
        onTrackChanged?(track)
        NowPlayingBridge.shared.update(
            track: track,
            isPlaying: false,
            position: startAt,
            duration: duration,
            playbackRate: playbackRate
        )

        do {
            await AppNetwork.shared.waitUntilConfigured()
            let needMP4 = requiresProgressiveStream
            let quality = effectiveAudioQuality
            var asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: needMP4)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            if asset.isHLS && !needMP4 && dspSettings.needsTap {
                // DSP was switched on while resolving; taps need a progressive stream.
                asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: true)
                guard generation == loadGeneration, !Task.isCancelled else { return }
            }

            try rejectUnproxiable(asset)

            let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
            guard generation == loadGeneration, !Task.isCancelled else { return }

            let prepared = await makePlayerItem(playbackURL: playbackURL, asset: asset)
            guard generation == loadGeneration, !Task.isCancelled else { return }
            let item = prepared.item

            cleanupActiveObservers()
            cancelMicroFades()
            activeDeck.replaceCurrentItem(with: item)
            activeDeckIsRetired = false
            activeLoudnessDb = asset.loudnessDb
            currentAsset = asset
            commitAudioFormat(prepared.pendingFormat)

            let targetVol = outputVolume * EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
            let fadeIn = wasPlayingPrevious && playWhenReady
            activeDeck.volume = fadeIn ? 0 : targetVol
            activeDeck.defaultRate = playbackRate
            if startAt > 0.5 {
                await activeDeck.seek(
                    to: CMTime(seconds: startAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero
                )
                guard generation == loadGeneration, !Task.isCancelled else { return }
            }
            if playWhenReady {
                activeDeck.playImmediately(atRate: playbackRate)
            }
            if fadeIn {
                fadeInActiveDeck(to: targetVol, duration: 0.18)
            }
            isPlaying = playWhenReady
            isLoading = false
            lastAnchorTimestamp = Date()
            attachObservers(to: activeDeck, item: item)
            notifyObservers(force: true)

            scheduleUpcomingPrefetchOrAutoPlay(for: track, needMP4: needMP4)
        } catch {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            cancelMicroFades()
            // Drop the previous item so it cannot keep playing (or resume) under the new track's name.
            activeDeck.pause()
            activeDeck.replaceCurrentItem(with: nil)
            currentAsset = nil
            isLoading = false
            isPlaying = false
            errorMessage = error.localizedDescription
            notifyObservers(force: true)
            songFailed(track, canSkip: !Self.isConnectionLoss(error))
        }
    }

    private func scheduleUpcomingPrefetchOrAutoPlay(for track: Track, needMP4: Bool) {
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

    private func reloadCurrentTrackForDSP(track: Track, resumeAt: TimeInterval, generation: UInt64) async {
        guard let asset = try? await streams.resolve(videoId: track.id, quality: effectiveAudioQuality, preferProgressiveMP4: true),
              !asset.isHLS,
              generation == loadGeneration,
              !Task.isCancelled,
              currentTrack?.id == track.id else {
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
        let item = prepared.item

        cancelCrossfade()
        invalidateStandby()
        cleanupActiveObservers()
        activeDeck.replaceCurrentItem(with: item)
        activeDeckIsRetired = false
        activeLoudnessDb = asset.loudnessDb
        currentAsset = asset
        commitAudioFormat(prepared.pendingFormat)
        applyDeckVolumes()
        attachObservers(to: activeDeck, item: item)
        if resumeAt > 0.5 {
            let cmTime = CMTime(seconds: resumeAt, preferredTimescale: 600)
            await activeDeck.seek(to: cmTime, toleranceBefore: .zero, toleranceAfter: .zero)
            guard generation == loadGeneration, !Task.isCancelled else { return }
        }
        if playWhenReady {
            activeDeck.defaultRate = playbackRate
            activeDeck.playImmediately(atRate: playbackRate)
            isPlaying = true
            lastAnchorPosition = resumeAt
            lastAnchorTimestamp = Date()
        }
        notifyObservers(force: true)
    }

    /// Audio taps and the proxy both need a stream that goes through `RangeProxyServer`.
    private var requiresProgressiveStream: Bool {
        dspSettings.needsTap || AppNetwork.shared.isProxied
    }

    private func rejectUnproxiable(_ asset: StreamAsset) throws {
        if asset.isHLS && AppNetwork.shared.isProxied {
            throw InnerTubeError.unplayable(String(localized: "Songs that are only offered as HLS won't play through a proxy."))
        }
    }

    /// The proxy changed: drop everything fetched over the old route and reload the current track.
    public func networkRouteChanged() {
        invalidateStandby()
        standbyFailedTrackId = nil
        cancelCrossfade()
        cancelMicroFades()
        let track = currentTrack
        let resumeAt = position
        let wasPlaying = isPlaying
        let wasLoading = isLoading
        if track != nil {
            activeDeck.pause()
            cleanupActiveObservers()
            activeDeck.replaceCurrentItem(with: nil)
            currentAsset = nil
        }
        startActiveLoad { [weak self, streams] generation in
            await InnerTubeClient.shared.resetSessionCache()
            await streams.clearCache()
            await RangeProxyServer.shared.reset()
            guard let track else { return }
            if wasLoading {
                await self?.loadAndPlay(track: track, generation: generation)
            } else {
                await self?.reloadCurrentTrackForDSP(track: track, resumeAt: resumeAt, generation: generation)
            }
        }
        if track != nil && !wasLoading {
            playWhenReady = wasPlaying
        }
    }

    private func invalidateStandby() {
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

    private func prepareStandbyNextIfNeeded() {
        guard let nextTrack = peekNextTrack(),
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
                let item = prepared.item

                self.standbyDeck.pause()
                self.standbyDeck.defaultRate = self.playbackRate
                self.standbyDeck.replaceCurrentItem(with: item)
                self.standbyDeck.volume = 0
                self.standbyTrack = nextTrack
                self.standbyAsset = asset
                self.standbyLoudnessDb = asset.loudnessDb
                self.standbyAudioFormat = prepared.pendingFormat
                self.standbyReady = false

                let standbyItemId = ObjectIdentifier(item)
                self.standbyStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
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
                            engine.dropCachedStream(for: nextTrack.id)
                            engine.invalidateStandby()
                            engine.standbyFailedTrackId = nextTrack.id
                        }
                    }
                }
            } catch {
                if self.standbyGeneration == gen {
                    self.standbyPreparedForTrackId = nil
                    self.standbyFailedTrackId = nextTrack.id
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
        if let currentTrackId {
            currentLyricsCache = (currentTrackId, current)
        }
        if let nextTrackId {
            nextLyricsCache = (nextTrackId, next)
        }
    }

    private func plannedCrossfadeSeconds() -> Double {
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

    private func beginCrossfadeIfReady() {
        let targetCrossfade = plannedCrossfadeSeconds()
        guard isPlaying,
              !isCrossfading,
              !pauseAtTrackEnd,
              targetCrossfade >= 1.0,
              let nextTrack = peekNextTrack(),
              standbyTrack?.id == nextTrack.id,
              let standbyItem = standbyDeck.currentItem,
              standbyItem.status != .failed else { return }

        isCrossfading = true
        activeCrossfadeSeconds = targetCrossfade
        crossfadeElapsedBeforePause = 0
        crossfadeStartDate = Date()
        standbyDeck.volume = 0
        standbyDeck.defaultRate = playbackRate
        standbyDeck.playImmediately(atRate: playbackRate)

        scheduleCrossfadeTimer()
    }

    private func scheduleCrossfadeTimer() {
        crossfadeTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickCrossfade()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        crossfadeTimer = timer
    }

    private func currentCrossfadeProgress() -> Double {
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

    private func promoteStandbyToActive(track: Track, asset: StreamAsset) {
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

        cancelCrossfade()
        cleanupActiveObservers()
        activeDeck.pause()
        activeDeck.replaceCurrentItem(with: nil)

        swap(&activeDeck, &standbyDeck)
        activeDeckIsRetired = false
        activeLoudnessDb = standbyLoudnessDb
        let promotedFormat = standbyAudioFormat
        standbyLoudnessDb = nil
        standbyAudioFormat = nil
        standbyTrack = nil
        standbyAsset = nil
        standbyPreparedForTrackId = nil
        standbyReady = false

        currentTrack = track
        currentAsset = asset
        if let promotedFormat {
            commitAudioFormat(promotedFormat)
        }
        isLoading = false
        errorMessage = nil
        applyDeckVolumes()
        activeDeck.defaultRate = playbackRate
        activeDeck.playImmediately(atRate: playbackRate)
        isPlaying = true

        let itemDur = activeDeck.currentItem?.playableSeconds
        position = activeDeck.currentTime().seconds.isFinite ? activeDeck.currentTime().seconds : 0
        if let itemDur, itemDur.isFinite && itemDur > 0 {
            duration = itemDur
        } else {
            duration = track.durationSeconds ?? 0
        }
        lastAnchorPosition = position
        lastAnchorTimestamp = Date()

        if let item = activeDeck.currentItem {
            attachObservers(to: activeDeck, item: item)
        }
        onTrackChanged?(track)
        notifyObservers(force: true)
        scheduleUpcomingPrefetchOrAutoPlay(for: track, needMP4: requiresProgressiveStream)
    }

    private func advanceIndexForCrossfade(to targetTrack: Track) {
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
                // Repeat-all is wrapping around to the first song.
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
        crossfadeElapsedBeforePause = 0
    }

    private func cancelMicroFades() {
        fadeOutTimer?.invalidate()
        fadeOutTimer = nil
        fadeInTimer?.invalidate()
        fadeInTimer = nil
    }

    private func fadeOutActiveDeck(duration: TimeInterval, pauseOnComplete: Bool = false, restoreVolume: Float? = nil) {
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
                let t = min(max(Date().timeIntervalSince(start) / max(duration, 0.05), 0.0), 1.0)
                // Smooth cosine fade-out curve
                self.activeDeck.volume = startVol * Float(cos(t * .pi / 2.0))
                if t >= 1.0 {
                    self.fadeOutTimer?.invalidate()
                    self.fadeOutTimer = nil
                    if pauseOnComplete {
                        self.activeDeck.pause()
                        if let restoreVolume {
                            self.activeDeck.volume = restoreVolume
                        }
                    }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fadeOutTimer = timer
    }

    private func fadeInActiveDeck(to targetVol: Float, duration: TimeInterval) {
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
                let t = min(max(Date().timeIntervalSince(start) / max(duration, 0.05), 0.0), 1.0)
                let liveTarget = self.outputVolume * normGain
                self.activeDeck.volume = liveTarget * Float(sin(t * .pi / 2.0))
                if t >= 1.0 {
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
    private var outputVolume: Float { isScratching ? 0 : heardVolume }
    private var heardVolume: Float {
        let shaped = isSmoothVolumeEnabled ? VolumeCurve.linearToGain(volume) : volume
        return shaped * min(max(sleepFadeGain, 0), 1)
    }

    private func resetSponsorBlock() {
        sponsorBlockTask?.cancel()
        sponsorBlockTask = nil
        sponsorBlockVideoId = nil
        activeSponsorSegments = []
        skippedSponsorSegmentIDs.removeAll()
    }

    private func loadSponsorSegmentsIfNeeded(for videoId: String) {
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
            await MainActor.run { [weak self] in
                guard let self, self.sponsorBlockVideoId == videoId, self.isSponsorBlockEnabled else { return }
                self.activeSponsorSegments = segments
            }
        }
    }

    private func skipSponsorSegmentIfNeeded(at seconds: TimeInterval) {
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

    private func applyDeckVolumes() {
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

    /// A failed item means its URL is dead; without this, retrying would reuse it for hours.
    private func dropCachedStream(for videoId: String) {
        Task { [streams] in await streams.invalidate(videoId: videoId) }
    }

    private func attachObservers(to player: AVPlayer, item: AVPlayerItem) {
        let observedItemId = ObjectIdentifier(item)
        activeStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard let engine = self else { return }
            let status = observedItem.status
            let errMsg = observedItem.error?.localizedDescription
            Task { @MainActor [weak engine] in
                guard let engine,
                      let current = engine.activeDeck.currentItem,
                      ObjectIdentifier(current) == observedItemId else { return }
                if status == .failed {
                    playbackLog.error("AVPlayerItem failed err=\(errMsg ?? "unknown", privacy: .private)")
                    if let trackId = engine.currentTrack?.id {
                        engine.dropCachedStream(for: trackId)
                    }
                    engine.isPlaying = false
                    engine.isLoading = false
                    // AVPlayer's own words ("unknown error") help nobody; the log has them.
                    engine.errorMessage = String(localized: "Couldn't play this song")
                    engine.notifyObservers(force: true)
                    // One that breaks off halfway has most likely lost its connection.
                    if let track = engine.currentTrack { engine.songFailed(track, canSkip: engine.position < 1) }
                } else if status == .readyToPlay {
                    engine.failuresInARow = 0
                    let dur = current.playableSeconds
                    playbackLog.notice("AVPlayerItem readyToPlay dur=\(dur, privacy: .public)")
                    if dur.isFinite && dur > 0 {
                        engine.duration = dur
                        engine.notifyObservers(force: true)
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
                    if abs(sec - self.position) > 0.001 {
                        self.position = sec
                    }
                    self.lastAnchorPosition = sec
                    self.lastAnchorTimestamp = Date()
                    self.updateSilenceAndTelemetry(at: sec)
                    self.skipSponsorSegmentIfNeeded(at: sec)
                }
                let previousDuration = self.duration
                let itemDur = item.playableSeconds
                if itemDur.isFinite && itemDur > 0 && abs(itemDur - self.duration) > 0.01 {
                    self.duration = itemDur
                }
                let rate = Double(max(self.playbackRate, 0.5))
                let mediaRemaining = self.duration - self.position
                let wallRemaining = mediaRemaining / rate
                if self.duration > 5 && wallRemaining <= 15 {
                    self.prepareStandbyNextIfNeeded()
                }
                let plannedFade = self.plannedCrossfadeSeconds()
                if self.isPlaying &&
                    plannedFade >= 1.0 &&
                    (self.duration / rate) > plannedFade + 2 &&
                    wallRemaining <= plannedFade {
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
                self.handleEndOfTrack()
            }
        }
    }

    private func resetSkipSilence() {
        silenceSkipper.reset()
        if isSkippingSilence {
            isSkippingSilence = false
            if isPlaying {
                activeDeck.rate = playbackRate
            }
        }
    }

    private func updateSilenceAndTelemetry(at time: TimeInterval) {
        let rings = AudioDSPProcessor.shared.soundRings()
        if let rate = rings.first?.sampleRate, rate > 0, abs(rate - liveSampleRateHz) > 1 {
            liveSampleRateHz = rate
        }
        guard skipSilence, isPlaying, !isCrossfading, !isScratching else {
            if isSkippingSilence { resetSkipSilence() }
            return
        }
        for ring in rings {
            if ring.read(endingAt: time, into: &silenceProbeBuffer) {
                let action = silenceProbeBuffer.withUnsafeBufferPointer {
                    silenceSkipper.analyze(samples: $0, sampleRate: ring.sampleRate)
                }
                switch action {
                case .skip(let multiplier):
                    if !isSkippingSilence {
                        isSkippingSilence = true
                    }
                    let targetRate = min(playbackRate * multiplier, 3.0)
                    if abs(activeDeck.rate - targetRate) > 0.05 {
                        activeDeck.rate = targetRate
                    }
                case .normal:
                    if isSkippingSilence {
                        isSkippingSilence = false
                        activeDeck.rate = playbackRate
                    }
                }
                return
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
            duration: duration,
            playbackRate: playbackRate
        )
        onPlaybackStateChanged?(currentTrack, isPlaying, position, duration)
    }
}

private extension AVPlayerItem {
    /// Where playback stops, which can be before the end the file claims.
    var playableSeconds: Double {
        let end = forwardPlaybackEndTime
        guard end.isNumeric, duration.isNumeric else { return duration.seconds }
        return min(end, duration).seconds
    }
}
