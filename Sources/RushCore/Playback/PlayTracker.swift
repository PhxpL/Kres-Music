import Foundation

/// Adds up how long the current song was really heard, and decides whether it belongs in the
/// listening history. Songs heard in a Private Session or at a party, even in part, do not.
public struct PlayTracker: Sendable {
    public struct Play: Sendable, Equatable {
        public let track: Track
        public let listenedMs: UInt64
        public let completed: Bool
    }

    public private(set) var track: Track?
    /// Stays true until the next song begins, so a party song is still one after the party ends.
    public private(set) var isPartySong = false
    private var duration: TimeInterval = 0
    private var accumulatedMs: Double = 0
    private var lastTick: Date?
    private var wasPrivate = false

    public init() {}

    public mutating func begin(_ track: Track, isPlaying: Bool, isPrivate: Bool, isParty: Bool, at now: Date = .now) {
        self.track = track
        duration = track.durationSeconds ?? 0
        wasPrivate = isPrivate
        isPartySong = isParty
        restartCounting(isPlaying: isPlaying, at: now)
    }

    public mutating func update(duration: TimeInterval, isPlaying: Bool, isPrivate: Bool, isParty: Bool, at now: Date = .now) {
        if duration > 0 { self.duration = duration }
        wasPrivate = wasPrivate || isPrivate
        isPartySong = isPartySong || isParty
        addTime(until: now)
        lastTick = isPlaying ? now : nil
    }

    public mutating func restartCounting(isPlaying: Bool, at now: Date = .now) {
        accumulatedMs = 0
        lastTick = isPlaying ? now : nil
    }

    /// Nil when the song must not be recorded.
    public mutating func finish(isPrivate: Bool, isParty: Bool, at now: Date = .now) -> Play? {
        guard let track else { return nil }
        addTime(until: now)
        let listenedMs = UInt64(max(0, accumulatedMs.rounded()))
        let durationMs = max(0, duration * 1000)
        let completed = durationMs >= 15_000 && Double(listenedMs) >= durationMs * 0.85
        let isKeptOut = wasPrivate || isPrivate || isPartySong || isParty

        self.track = nil
        restartCounting(isPlaying: false, at: now)

        guard !isKeptOut, completed || listenedMs >= 30_000 else { return nil }
        return Play(track: track, listenedMs: listenedMs, completed: completed)
    }

    /// One step counts for at most five seconds, so a sleeping Mac does not add hours.
    private mutating func addTime(until now: Date) {
        guard let lastTick else { return }
        accumulatedMs += min(5_000, max(0, now.timeIntervalSince(lastTick) * 1000))
    }
}
