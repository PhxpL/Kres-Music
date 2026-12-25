import Foundation
import Testing
@testable import RushCore

@Suite("Scratching a record")
struct ScratchTests {
    private let rate = 48_000.0

    private var clip: SoundClip {
        let tone = (0..<Int(rate * 4)).map { Float(0.5 * sin(2 * .pi * 440 * Double($0) / rate)) }
        return SoundClip(left: tone, right: tone, start: 30, framesPerSecond: rate)
    }

    /// Moves the hand at a steady speed and gives back the sound and where the needle ended.
    private func scratch(speed: Double, seconds: Double) -> (sound: [Float], end: Double) {
        var voice = ScratchVoice(clip: clip, at: 32, sampleRate: rate)
        var sound: [Float] = []
        let block = 512
        for step in 0..<Int(seconds * rate) / block {
            var left = [Float](repeating: 0, count: block), right = left
            voice.render(left: &left, right: &right, frames: block, target: 32 + speed * Double(step * block) / rate)
            sound += left
        }
        return (sound, 30 + voice.position / rate)
    }

    private func pitch(_ sound: [Float]) -> Double {
        let part = sound.suffix(Int(rate / 4))
        let crossings = zip(part, part.dropFirst()).count { $0 < 0 && $1 >= 0 }
        return Double(crossings) * 4
    }

    @Test("At the speed of the song it sounds like the song")
    func normalSpeed() {
        let result = scratch(speed: 1, seconds: 1)
        #expect(abs(pitch(result.sound) - 440) < 20)
        #expect(abs(result.end - 33) < 0.05)
    }

    @Test("Faster is higher, and backwards goes back")
    func otherSpeeds() {
        #expect(abs(pitch(scratch(speed: 1.8, seconds: 0.9).sound) - 792) < 40)
        let back = scratch(speed: -1, seconds: 1)
        #expect(abs(back.end - 31) < 0.05)
        #expect(abs(pitch(back.sound) - 440) < 20)
    }

    @Test("A held record is silent, and nothing clicks")
    func held() {
        let still = scratch(speed: 0, seconds: 0.5).sound
        #expect(still.allSatisfy { abs($0) < 0.001 })
        let moved = scratch(speed: 1, seconds: 0.5).sound
        #expect(zip(moved, moved.dropFirst()).allSatisfy { abs($0 - $1) < 0.08 })
    }

    @Test("Past the end of what is known it waits at the edge")
    func edges() {
        #expect(scratch(speed: 6, seconds: 2).end <= 34)
        #expect(scratch(speed: -6, seconds: 2).end >= 30)
    }

    @Test("A turn of the hand goes the short way round")
    func turns() {
        #expect(RecordTurn.seconds(from: 350, to: 10) == 0.1)
        #expect(RecordTurn.seconds(from: 10, to: 350) == -0.1)
        #expect(abs(RecordTurn.degrees(at: 1.8)) < 0.001)
    }
}
