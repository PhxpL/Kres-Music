import Accelerate
import Foundation

/// Lock-free, allocation-free silence detector for playback "Skip Silence".
public struct SilenceSkipper: Sendable {
    public enum Action: Equatable, Sendable {
        case normal
        case skip(speedMultiplier: Float)
    }

    public let thresholdDb: Float
    public let minSilenceSeconds: Double
    public let skipSpeedMultiplier: Float
    private var accumulatedSilenceSeconds: Double = 0

    public init(
        thresholdDb: Float = -42,
        minSilenceSeconds: Double = 0.45,
        skipSpeedMultiplier: Float = 2.5
    ) {
        self.thresholdDb = thresholdDb
        self.minSilenceSeconds = max(0, minSilenceSeconds)
        self.skipSpeedMultiplier = max(1, skipSpeedMultiplier)
    }

    public mutating func reset() {
        accumulatedSilenceSeconds = 0
    }

    /// Analyzes a PCM buffer without allocating or locking.
    public mutating func analyze(samples: UnsafeBufferPointer<Float>, sampleRate: Double) -> Action {
        guard let baseAddress = samples.baseAddress, !samples.isEmpty, sampleRate > 0 else { return .normal }
        var sumSquares: Float = 0
        vDSP_svesq(baseAddress, 1, &sumSquares, vDSP_Length(samples.count))
        let rms = sqrt(sumSquares / Float(samples.count))
        let db = 20 * log10(max(rms, 1e-7))
        let blockDuration = Double(samples.count) / sampleRate

        if db < thresholdDb {
            accumulatedSilenceSeconds += blockDuration
            if accumulatedSilenceSeconds >= minSilenceSeconds {
                return .skip(speedMultiplier: skipSpeedMultiplier)
            }
            return .normal
        } else {
            accumulatedSilenceSeconds = 0
            return .normal
        }
    }
}
