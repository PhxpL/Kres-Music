import Foundation

/// Decides when the song covers the lock screen. The password field is under it, so any key or a click
/// has to bring that back at once, whatever else is going on.
public struct LockScreenRule: Sendable {
    public enum Phase: Equatable, Sendable {
        case hidden
        case shown(controls: Bool)
        /// Out of the way while someone unlocks the Mac.
        case aside
    }

    public struct Moment: Sendable {
        public var isLocked: Bool
        public var hasSong: Bool
        public var isPlaying: Bool
        public var isPrivate: Bool
        /// All in seconds.
        public var sinceLock: TimeInterval
        public var sinceKey: TimeInterval
        /// Clicks on the playback buttons do not count.
        public var sinceClick: TimeInterval
        public var sinceMove: TimeInterval

        public init(
            isLocked: Bool = true, hasSong: Bool = true, isPlaying: Bool = true, isPrivate: Bool = false,
            sinceLock: TimeInterval, sinceKey: TimeInterval = .infinity,
            sinceClick: TimeInterval = .infinity, sinceMove: TimeInterval = .infinity
        ) {
            self.isLocked = isLocked
            self.hasSong = hasSong
            self.isPlaying = isPlaying
            self.isPrivate = isPrivate
            self.sinceLock = sinceLock
            self.sinceKey = sinceKey
            self.sinceClick = sinceClick
            self.sinceMove = sinceMove
        }
    }

    /// How long nobody touches the Mac before the song comes back.
    public static let returnsAfter: TimeInterval = 10
    public static let controlsStay: TimeInterval = 4
    /// The keys that locked the Mac are still going up, and must not count as a wish to unlock it.
    static let settles: TimeInterval = 1.5

    /// Music that was playing keeps its place while paused, or the play button would vanish with it.
    private var hasPlayed: Bool
    private var isAside = false

    /// `startsPaused` is for the preview, which is asked for and not waited for.
    public init(startsPaused: Bool = false) {
        hasPlayed = startsPaused
    }

    public mutating func phase(at moment: Moment) -> Phase {
        guard moment.isLocked, moment.hasSong, !moment.isPrivate else {
            isAside = false
            return .hidden
        }
        if moment.isPlaying { hasPlayed = true }
        guard hasPlayed else { return .hidden }

        func counted(_ age: TimeInterval) -> TimeInterval {
            age < moment.sinceLock - Self.settles ? age : .infinity
        }
        let move = counted(moment.sinceMove)
        let wish = min(counted(moment.sinceKey), counted(moment.sinceClick))
        // Moving the pointer to the password field keeps it in view, but does not ask for it.
        isAside = wish < Self.returnsAfter || (isAside && move < Self.returnsAfter)
        if isAside { return .aside }
        return .shown(controls: move < Self.controlsStay || !moment.isPlaying)
    }
}
