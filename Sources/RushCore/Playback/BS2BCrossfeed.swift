import Foundation

/// Presets modeled on Boris Mikhaylov's Bauer Stereophonic-to-Binaural (BS2B)
/// hardware circuits (Default, Chu Moy, and Jan Meier CORDA).
public enum CrossfeedPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case off = "Off"
    case natural = "Natural"
    case chuMoy = "Chu Moy"
    case meier = "Meier"

    public var id: String { rawValue }

    /// Crossfeed low-pass cutoff frequency in Hz.
    public var cutoffHz: Double {
        switch self {
        case .off: return 0
        case .natural: return 700
        case .chuMoy: return 700
        case .meier: return 650
        }
    }

    /// Low-frequency contralateral attenuation in dB.
    public var feedDb: Double {
        switch self {
        case .off: return 0
        case .natural: return 4.5
        case .chuMoy: return 6.0
        case .meier: return 9.5
        }
    }

    public var subtitle: String {
        switch self {
        case .off: return String(localized: "Standard stereo separation")
        case .natural: return String(localized: "700 Hz · 4.5 dB — balanced speaker stage")
        case .chuMoy: return String(localized: "700 Hz · 6.0 dB — warm classic blend")
        case .meier: return String(localized: "650 Hz · 9.5 dB — subtle fatigue relief")
        }
    }
}

/// Real-time-safe, zero-allocation complementary first-order IIR crossfeed filter.
///
/// Uses `H_ipsi(z) = 1 - k * H_lp(z)` and `H_cross(z) = k * H_lp(z)` so that:
/// - Mono signals (`L == R`) sum to an exact `0.0 dB` flat response at every frequency.
/// - Low frequencies blend contralaterally by `-feedDb` while treble stays local to each ear.
public struct BS2BCrossfeedFilter: Sendable {
    public private(set) var preset: CrossfeedPreset = .off
    public private(set) var sampleRate: Double = 48_000

    private var pole: Float = 0
    private var oneMinusPole: Float = 1
    private var feedWeight: Float = 0
    private var lpLeft: Float = 0
    private var lpRight: Float = 0

    public init(preset: CrossfeedPreset = .off, sampleRate: Double = 48_000) {
        configure(preset: preset, sampleRate: sampleRate)
    }

    public mutating func reset() {
        lpLeft = 0
        lpRight = 0
    }

    public mutating func configure(preset: CrossfeedPreset, sampleRate: Double) {
        let safeRate = (sampleRate.isFinite && sampleRate > 0) ? sampleRate : 48_000
        let needsReset = (self.preset == .off && preset != .off) || abs(self.sampleRate - safeRate) > 1.0
        self.preset = preset
        self.sampleRate = safeRate
        if needsReset || preset == .off {
            reset()
        }
        guard preset != .off else {
            pole = 0
            oneMinusPole = 1
            feedWeight = 0
            return
        }
        let p = exp(-2.0 * Double.pi * preset.cutoffHz / safeRate)
        let ratio = pow(10.0, -preset.feedDb / 20.0)
        let k = ratio / (1.0 + ratio)
        pole = Float(p)
        oneMinusPole = Float(1.0 - p)
        feedWeight = Float(k)
    }

    public mutating func process(
        left: UnsafeMutablePointer<Float>,
        right: UnsafeMutablePointer<Float>,
        frames: Int
    ) {
        guard preset != .off, frames > 0, feedWeight > 0 else { return }
        let p = pole
        let omp = oneMinusPole
        let k = feedWeight
        var zL = lpLeft
        var zR = lpRight

        for i in 0..<frames {
            let inL = left[i]
            let inR = right[i]
            zL = omp * inL + p * zL
            zR = omp * inR + p * zR
            let outL = inL + k * (zR - zL)
            let outR = inR + k * (zL - zR)
            left[i] = min(max(outL, -0.99), 0.99)
            right[i] = min(max(outR, -0.99), 0.99)
        }

        lpLeft = abs(zL) < 1e-20 ? 0 : zL
        lpRight = abs(zR) < 1e-20 ? 0 : zR
    }
}
