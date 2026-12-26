import Foundation
import Testing
@testable import RushCore

@Suite("Karaoke vocal reduction")
struct VocalReducerTests {
    private let rate = 48_000.0

    /// Loudness left on the left channel, relative to what went in, once the filter has settled.
    private func remaining(_ frequency: Double, side: Bool, enabled: Bool = true, blocks: Int = 60) -> Double {
        var reducer = VocalReducer(sampleRate: rate)
        let frames = 512
        var input = 0.0, output = 0.0
        for block in 0..<blocks {
            var left = (0..<frames).map { Float(0.5 * sin(2 * .pi * frequency * Double(block * frames + $0) / rate)) }
            var right = side ? left.map { -$0 } : left
            let before = left
            reducer.process(left: &left, right: &right, frames: frames, isEnabled: enabled)
            if block >= blocks / 2 {
                input += before.reduce(0) { $0 + Double($1 * $1) }
                output += left.reduce(0) { $0 + Double($1 * $1) }
            }
        }
        return (output / input).squareRoot()
    }

    @Test("A voice in the centre is turned far down", arguments: [400.0, 1000, 2500])
    func testVoice(frequency: Double) {
        #expect(remaining(frequency, side: false) < 0.1)
    }

    @Test("Centred bass and drums' top end stay", arguments: [50.0, 14_000])
    func testBassAndTreble(frequency: Double) {
        #expect(remaining(frequency, side: false) > 0.8)
    }

    @Test("Instruments panned to the sides stay", arguments: [400.0, 1000, 2500])
    func testSides(frequency: Double) {
        #expect(abs(remaining(frequency, side: true) - 1) < 0.01)
    }

    @Test("Switched off, the sound is untouched")
    func testOff() {
        #expect(remaining(1000, side: false, enabled: false) == 1)
    }

    @Test("Switching on fades in instead of clicking")
    func testFade() {
        var reducer = VocalReducer(sampleRate: rate)
        var left = [Float](repeating: 0.5, count: 512), right = left
        reducer.process(left: &left, right: &right, frames: 512, isEnabled: true)
        let steps = zip(left, left.dropFirst()).map { abs($0 - $1) }
        #expect(steps.max()! < 0.01)
    }

    @Test("Karaoke is not saved with the equaliser, and older saved settings still load")
    func testNotSaved() throws {
        var settings = AudioDSPSettings()
        settings.vibrantBass = 4
        settings.reducesVocals = true
        #expect(settings.isAnyProcessingActive)
        let restored = try JSONDecoder().decode(AudioDSPSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.vibrantBass == 4)
        #expect(!restored.reducesVocals)
    }
}
