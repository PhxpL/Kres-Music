import Foundation

/// The sound of a record moved by hand: a needle that follows the hand through a piece of the song,
/// forwards or backwards, louder and higher the faster it goes. It neither allocates nor locks.
struct ScratchVoice: Sendable {
    /// How long the needle takes to catch up with the hand, which arrives in steps.
    private static let followSeconds = 0.022
    private static let fastest = 8.0

    private let clip: SoundClip
    private let follow: Double
    private let ease: Double
    /// In frames of the clip.
    private(set) var position: Double
    private(set) var speed = 0.0
    private var loudness: Float = 0

    init(clip: SoundClip, at time: TimeInterval, sampleRate: Double) {
        self.clip = clip
        position = (time - clip.start) * clip.framesPerSecond
        follow = 1 / (Self.followSeconds * max(sampleRate, 1))
        ease = 1 - exp(-1 / (0.004 * max(sampleRate, 1)))
    }

    /// `target` is where the hand has put the record, in seconds of the song.
    mutating func render(
        left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, target: TimeInterval
    ) {
        let last = Double(clip.left.count - 2)
        guard last > 0 else {
            for i in 0..<frames { left[i] = 0; right[i] = 0 }
            return
        }
        // Past the end of what is known there is nothing to hear, so the needle waits at the edge.
        let goal = min(max((target - clip.start) * clip.framesPerSecond, 0), last)
        for i in 0..<frames {
            let wanted = min(max((goal - position) * follow, -Self.fastest), Self.fastest)
            speed += (wanted - speed) * ease
            position = min(max(position + speed, 0), last)
            let index = Int(position), share = Float(position - Double(index))
            // A record that does not move makes no sound.
            let wantedLoudness = Float(min(1, abs(speed) * 2.5))
            loudness += (wantedLoudness - loudness) * Float(ease)
            left[i] = (clip.left[index] + (clip.left[index + 1] - clip.left[index]) * share) * loudness
            right[i] = (clip.right[index] + (clip.right[index + 1] - clip.right[index]) * share) * loudness
        }
    }
}

/// How a record turns: thirty-three and a third times a minute.
public enum RecordTurn {
    public static let degreesPerSecond = 200.0

    public static func degrees(at time: TimeInterval) -> Double {
        (time * degreesPerSecond).truncatingRemainder(dividingBy: 360)
    }

    /// The seconds of song in a turn of the hand from one angle to another, the short way round.
    public static func seconds(from old: Double, to new: Double) -> TimeInterval {
        var turn = (new - old).truncatingRemainder(dividingBy: 360)
        if turn > 180 { turn -= 360 }
        if turn < -180 { turn += 360 }
        return turn / degreesPerSecond
    }
}
