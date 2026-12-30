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
    func applyPeakBitRateLimit() {
        let peak = effectiveAudioQuality.hlsPeakBitRate
        if currentAsset?.isHLS == true && !(currentAsset?.isLive == true && isStationAmbientVideoActive) {
            activeDeck.currentItem?.preferredPeakBitRate = peak
        }
        if standbyAsset?.isHLS == true {
            standbyDeck.currentItem?.preferredPeakBitRate = peak
        }
    }
    var isStationAmbientVideoActive = false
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
    var lastObserverNotificationDate: Date = .distantPast
    let observerThrottleInterval: TimeInterval = 1.0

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
