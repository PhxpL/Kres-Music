import Foundation
import Testing
@testable import RushCore

@Suite("VolumeCurve perceptual mapping")
struct VolumeCurveTests {
    @Test("Default exponent is 2.5")
    func defaultExponent() {
        #expect(VolumeCurve.defaultExponent == 2.5)
    }

    @Test("Endpoints 0 and 1 map exactly to 0 and 1")
    func endpoints() {
        #expect(VolumeCurve.linearToGain(0) == 0)
        #expect(VolumeCurve.linearToGain(-0.0) == 0)
        #expect(VolumeCurve.linearToGain(1) == 1)
        #expect(VolumeCurve.gainToLinear(0) == 0)
        #expect(VolumeCurve.gainToLinear(-0.0) == 0)
        #expect(VolumeCurve.gainToLinear(1) == 1)

        for exponent: Float in [1.0, 2.0, 2.5, 3.0, 4.0] {
            #expect(VolumeCurve.linearToGain(0, exponent: exponent) == 0)
            #expect(VolumeCurve.linearToGain(1, exponent: exponent) == 1)
            #expect(VolumeCurve.gainToLinear(0, exponent: exponent) == 0)
            #expect(VolumeCurve.gainToLinear(1, exponent: exponent) == 1)
        }
    }

    @Test("Linear exponent 1.0 acts as identity")
    func identityExponent() {
        for step in 0...10 {
            let value = Float(step) / 10
            #expect(abs(VolumeCurve.linearToGain(value, exponent: 1.0) - value) < 1e-6)
            #expect(abs(VolumeCurve.gainToLinear(value, exponent: 1.0) - value) < 1e-6)
        }
    }

    @Test("Both mappings are strictly monotonic across 0...1")
    func monotonicity() {
        let samples: [Float] = stride(from: Float(0), through: 1.0, by: 0.025).map { $0 }
        var previousGain = VolumeCurve.linearToGain(samples[0])
        var previousLinear = VolumeCurve.gainToLinear(samples[0])

        for sample in samples.dropFirst() {
            let gain = VolumeCurve.linearToGain(sample)
            let linear = VolumeCurve.gainToLinear(sample)
            #expect(gain > previousGain)
            #expect(linear > previousLinear)
            previousGain = gain
            previousLinear = linear
        }
    }

    @Test("Roundtrip gainToLinear(linearToGain(x)) and inverse preserve values", arguments: [
        Float(1.5), Float(2.0), Float(2.5), Float(3.0)
    ])
    func roundtrip(exponent: Float) {
        let values: [Float] = [0.0, 0.01, 0.05, 0.1, 0.25, 0.5, 0.75, 0.9, 0.99, 1.0]
        for value in values {
            let backToLinear = VolumeCurve.gainToLinear(
                VolumeCurve.linearToGain(value, exponent: exponent),
                exponent: exponent
            )
            let backToGain = VolumeCurve.linearToGain(
                VolumeCurve.gainToLinear(value, exponent: exponent),
                exponent: exponent
            )
            #expect(abs(backToLinear - value) < 1e-5)
            #expect(abs(backToGain - value) < 1e-5)
        }
    }

    @Test("Default curve gives finer resolution at low volumes than linear")
    func lowVolumePrecision() {
        let tenPercent = VolumeCurve.linearToGain(0.1)
        let quarter = VolumeCurve.linearToGain(0.25)
        let half = VolumeCurve.linearToGain(0.5)

        #expect(tenPercent < 0.01)
        #expect(quarter < 0.05)
        #expect(half < 0.2)

        // Gain step at the bottom 10% is much smaller than at the top 10%.
        let lowStep = VolumeCurve.linearToGain(0.1) - VolumeCurve.linearToGain(0.0)
        let highStep = VolumeCurve.linearToGain(1.0) - VolumeCurve.linearToGain(0.9)
        #expect(lowStep < highStep * 0.05)
    }

    @Test("Out-of-range, NaN, and infinite inputs clamp cleanly to 0...1")
    func clampingAndNonFiniteInputs() {
        #expect(VolumeCurve.linearToGain(-1.5) == 0)
        #expect(VolumeCurve.linearToGain(1.5) == 1)
        #expect(VolumeCurve.linearToGain(.nan) == 0)
        #expect(VolumeCurve.linearToGain(-.infinity) == 0)
        #expect(VolumeCurve.linearToGain(.infinity) == 1)

        #expect(VolumeCurve.gainToLinear(-0.2) == 0)
        #expect(VolumeCurve.gainToLinear(2.0) == 1)
        #expect(VolumeCurve.gainToLinear(.nan) == 0)
        #expect(VolumeCurve.gainToLinear(-.infinity) == 0)
        #expect(VolumeCurve.gainToLinear(.infinity) == 1)
    }

    @Test("Invalid exponents fall back to defaultExponent")
    func invalidExponents() {
        let expectedGain = VolumeCurve.linearToGain(0.5)
        let expectedLinear = VolumeCurve.gainToLinear(0.5)

        for invalid: Float in [0, -2.0, .nan, .infinity, -.infinity] {
            #expect(VolumeCurve.linearToGain(0.5, exponent: invalid) == expectedGain)
            #expect(VolumeCurve.gainToLinear(0.5, exponent: invalid) == expectedLinear)
        }
    }
}
