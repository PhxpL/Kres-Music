import Foundation

/// Turns down what both speakers share in the range of a voice, which is where lead vocals
/// are mixed. Panned instruments, bass and the top end stay. Snare or lead parts mixed in the
/// centre get quieter too, and stereo echo on a voice remains: this is a filter, not separation.
///
/// Runs on the audio thread, so it neither allocates nor locks.
struct VocalReducer {
    /// Two second-order stages in a row, for a steep edge.
    private struct Edge {
        private let stage: BiquadSection
        private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0, z1 = 0.0, z2 = 0.0

        init(_ stage: BiquadSection) { self.stage = stage }

        mutating func next(_ x: Double) -> Double {
            let y = stage.b0 * x + stage.b1 * x1 + stage.b2 * x2 - stage.a1 * y1 - stage.a2 * y2
            let z = stage.b0 * y + stage.b1 * y1 + stage.b2 * y2 - stage.a1 * z1 - stage.a2 * z2
            x2 = x1; x1 = x
            y2 = y1; y1 = y
            z2 = z1; z1 = z
            return z
        }
    }

    private static let voiceRange = 150.0...8000.0
    private static let fadeSeconds = 0.15

    private let bassTemplate: Edge
    private let trebleTemplate: Edge
    private let fadeStep: Double
    private var bass: Edge
    private var treble: Edge
    private var amount = 0.0

    /// Still audible, so it has to keep running even after being switched off.
    var isFading: Bool { amount > 0 }

    init(sampleRate: Double) {
        let rate = sampleRate > 0 ? sampleRate : 48_000
        bassTemplate = Edge(Self.edge(Self.voiceRange.lowerBound, rate: rate, keepsAbove: false))
        trebleTemplate = Edge(Self.edge(min(Self.voiceRange.upperBound, rate * 0.4), rate: rate, keepsAbove: true))
        bass = bassTemplate
        treble = trebleTemplate
        fadeStep = 1 / (Self.fadeSeconds * rate)
    }

    mutating func process(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, isEnabled: Bool) {
        let target = isEnabled ? 1.0 : 0.0
        guard isEnabled || isFading else { return }
        for i in 0..<frames {
            amount = target > amount ? min(target, amount + fadeStep) : max(target, amount - fadeStep)
            let centre = Double(left[i] + right[i]) / 2
            let voice = Float(amount * (centre - bass.next(centre) - treble.next(centre)))
            left[i] -= voice
            right[i] -= voice
        }
        if amount == 0 {
            bass = bassTemplate
            treble = trebleTemplate
        }
    }

    private static func edge(_ frequency: Double, rate: Double, keepsAbove: Bool) -> BiquadSection {
        let omega = 2 * Double.pi * frequency / rate
        let alpha = sin(omega) / (2 * 0.7071)
        let a0 = 1 + alpha
        let middle = keepsAbove ? -(1 + cos(omega)) : 1 - cos(omega)
        let outer = abs(middle) / 2
        return BiquadSection(
            b0: outer / a0, b1: middle / a0, b2: outer / a0,
            a1: -2 * cos(omega) / a0, a2: (1 - alpha) / a0
        )
    }
}
