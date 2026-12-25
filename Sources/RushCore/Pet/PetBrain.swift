import Foundation

/// What the desktop pet does next: it dances while music plays, and sits, walks and sleeps when it does not.
///
/// The idea of weighted moods with a time for each is adapted from DeskLoaf (MIT, code only); see
/// THIRD_PARTY_NOTICES.md.
public struct PetBrain: Sendable {
    public enum Mood: Equatable, Sendable {
        case sitting, dancing, sleeping
        /// -1 to the left and 1 to the right.
        case walking(direction: Double)
        /// After a click.
        case happy
    }

    public private(set) var mood = Mood.sitting
    public private(set) var since: TimeInterval
    private var until: TimeInterval
    private var quietSince: TimeInterval

    private static let sleepsAfter: TimeInterval = 90

    public init(now: TimeInterval) {
        since = now
        until = now + 6
        quietSince = now
    }

    /// `room` tells how far there is to walk to each side, in points.
    public mutating func think(
        now: TimeInterval, isPlaying: Bool, room: (left: Double, right: Double),
        using random: inout some RandomNumberGenerator
    ) {
        if isPlaying { quietSince = now }
        if mood == .happy, now < until { return }

        if isPlaying {
            // It would rather dance than walk away from the music.
            if mood != .dancing { change(to: .dancing, now: now, for: .infinity) }
            return
        }
        switch mood {
        case .dancing, .happy:
            change(to: .sitting, now: now, for: .random(in: 4...9, using: &random))
        case .walking(let direction):
            if now >= until || (direction < 0 ? room.left : room.right) < 2 {
                change(to: .sitting, now: now, for: .random(in: 8...20, using: &random))
            }
        case .sleeping:
            break
        case .sitting:
            guard now >= until else { return }
            if now - quietSince > Self.sleepsAfter {
                change(to: .sleeping, now: now, for: .infinity)
            } else if Double.random(in: 0..<1, using: &random) < 0.55, max(room.left, room.right) > 80 {
                let goesRight = room.left < 80 || (room.right >= 80 && Bool.random(using: &random))
                change(to: .walking(direction: goesRight ? 1 : -1), now: now, for: .random(in: 2...6, using: &random))
            } else {
                change(to: .sitting, now: now, for: .random(in: 6...16, using: &random))
            }
        }
    }

    /// A click wakes it and makes it jump.
    public mutating func poke(now: TimeInterval) {
        quietSince = now
        change(to: .happy, now: now, for: 0.9)
    }

    private mutating func change(to mood: Mood, now: TimeInterval, for seconds: TimeInterval) {
        self.mood = mood
        since = now
        until = now + seconds
    }
}

/// Whether a Dock that hides itself is out, which only the pointer tells.
public struct HidingDock: Sendable {
    private var isOut = false

    public init() {}

    /// How far the Dock reaches up from the edge of the screen now. `pointer` is measured from that edge too.
    public mutating func reach(pointer: Double, height: Double) -> Double {
        if pointer <= 2 { isOut = true } else if pointer > height + 8 { isOut = false }
        return isOut ? height : 0
    }
}

/// How the pet is drawn at one moment. Lengths are shares of its height.
public struct PetPose: Equatable, Sendable {
    /// Off the ground.
    public var hop = 0.0
    /// Wider and lower when positive.
    public var squash = 0.0
    /// In degrees.
    public var lean = 0.0
    /// 0 closed, 1 open.
    public var eyes = 1.0
    /// Goes round once for each step.
    public var step: Double?
    public var facesLeft = false
    public var isSmiling = false
    public var sleep: Double?

    public init() {}

    /// Part of the way from the pose drawn before, so that a beat does not snap the pet into its next shape.
    public func eased(from old: PetPose, elapsed: TimeInterval) -> PetPose {
        let share = 1 - exp(-max(elapsed, 0) / 0.06)
        var pose = self
        pose.hop = old.hop + (hop - old.hop) * share
        pose.squash = old.squash + (squash - old.squash) * share
        pose.lean = old.lean + (lean - old.lean) * share
        return pose
    }

    public static func pose(
        mood: PetBrain.Mood, since: TimeInterval, now: TimeInterval, beat: Double, beatCount: Int, isStill: Bool = false
    ) -> PetPose {
        var pose = PetPose()
        guard !isStill else {
            pose.eyes = mood == .sleeping ? 0 : 1
            return pose
        }
        let breath = sin(now * 2.1)
        switch mood {
        case .sitting:
            pose.squash = 0.012 * breath
            // A blink now and then.
            let blink = now.truncatingRemainder(dividingBy: 4.3)
            pose.eyes = blink < 0.14 ? abs(blink - 0.07) / 0.07 : 1
        case .dancing:
            let side = beatCount.isMultiple(of: 2) ? 1.0 : -1.0
            // The beat falls from 1 to 0: down with the drum, then up and over to the other side.
            pose.squash = 0.10 * beat
            pose.hop = 0.05 * sin((1 - beat) * .pi)
            pose.lean = side * (4 + 6 * beat)
            pose.isSmiling = true
        case .walking(let direction):
            let step = now * 2.4
            pose.step = step.truncatingRemainder(dividingBy: 1)
            pose.hop = 0.02 * abs(sin(step * .pi))
            pose.lean = direction * 2
            pose.facesLeft = direction < 0
        case .sleeping:
            pose.squash = 0.07 + 0.02 * sin(now * 1.1)
            pose.eyes = 0
            pose.sleep = (now / 3.2).truncatingRemainder(dividingBy: 1)
        case .happy:
            let share = min(max((now - since) / 0.9, 0), 1)
            pose.hop = 0.28 * abs(sin(share * 2 * .pi)) * (1 - share * 0.4)
            pose.squash = -0.05 * sin(share * 2 * .pi)
            pose.isSmiling = true
        }
        return pose
    }
}
