import Testing
@testable import RushCore

@Suite("Procedural AmbientSoundscape DSP")
struct AmbientSoundscapeTests {
    @Test("All modes stay finite, bounded in [-1, 1], and produce non-zero audio except off")
    func samplesStayBoundedAndActive() {
        for mode in AmbientSoundMode.allCases {
            var gen = AmbientDSPGenerator(seed: 42)
            var peak: Float = 0
            for _ in 0..<512 {
                let s = gen.nextSample(mode: mode)
                #expect(s.isFinite)
                #expect(s >= -1.0 && s <= 1.0)
                peak = max(peak, abs(s))
            }
            if mode == .off {
                #expect(peak == 0)
            } else {
                #expect(peak > 0.001)
            }
        }
    }
}
