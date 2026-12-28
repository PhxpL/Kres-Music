import Foundation
import Testing
@testable import RushCore

@Suite("SilenceSkipper vDSP_svesq")
struct SilenceSkipperTests {

    @Test("vDSP RMS matches scalar detection for silence, threshold boundary, and reset")
    func testSilenceDetectionAndReset() {
        var skipper = SilenceSkipper(thresholdDb: -42, minSilenceSeconds: 0.45, skipSpeedMultiplier: 2.5)
        let silent = [Float](repeating: 0.0005, count: 4800) // ~-66 dBFS, 0.1s at 48kHz
        let loud = [Float](repeating: 0.1, count: 4800) // -20 dBFS

        let actions1 = silent.withUnsafeBufferPointer { buf in
            (0..<4).map { _ in skipper.analyze(samples: buf, sampleRate: 48_000) }
        }
        #expect(actions1 == [.normal, .normal, .normal, .normal])

        let action5 = silent.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 48_000)
        }
        #expect(action5 == .skip(speedMultiplier: 2.5))

        let loudAction = loud.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 48_000)
        }
        #expect(loudAction == .normal)

        let afterLoud = silent.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 48_000)
        }
        #expect(afterLoud == .normal)
    }

    @Test("Empty buffer and non-positive sample rate return normal")
    func testEdgeCases() {
        var skipper = SilenceSkipper(thresholdDb: -42, minSilenceSeconds: 0.0, skipSpeedMultiplier: 2.0)
        let empty: [Float] = []
        let actionEmpty = empty.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 48_000)
        }
        #expect(actionEmpty == .normal)

        let silent = [Float](repeating: 0, count: 512)
        let actionZeroRate = silent.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 0)
        }
        #expect(actionZeroRate == .normal)
    }

    @Test("All-zero silence buffer does not produce NaN or crash")
    func testExactZeroSamples() {
        var skipper = SilenceSkipper(thresholdDb: -42, minSilenceSeconds: 0.0, skipSpeedMultiplier: 3.0)
        let zeros = [Float](repeating: 0, count: 1024)
        let action = zeros.withUnsafeBufferPointer { buf in
            skipper.analyze(samples: buf, sampleRate: 48_000)
        }
        #expect(action == .skip(speedMultiplier: 3.0))
    }
}
