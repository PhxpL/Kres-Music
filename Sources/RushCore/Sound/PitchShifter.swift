import Foundation
import KresStretch

/// Moves a song to another key without changing its speed. Built away from the audio thread and then
/// used only on it, where it neither allocates nor locks.
final class PitchShifter: @unchecked Sendable {
    static let maxSemitones = 6

    private static let blockSize = 2048
    private let shifter: OpaquePointer
    private let left: UnsafeMutablePointer<Float>
    private let right: UnsafeMutablePointer<Float>
    private let inputs: UnsafeMutablePointer<UnsafeMutablePointer<Float>?>
    private let outputs: UnsafeMutablePointer<UnsafeMutablePointer<Float>?>
    private var semitones = 0

    /// How much later the sound comes out.
    let latency: TimeInterval

    init(sampleRate: Double) {
        let safeRate = sampleRate > 0 ? sampleRate : 44_100
        shifter = kres_pitch_create(2, safeRate)
        latency = Double(kres_pitch_latency(shifter)) / safeRate
        left = .allocate(capacity: Self.blockSize)
        right = .allocate(capacity: Self.blockSize)
        left.initialize(repeating: 0, count: Self.blockSize)
        right.initialize(repeating: 0, count: Self.blockSize)
        inputs = .allocate(capacity: 2)
        outputs = .allocate(capacity: 2)
        inputs.initialize(repeating: nil, count: 2)
        outputs.initialize(repeating: nil, count: 2)
    }

    deinit {
        kres_pitch_destroy(shifter)
        left.deallocate()
        right.deallocate()
        inputs.deallocate()
        outputs.deallocate()
    }

    func process(left inLeft: UnsafeMutablePointer<Float>, right inRight: UnsafeMutablePointer<Float>, frames: Int, semitones: Int) {
        if semitones != self.semitones {
            // Starting from the original key: what was left inside is from earlier in the song.
            if self.semitones == 0 { kres_pitch_reset(shifter) }
            self.semitones = semitones
            kres_pitch_set_semitones(shifter, Float(semitones))
        }
        guard semitones != 0 else { return }
        var done = 0
        while done < frames {
            let count = min(frames - done, Self.blockSize)
            inputs[0] = inLeft + done
            inputs[1] = inRight + done
            outputs[0] = left
            outputs[1] = right
            kres_pitch_process(shifter, inputs, outputs, Int32(count))
            (inLeft + done).update(from: left, count: count)
            (inRight + done).update(from: right, count: count)
            done += count
        }
    }
}
