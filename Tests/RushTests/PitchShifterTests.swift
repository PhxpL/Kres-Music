import Foundation
import Testing
@testable import RushCore

@Suite("Pitch shifter")
struct PitchShifterTests {
    private let rate = 48_000.0

    private func sine(frames: Int, frequency: Double = 440.0, amplitude: Float = 0.4) -> [Float] {
        (0..<frames).map { index in
            amplitude * Float(sin(2.0 * .pi * frequency * Double(index) / rate))
        }
    }

    @Test("Max semitone range matches AudioDSPSettings")
    func testMaxSemitones() {
        #expect(PitchShifter.maxSemitones == 6)
        #expect(AudioDSPSettings.maxKeyShift == PitchShifter.maxSemitones)
    }

    @Test("Zero and negative sample rates fall back to 44.1 kHz with finite latency", arguments: [0.0, -48_000.0])
    func testInvalidSampleRateFallback(sampleRate: Double) {
        let fallback = PitchShifter(sampleRate: sampleRate)
        let reference = PitchShifter(sampleRate: 44_100.0)
        #expect(fallback.latency.isFinite && fallback.latency > 0)
        #expect(fallback.latency == reference.latency)
    }

    @Test("Zero semitones leaves audio untouched")
    func testDefaultBypass() {
        let shifter = PitchShifter(sampleRate: rate)
        let original = sine(frames: 1024)
        var left = original
        var right = original
        shifter.process(left: &left, right: &right, frames: original.count, semitones: 0)
        #expect(left == original)
        #expect(right == original)
    }

    @Test("Shifting across valid range and multi-block buffers produces finite output", arguments: [-6, -3, -1, 1, 3, 6])
    func testFiniteOutputAcrossRange(semitones: Int) {
        let shifter = PitchShifter(sampleRate: rate)
        let frames = 5000 // Exceeds internal 2048-frame block size.
        var left = sine(frames: frames)
        var right = left
        let original = left
        shifter.process(left: &left, right: &right, frames: frames, semitones: semitones)
        #expect(left.allSatisfy { $0.isFinite })
        #expect(right.allSatisfy { $0.isFinite })
        #expect(left != original)
    }

    @Test("Out-of-range semitones still produce finite output without crashing", arguments: [-12, 12])
    func testExtremeSemitonesStayFinite(semitones: Int) {
        let shifter = PitchShifter(sampleRate: rate)
        let frames = 2048
        var left = sine(frames: frames)
        var right = left
        shifter.process(left: &left, right: &right, frames: frames, semitones: semitones)
        #expect(left.allSatisfy { $0.isFinite })
        #expect(right.allSatisfy { $0.isFinite })
    }

    @Test("Returning from zero semitones resets buffered audio from earlier playback")
    func testResetAfterReturningFromZero() {
        let shifter = PitchShifter(sampleRate: rate)
        let frames = 2048
        var loudLeft = sine(frames: frames, amplitude: 0.8)
        var loudRight = loudLeft
        shifter.process(left: &loudLeft, right: &loudRight, frames: frames, semitones: 3)

        var bypassLeft = [Float](repeating: 0.25, count: 128)
        var bypassRight = bypassLeft
        shifter.process(left: &bypassLeft, right: &bypassRight, frames: 128, semitones: 0)
        #expect(bypassLeft.allSatisfy { $0 == 0.25 })

        var silentLeft = [Float](repeating: 0, count: frames)
        var silentRight = silentLeft
        shifter.process(left: &silentLeft, right: &silentRight, frames: frames, semitones: 3)
        #expect(silentLeft.allSatisfy { $0.isFinite && abs($0) < 1e-6 })
        #expect(silentRight.allSatisfy { $0.isFinite && abs($0) < 1e-6 })
    }

    @Test("Zero-frame process call is safe")
    func testZeroFrames() {
        let shifter = PitchShifter(sampleRate: rate)
        var left: [Float] = [0.5]
        var right: [Float] = [-0.5]
        shifter.process(left: &left, right: &right, frames: 0, semitones: 2)
        #expect(left == [0.5])
        #expect(right == [-0.5])
    }
}
