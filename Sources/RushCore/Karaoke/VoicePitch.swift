import Foundation

/// The note in a piece of a singing voice, found with the YIN method: the delay at which the sound
/// repeats itself. Nothing is found in noise, silence or a chord.
public struct VoicePitch: Sendable {
    /// From a low bass to a high soprano.
    private static let range = 65.0...1100.0
    /// How unlike itself a sound may be one period later and still count as a note.
    private static let threshold = 0.18
    private static let quietest = 0.006

    private let sampleRate: Double
    private var difference: [Double]
    public let windowSize: Int

    public init(sampleRate: Double) {
        self.sampleRate = sampleRate
        let longest = Int(sampleRate / Self.range.lowerBound) + 2
        difference = [Double](repeating: 0, count: longest)
        windowSize = longest * 2
    }

    /// In hertz. `samples` needs at least `windowSize` values; the newest are used.
    public mutating func find(in samples: [Float]) -> Double? {
        guard samples.count >= windowSize else { return nil }
        let start = samples.count - windowSize, half = windowSize / 2
        return samples.withUnsafeBufferPointer { all -> Double? in
            let sound = UnsafeBufferPointer(rebasing: all[start...])
            var power: Float = 0
            for value in sound { power += value * value }
            guard Double(power / Float(sound.count)).squareRoot() > Self.quietest else { return nil }

            var sum = 0.0
            let shortest = max(2, Int(sampleRate / Self.range.upperBound))
            for delay in 1..<half {
                var total: Float = 0
                for i in 0..<half {
                    let step = sound[i] - sound[i + delay]
                    total += step * step
                }
                sum += Double(total)
                difference[delay] = sum > 0 ? Double(total) * Double(delay) / sum : 1
            }
            var delay = shortest
            while delay < half - 1 {
                if difference[delay] < Self.threshold {
                    while delay + 1 < half - 1, difference[delay + 1] < difference[delay] { delay += 1 }
                    return sampleRate / refined(delay)
                }
                delay += 1
            }
            return nil
        }
    }

    /// Between two samples, where the curve through three points is lowest.
    private func refined(_ delay: Int) -> Double {
        let before = difference[delay - 1], here = difference[delay], after = difference[delay + 1]
        let bend = before - 2 * here + after
        return Double(delay) + (abs(bend) > 1e-12 ? min(max((before - after) / (2 * bend), -1), 1) : 0)
    }
}

/// Makes a microphone's sound smaller: YIN needs only the low part of it.
public struct VoiceDownsampler: Sendable {
    public let step: Int
    public let sampleRate: Double
    private var sum: Float = 0
    private var count = 0

    public init(from rate: Double) {
        step = max(1, Int(rate / 16_000))
        sampleRate = rate / Double(step)
    }

    public mutating func add(_ samples: UnsafeBufferPointer<Float>, to result: inout [Float]) {
        for sample in samples {
            sum += sample
            count += 1
            if count == step {
                result.append(sum / Float(step))
                sum = 0
                count = 0
            }
        }
    }
}
