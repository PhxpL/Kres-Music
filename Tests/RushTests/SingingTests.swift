import Foundation
import Testing
@testable import RushCore

@Suite("Singing along")
struct SingingTests {
    private let rate = 16_000.0

    private func voice(_ hertz: Double, seconds: Double = 0.2) -> [Float] {
        (0..<Int(seconds * rate)).map { index in
            let phase: Double = 2 * Double.pi * hertz * Double(index) / rate
            let low: Double = 0.2 * sin(phase), middle: Double = 0.12 * sin(2 * phase), high: Double = 0.07 * sin(3 * phase)
            return Float(low + middle + high)
        }
    }

    @Test("Finds the note of a voice", arguments: [82.4, 130.8, 220, 440, 659.3, 987.8])
    func pitch(hertz: Double) throws {
        var finder = VoicePitch(sampleRate: rate)
        let note = finder.find(in: voice(hertz))
        let found = try #require(note)
        #expect(abs(12 * log2(found / hertz)) < 0.15)
    }

    @Test("Finds no note in noise or silence")
    func noNote() {
        var finder = VoicePitch(sampleRate: rate)
        var random = SystemRandomNumberGenerator()
        let noise = finder.find(in: (0..<3200).map { _ in Float.random(in: -0.3...0.3, using: &random) })
        let silence = finder.find(in: [Float](repeating: 0, count: 3200))
        let nothing = finder.find(in: [])
        #expect(noise == nil && silence == nil && nothing == nil)
    }

    @Test("A microphone's sound becomes smaller and keeps its note")
    func downsampling() throws {
        var smaller = VoiceDownsampler(from: 48_000)
        let sound = (0..<9600).map { Float(0.3 * sin(2 * .pi * 220 * Double($0) / 48_000)) }
        var result: [Float] = []
        sound.withUnsafeBufferPointer { smaller.add($0, to: &result) }
        #expect(result.count == 3200)
        var finder = VoicePitch(sampleRate: smaller.sampleRate)
        let note = finder.find(in: result)
        #expect(abs(try #require(note) - 220) < 1)
    }

    private let lines = (0..<6).map {
        LyricLine(id: $0, startMs: $0 * 4000, endMs: $0 * 4000 + 3500, text: "line")
    }

    private func sing(_ note: (Double) -> Double?) -> SingingScore {
        var score = SingingScore()
        for step in 0..<Int(24 * 20) {
            let time = Double(step) / 20
            let index = Int(time / 4)
            score.hear(note: note(time), at: time, line: lines[index], index: index, singer: DuetParts.singers(for: lines)[index])
        }
        score.finishLine()
        return score
    }

    @Test("Good singing scores high, wavering lower, and silence nothing")
    func points() throws {
        let good = try #require(sing { $0.truncatingRemainder(dividingBy: 4) < 3 ? 220 : nil }.total())
        let wavering = try #require(sing { 220 * pow(2, 0.8 * sin($0 * 9)) }.total())
        let silent = try #require(sing { _ in nil }.total())
        #expect(good >= 95)
        #expect(wavering < good - 10)
        #expect(silent == 0)
    }

    @Test("Coming in late costs points")
    func late() throws {
        let score = sing { $0.truncatingRemainder(dividingBy: 4) > 1.8 ? 220 : nil }
        #expect(try #require(score.total()) < 85)
    }

    @Test("Two singers take turns, or sing what the lyrics give them")
    func duet() {
        #expect(DuetParts.singers(for: lines) == [0, 0, 1, 1, 0, 0])
        let marked = [LyricAlignment.leading, .trailing, .instrumental, .leading].enumerated().map {
            LyricLine(id: $0.offset, startMs: 0, endMs: 1, text: "", alignment: $0.element)
        }
        #expect(DuetParts.singers(for: marked).enumerated().filter { $0.offset != 2 }.map(\.element) == [0, 1, 0])
        let score = sing { $0 < 8 ? 220 : nil }
        #expect(score.total(singer: 0)! == 50)
        #expect(score.total(singer: 1)! == 0)
    }

    @Test("Singing a line again replaces its points")
    func again() {
        var score = SingingScore()
        for _ in 0..<2 {
            for step in 0..<60 { score.hear(note: 220, at: Double(step) / 20, line: lines[0], index: 0, singer: 0) }
            score.finishLine()
        }
        #expect(score.lines.count == 1)
    }
}
