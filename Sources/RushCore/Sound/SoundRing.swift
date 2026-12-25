import Foundation
import Synchronization

/// A stretch of sound in both channels, with the place in the song where it starts.
public struct SoundClip: Sendable {
    public var left: [Float]
    public var right: [Float]
    public var start: TimeInterval
    /// Frames for each second of the song. Not the sample rate when the song plays faster or slower.
    public var framesPerSecond: Double

    public init(left: [Float], right: [Float], start: TimeInterval, framesPerSecond: Double) {
        self.left = left
        self.right = right
        self.start = start
        self.framesPerSecond = framesPerSecond
    }

    public var end: TimeInterval { start + Double(left.count) / max(framesPerSecond, 1) }
}

/// The last seconds that went through a deck, with their place in the song.
///
/// One audio thread writes, without locks or allocation. Anyone may read: a reader copies first and
/// then checks that the writer has not come round to what it copied.
public final class SoundRing: @unchecked Sendable {
    private let mask: Int
    private let left: UnsafeMutablePointer<Float>
    private let right: UnsafeMutablePointer<Float>
    public let sampleRate: Double

    private let written = Atomic<Int>(0)
    /// Frames before this belong to another part of the song.
    private let validFrom = Atomic<Int>(0)
    private let headTime = Atomic<UInt64>(0)
    private let rate = Atomic<UInt64>(0)
    /// Odd while the writer is at work.
    private let turn = Atomic<Int>(0)

    /// `capacity` is rounded up to a power of two.
    public init(capacity: Int, sampleRate: Double) {
        var size = 1024
        while size < capacity { size *= 2 }
        mask = size - 1
        left = .allocate(capacity: size)
        right = .allocate(capacity: size)
        left.initialize(repeating: 0, count: size)
        right.initialize(repeating: 0, count: size)
        self.sampleRate = sampleRate
    }

    deinit {
        left.deallocate()
        right.deallocate()
    }

    public var capacity: Int { mask + 1 }

    /// Goes up with every sound written, so a reader can tell that the deck is playing.
    public var framesWritten: Int { written.load(ordering: .acquiring) }

    /// `start` and `duration` are the place of these frames in the song, in seconds.
    public func write(
        left inLeft: UnsafePointer<Float>, right inRight: UnsafePointer<Float>, frames: Int,
        start: TimeInterval, duration: TimeInterval
    ) {
        guard frames > 0, frames <= capacity, start.isFinite, duration.isFinite, duration > 0 else { return }
        let head = written.load(ordering: .relaxed)
        let expected = Double(bitPattern: headTime.load(ordering: .relaxed))
        turn.wrappingAdd(1, ordering: .acquiringAndReleasing)
        for i in 0..<frames {
            left[(head + i) & mask] = inLeft[i]
            right[(head + i) & mask] = inRight[i]
        }
        // The song was moved to another place, so what came before does not lead up to this.
        if abs(start - expected) > 0.05 { validFrom.store(head, ordering: .relaxed) }
        headTime.store((start + duration).bitPattern, ordering: .relaxed)
        rate.store((Double(frames) / duration).bitPattern, ordering: .relaxed)
        written.store(head + frames, ordering: .releasing)
        turn.wrappingAdd(1, ordering: .releasing)
    }

    private struct Head {
        var written: Int, validFrom: Int, time: Double, rate: Double
    }

    private func readHead() -> Head? {
        for _ in 0..<8 {
            let before = turn.load(ordering: .acquiring)
            guard before & 1 == 0 else { continue }
            let head = Head(
                written: written.load(ordering: .acquiring),
                validFrom: validFrom.load(ordering: .relaxed),
                time: Double(bitPattern: headTime.load(ordering: .relaxed)),
                rate: Double(bitPattern: rate.load(ordering: .relaxed))
            )
            if turn.load(ordering: .acquiring) == before { return head.rate > 0 ? head : nil }
        }
        return nil
    }

    /// Fills `mono` with the sound that ends at `time`. False when the ring does not have it.
    public func read(endingAt time: TimeInterval, into mono: inout [Float]) -> Bool {
        guard let head = readHead() else { return false }
        let end = head.written - Int(((head.time - time) * head.rate).rounded())
        let start = end - mono.count
        guard end <= head.written, start >= max(head.validFrom, head.written - capacity, 0) else { return false }
        for i in mono.indices { mono[i] = (left[(start + i) & mask] + right[(start + i) & mask]) / 2 }
        return written.load(ordering: .acquiring) - capacity <= start
    }

    /// Everything the ring has around `time`, up to `before` seconds earlier.
    public func clip(around time: TimeInterval, before: TimeInterval) -> SoundClip? {
        guard let head = readHead() else { return nil }
        // Leaves the oldest part alone: the writer may be about to use it again.
        let oldest = max(head.validFrom, head.written - capacity + capacity / 16, 0)
        let wanted = head.written - Int((head.time - time + before) * head.rate)
        let start = max(oldest, wanted)
        let count = head.written - start
        guard count > 0, head.time >= time, head.time - Double(count) / head.rate <= time else { return nil }
        let clip = SoundClip(
            left: (0..<count).map { left[(start + $0) & mask] },
            right: (0..<count).map { right[(start + $0) & mask] },
            start: head.time - Double(count) / head.rate,
            framesPerSecond: head.rate
        )
        return written.load(ordering: .acquiring) - capacity <= start ? clip : nil
    }
}
