import AVFoundation
import Foundation
import Observation
import os

private let playbackLog = Logger(subsystem: "com.kresmusic.player", category: "Playback")

@MainActor
@Observable
public final class DualDeckAudioEngine {
    public static let shared = DualDeckAudioEngine()

    public internal(set) var currentTrack: Track? {
        didSet { if currentTrack?.id != oldValue?.id { dropScratch() } }
    }
    public internal(set) var currentAsset: StreamAsset?
    public internal(set) var queue: [Track] = [] {
        didSet { queueRevision &+= 1 }
    }
    /// Goes up whenever the queue may have changed, so it is saved only then.
    @ObservationIgnored public internal(set) var queueRevision: UInt64 = 0
    /// Incremented on discontinuous position jumps and post-load item commits.
    public internal(set) var seekRevision: UInt64 = 0
    public internal(set) var currentIndex: Int = 0
    public internal(set) var isPlaying: Bool = false
    public internal(set) var isLoading: Bool = false
    public internal(set) var position: TimeInterval = 0
    public internal(set) var duration: TimeInterval = 0
    public internal(set) var errorMessage: String?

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
    var volumeBeforeMute: Float?
    public var playbackRate: Float = 1.0 {
        didSet {
            let clamped = min(max(playbackRate, 0.5), 2.0)
            if clamped != playbackRate { playbackRate = clamped; return }
            UserDefaults.standard.set(playbackRate, forKey: "rush.playbackRate")
            activeDeck.defaultRate = playbackRate
            standbyDeck.defaultRate = playbackRate
            if isPlaying {
                activeDeck.rate = playbackRate
                if isCrossfading { standbyDeck.rate = playbackRate }
            }
            notifyObservers(force: true)
        }
    }
    public var dspSettings: AudioDSPSettings = AudioDSPProcessor.shared.currentSettings() {
        didSet { handleDSPSettingsChange(oldValue: oldValue) }
    }
    public var crossfadeSeconds: Double = 0 {
        didSet {
            let clamped = min(max(crossfadeSeconds, 0.0), 12.0)
            if clamped != crossfadeSeconds { crossfadeSeconds = clamped; return }
            UserDefaults.standard.set(crossfadeSeconds, forKey: "rush.crossfadeSeconds")
        }
    }
    public var smartMixEnabled: Bool = false {
        didSet { UserDefaults.standard.set(smartMixEnabled, forKey: "rush.smartMixEnabled") }
    }
    var activeCrossfadeSeconds: Double = 0
    var currentLyricsCache: (trackId: String, doc: LyricDocument?)?
    var nextLyricsCache: (trackId: String, doc: LyricDocument?)?
    public var loudnessNormalization: Bool = true {
        didSet { UserDefaults.standard.set(loudnessNormalization, forKey: "rush.loudnessNormalization"); applyDeckVolumes() }
    }
    public var skipSilence: Bool = false {
        didSet { UserDefaults.standard.set(skipSilence, forKey: "rush.skipSilence"); if !skipSilence { resetSkipSilence() } }
    }
    public var dolbyAtmosMode: DolbyAtmosMode = .automatic {
        didSet { applyDolbyAtmosMode() }
    }
    public internal(set) var liveAudioFormat: LiveAudioFormat?
    public var noRepeatInSession: Bool = false {
        didSet { UserDefaults.standard.set(noRepeatInSession, forKey: "rush.noRepeatInSession") }
    }
    public var fadeOutOnPause: Bool = true {
        didSet { UserDefaults.standard.set(fadeOutOnPause, forKey: "rush.fadeOutOnPause") }
    }
    @ObservationIgnored var sessionPlayedIds: Set<String> = []
    public var abLoop = ABLoopConfig()
    public internal(set) var savedLoopForCurrentTrack: ABLoopBookmark?
    @ObservationIgnored var abLoopBoundaryObserver: Any?
    @ObservationIgnored var lastABLoopJumpDate: Date = .distantPast
    @ObservationIgnored let deviceProfileManager: AudioDeviceProfileManager?
    public internal(set) var isSkippingSilence: Bool = false
    public internal(set) var liveSampleRateHz: Double = 0
    @ObservationIgnored internal var standbyAudioFormat: PendingAudioFormat?
    @ObservationIgnored var silenceSkipper = SilenceSkipper()
    @ObservationIgnored var silenceProbeBuffer = [Float](repeating: 0, count: 4096)
    public var audioQuality: AudioQuality = .high {
        didSet { applyAudioQuality(oldValue: oldValue) }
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
        if currentAsset?.isHLS == true && !(currentAsset?.isLive == true && isStationAmbientVideoActive) {
            activeDeck.currentItem?.preferredPeakBitRate = peak
        }
        if standbyAsset?.isHLS == true {
            standbyDeck.currentItem?.preferredPeakBitRate = peak
        }
    }
    private var isStationAmbientVideoActive = false
    public var repeatMode: RepeatMode = .off
    public var isShuffleEnabled: Bool = false
    public var isAutoPlayEnabled: Bool = true {
        didSet { UserDefaults.standard.set(isAutoPlayEnabled, forKey: "rush.autoPlayEnabled") }
    }
    public var isSmoothVolumeEnabled: Bool = false {
        didSet { UserDefaults.standard.set(isSmoothVolumeEnabled, forKey: "rush.smoothVolume"); applyDeckVolumes() }
    }
    public var isSponsorBlockEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isSponsorBlockEnabled, forKey: "rush.sponsorBlock")
            if !isSponsorBlockEnabled { resetSponsorBlock() } else if let id = currentTrack?.id { loadSponsorSegmentsIfNeeded(for: id) }
        }
    }
    public var isSkipDislikedEnabled: Bool = false {
        didSet { UserDefaults.standard.set(isSkipDislikedEnabled, forKey: "rush.skipDisliked") }
    }
    public var onRemoteLike: (@MainActor () -> Void)?
    public var isTrackDisliked: (@MainActor (String) -> Bool)?

    var activeSponsorSegments: [SponsorBlockSegment] = []
    var skippedSponsorSegmentIDs: Set<String> = []
    var sponsorBlockVideoId: String?
    var sponsorBlockTask: Task<Void, Never>?

    /// Set by the sleep timer: stop when the current track finishes instead of advancing.
    public var pauseAtTrackEnd = false
    public var heldTrackIds: Set<String> = []
    var movedHeldIds: Set<String> = []
    var failuresInARow = 0
    static let maxFailuresInARow = 3
    var failedSongPause: Duration = .milliseconds(1500)

    var originalQueue: [Track] = []
    var hasRunOut = false
    var playWhenReady = true
    var standbyFailedTrackId: String?
    let streams: any StreamResolving
    public internal(set) var activeDeck = AVPlayer()
    var activeDeckIsRetired = false
    var standbyDeck = AVPlayer()
    var activeTimeObserver: Any?
    var activeEndObserver: NSObjectProtocol?
    var activeStatusObserver: NSKeyValueObservation?
    var standbyStatusObserver: NSKeyValueObservation?

    var activeLoudnessDb: Double?
    var standbyLoudnessDb: Double?
    var standbyTrack: Track?
    var standbyAsset: StreamAsset?
    var standbyPreparedForTrackId: String?
    var standbyReady = false
    var isCrossfading = false
    var crossfadeStartDate: Date?
    var crossfadeElapsedBeforePause: TimeInterval = 0
    var crossfadeTimer: Timer?
    var fadeInTimer: Timer?
    var fadeOutTimer: Timer?

    var loadGeneration: UInt64 = 0
    var standbyGeneration: UInt64 = 0
    var activeLoadTask: Task<Void, Never>?
    var standbyLoadTask: Task<Void, Never>?
    var autoPlayTask: Task<Void, Never>?

    var lastAnchorPosition: TimeInterval = 0
    var lastAnchorTimestamp: Date = Date()
    private var lastObserverNotificationDate: Date = .distantPast
    private let observerThrottleInterval: TimeInterval = 1.0

    public var isScratching: Bool { scratchTime != nil }
    public internal(set) var scratchTime: TimeInterval?
    @ObservationIgnored var scratchPlayer: ScratchPlayer?
    static let scratchReach: TimeInterval = 9

    public var onTrackChanged: ((Track?) -> Void)?
    public var onPlaybackStateChanged: ((Track?, Bool, TimeInterval, TimeInterval) -> Void)?
    public var onPausedAtTrackEnd: (() -> Void)?
    public var onTrackRepeated: (() -> Void)?

    public convenience init() {
        self.init(streams: StreamResolver.shared, deviceProfileManager: .shared)
    }

    init(streams: any StreamResolving, deviceProfileManager: AudioDeviceProfileManager? = nil) {
        self.streams = streams
        self.deviceProfileManager = deviceProfileManager
        restoreSavedPreferences()
        if let deviceProfileManager {
            deviceProfileManager.attachEngine(
                currentSettings: { [weak self] in self?.dspSettings ?? AudioDSPSettings() },
                applySettings: { [weak self] next in self?.dspSettings = next }
            )
        }
        #if os(iOS)
        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playback, mode: .default, policy: .longFormAudio)
            try audioSession.setActive(true)
        } catch {
            playbackLog.error("Failed to configure AVAudioSession: \(error.localizedDescription)")
        }
        #endif
        configureNowPlayingCommands()
    }
}

// MARK: - Transport, Volume & Scratch

extension DualDeckAudioEngine {
    public func interpolatedPosition(at date: Date = Date()) -> TimeInterval {
        guard isPlaying, activeDeck.timeControlStatus == .playing else { return position }
        let elapsed = min(max(0, date.timeIntervalSince(lastAnchorTimestamp)), 0.5)
        let est = lastAnchorPosition + elapsed * Double(playbackRate)
        return duration > 0 ? min(est, duration) : est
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
            isPlaying = true
            notifyObservers(force: true)
            return
        }
        if activeDeck.currentItem == nil || activeDeck.currentItem?.status == .failed {
            failuresInARow = 0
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
        if isCrossfading { cancelCrossfade(); invalidateStandby(); applyDeckVolumes() }
        let clamped = max(0, min(seconds, duration > 0 ? duration : 86_400))
        activeDeck.seek(to: CMTime(seconds: clamped, preferredTimescale: 90_000), toleranceBefore: .zero, toleranceAfter: .zero)
        position = clamped
        lastAnchorPosition = clamped
        lastAnchorTimestamp = Date()
        seekRevision &+= 1
        notifyObservers(force: true)
    }

    public func seekBy(_ delta: TimeInterval) {
        guard currentTrack != nil else { return }
        seek(to: position + delta)
    }

    public func stop() {
        if isCrossfading { cancelCrossfade(); invalidateStandby(); applyDeckVolumes() }
        pause()
        seek(to: 0)
    }
}

// MARK: - Loading & Observers

extension DualDeckAudioEngine {
    private struct PreparedItem {
        let asset: StreamAsset
        let item: AVPlayerItem
        let pendingFormat: PendingAudioFormat
    }

    private func handleDSPSettingsChange(oldValue: AudioDSPSettings) {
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

    private func applyDolbyAtmosMode() {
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

    private func applyAudioQuality(oldValue: AudioQuality) {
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
            item.preferredMaximumResolution = CGSize(width: 426, height: 240)
            item.preferredPeakBitRate = 550_000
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
            scheduleUpcomingPrefetchOrAutoPlay(for: track, needMP4: needMP4)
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
        var asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: needMP4)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        if asset.isHLS && !needMP4 && dspSettings.needsTap {
            asset = try await streams.resolve(videoId: track.id, quality: quality, preferProgressiveMP4: true)
            guard generation == loadGeneration, !Task.isCancelled else { return nil }
        }
        try rejectUnproxiable(asset)
        let playbackURL = await RangeProxyServer.shared.proxiedURL(for: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        let prepared = await makePlayerItem(playbackURL: playbackURL, asset: asset)
        guard generation == loadGeneration, !Task.isCancelled else { return nil }
        return PreparedItem(asset: asset, item: prepared.item, pendingFormat: prepared.pendingFormat)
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
        commitAudioFormat(prepared.pendingFormat)

        let targetVol = outputVolume * EqualPowerCrossfade.loudnessGain(loudnessDb: activeLoudnessDb, enabled: loudnessNormalization)
        let fadeIn = wasPlayingPrevious && playWhenReady
        activeDeck.volume = fadeIn ? 0 : targetVol
        if playWhenReady { activeDeck.playImmediately(atRate: playbackRate) }
        if fadeIn { fadeInActiveDeck(to: targetVol, duration: 0.18) }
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
