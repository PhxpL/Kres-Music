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

    @Test("sleepFadeGain clamps to [0, 1] and resets on stop without changing user volume")
    @MainActor
    func sleepFadeGainClampsAndResets() {
        let engine = AmbientSoundscapeEngine()
        engine.volume = 0.6
        engine.sleepFadeGain = 0.35
        #expect(engine.sleepFadeGain == 0.35)
        engine.sleepFadeGain = -0.5
        #expect(engine.sleepFadeGain == 0)
        engine.sleepFadeGain = 1.8
        #expect(engine.sleepFadeGain == 1)
        engine.sleepFadeGain = .nan
        #expect(engine.sleepFadeGain == 1)
        engine.sleepFadeGain = 0.2
        engine.stop()
        #expect(engine.sleepFadeGain == 1)
        #expect(engine.volume == 0.6)
        #expect(engine.mode == .off)
    }
}
