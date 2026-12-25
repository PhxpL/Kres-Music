import Foundation
import Testing
@testable import RushCore

@Suite("What the music is doing")
struct SoundAnalyzerTests {
    private let rate = 48_000.0
    private let hop = 800

    /// Runs `seconds` of a sound through the analyzer at sixty passes a second.
    private func play(_ seconds: Double, into analyzer: inout SoundAnalyzer, _ sound: (Double) -> Double) -> [SoundMoment] {
        let samples = (0..<Int(seconds * rate)).map { Float(sound(Double($0) / rate)) }
        return stride(from: SoundAnalyzer.windowSize, through: samples.count, by: hop).map { end in
            analyzer.analyze(Array(samples[(end - SoundAnalyzer.windowSize)..<end]), elapsed: Double(hop) / rate)
            return analyzer.moment
        }
    }

    @Test("The transform finds a tone where it is, at its size")
    func transform() {
        var transform = FourierTransform(size: 2048)
        transform.squaredMagnitudes(of: (0..<2048).map { Float(sin(2 * .pi * 64 * Double($0) / 2048)) })
        let peak = transform.magnitudes.indices.max { transform.magnitudes[$0] < transform.magnitudes[$1] }
        #expect(peak == 64)
        #expect(abs(transform.magnitudes[64].squareRoot() - 1024) < 1)
        #expect(transform.magnitudes[200] < 1)
    }

    @Test("A low tone lifts the bass and a high one the treble")
    func bands() {
        var low = SoundAnalyzer(sampleRate: rate), high = low
        let bass = play(1, into: &low) { 0.4 * sin(2 * .pi * 80 * $0) }.last!
        let treble = play(1, into: &high) { 0.4 * sin(2 * .pi * 8000 * $0) }.last!
        #expect(bass.bass > bass.treble + 0.2)
        #expect(treble.treble > treble.bass + 0.05)
        #expect(bass.bands.allSatisfy { (0...1).contains($0) })
    }

    @Test("Each kick is one beat", arguments: [100.0, 128, 170])
    func kicks(tempo: Double) {
        var analyzer = SoundAnalyzer(sampleRate: rate)
        let gap = 60 / tempo
        let moments = play(10, into: &analyzer) { time in
            let since = time.truncatingRemainder(dividingBy: gap)
            return 0.7 * exp(-since * 22) * sin(2 * .pi * 60 * since) + 0.03 * sin(2 * .pi * 900 * time)
        }
        let expected = Int(10 / gap)
        #expect(abs(moments.last!.beatCount - expected) <= 2)
    }

    @Test("A long bass note is one beat, and silence is none")
    func steady() {
        var note = SoundAnalyzer(sampleRate: rate), nothing = note
        #expect(play(4, into: &note) { 0.5 * sin(2 * .pi * 70 * $0) }.last!.beatCount == 1)
        let silent = play(2, into: &nothing) { _ in 0 }.last!
        #expect(silent.beatCount == 0)
        #expect(silent.isStill)
    }

    @Test("A quiet recording moves about as much as a loud one")
    func levelling() {
        var loud = SoundAnalyzer(sampleRate: rate), quiet = loud
        let sound = { (time: Double) in sin(2 * .pi * 300 * time) }
        let a = play(4, into: &loud) { 0.5 * sound($0) }.last!
        let b = play(4, into: &quiet) { 0.05 * sound($0) }.last!
        #expect(abs(a.level - b.level) < 0.15)
    }

    @Test("Everything comes to rest when the sound stops")
    func rest() {
        var analyzer = SoundAnalyzer(sampleRate: rate)
        _ = play(1, into: &analyzer) { 0.5 * sin(2 * .pi * 80 * $0) }
        for _ in 0..<120 { analyzer.rest(elapsed: 1 / 60) }
        #expect(analyzer.moment.isStill)
    }
}

@Suite("The last seconds of sound")
struct SoundRingTests {
    private let rate = 1000.0

    /// Writes a ramp whose value is the time in the song.
    private func write(_ ring: SoundRing, from start: Double, seconds: Double, speed: Double = 1) {
        let block = 50
        var time = start
        while time < start + seconds - 1e-9 {
            let length = Double(block) / rate * speed
            let values = (0..<block).map { Float(time + Double($0) / Double(block) * length) }
            ring.write(left: values, right: values, frames: block, start: time, duration: length)
            time += length
        }
    }

    @Test("Gives back the sound of the moment that is heard, not the newest")
    func readsByTime() {
        let ring = SoundRing(capacity: 4096, sampleRate: rate)
        write(ring, from: 10, seconds: 2)
        var samples = [Float](repeating: 0, count: 100)
        #expect(ring.read(endingAt: 11.5, into: &samples))
        #expect(abs(samples[0] - 11.4) < 0.002)
        #expect(abs(samples[99] - 11.499) < 0.002)
        #expect(!ring.read(endingAt: 12.5, into: &samples))
        #expect(!ring.read(endingAt: 10.05, into: &samples))
    }

    @Test("Follows a song played at another speed")
    func speed() {
        let ring = SoundRing(capacity: 4096, sampleRate: rate)
        write(ring, from: 0, seconds: 3, speed: 1.5)
        var samples = [Float](repeating: 0, count: 100)
        #expect(ring.read(endingAt: 2, into: &samples))
        #expect(abs(samples[99] - 2) < 0.01)
    }

    @Test("What came before a jump is left out")
    func seek() throws {
        let ring = SoundRing(capacity: 4096, sampleRate: rate)
        write(ring, from: 0, seconds: 1)
        write(ring, from: 60, seconds: 1)
        var samples = [Float](repeating: 0, count: 100)
        #expect(!ring.read(endingAt: 60.05, into: &samples))
        #expect(ring.read(endingAt: 60.5, into: &samples))
        let clip = try #require(ring.clip(around: 60.8, before: 30))
        #expect(abs(clip.start - 60) < 0.001)
        #expect(abs(clip.end - 61) < 0.001)
        #expect(ring.clip(around: 0.5, before: 1) == nil)
    }

    @Test("Goes round without losing its place")
    func wraps() throws {
        let ring = SoundRing(capacity: 1024, sampleRate: rate)
        write(ring, from: 0, seconds: 20)
        let clip = try #require(ring.clip(around: 19.9, before: 5))
        #expect(clip.left.count <= 1024)
        #expect(abs(Double(clip.left[0]) - clip.start) < 0.002)
        #expect(abs(clip.end - 20) < 0.001)
    }
}
