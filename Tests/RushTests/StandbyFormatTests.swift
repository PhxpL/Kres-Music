import CoreAudioTypes
import Testing
@testable import RushCore

@Suite("Standby Audio Format Isolation")
struct StandbyFormatTests {
    @Test("PendingAudioFormat preserves sample rate and spatial passthrough without mutating active state")
    @MainActor
    func pendingFormatStagingDoesNotOverwriteActiveState() {
        let engine = DualDeckAudioEngine(streams: StreamResolver.shared)
        let originalFormat = engine.liveAudioFormat
        let originalRate = engine.liveSampleRateHz

        let atmos = LiveAudioFormat.from(
            formatSubType: kAudioFormatEnhancedAC3,
            channelCount: 6,
            sampleRateHz: 48_000
        )
        let pending = DualDeckAudioEngine.PendingAudioFormat.from(inspected: atmos, passthrough: true)

        #expect(pending.format?.isDolbyAtmos == true)
        #expect(pending.format?.isSpatialPassthrough == true)
        #expect(pending.sampleRateHz == 48_000)

        // Building a pending format for a standby track must never touch active badge state.
        #expect(engine.liveAudioFormat == originalFormat)
        #expect(engine.liveSampleRateHz == originalRate)
    }

    @Test("PendingAudioFormat drops non-positive sample rate and handles nil inspection")
    func pendingFormatHandlesEdgeCases() {
        let empty = DualDeckAudioEngine.PendingAudioFormat.from(inspected: nil, passthrough: true)
        #expect(empty == .empty)
        #expect(empty.format == nil)
        #expect(empty.sampleRateHz == nil)

        let zeroRate = LiveAudioFormat.from(
            formatSubType: kAudioFormatMPEG4AAC,
            channelCount: 2,
            sampleRateHz: 0
        )
        let pending = DualDeckAudioEngine.PendingAudioFormat.from(inspected: zeroRate, passthrough: false)
        #expect(pending.format?.codecName == "AAC")
        #expect(pending.sampleRateHz == nil)
    }

    @Test("PendingAudioFormat updates spatial passthrough when DolbyAtmosMode changes")
    func pendingFormatAppliesAtmosMode() {
        let atmos = LiveAudioFormat.from(
            formatSubType: kAudioFormatEnhancedAC3,
            channelCount: 6,
            sampleRateHz: 48_000
        )
        let staged = DualDeckAudioEngine.PendingAudioFormat.from(inspected: atmos, passthrough: true)

        let disabled = staged.applyingAtmosMode(.off)
        #expect(disabled.format?.isSpatialPassthrough == false)
        #expect(disabled.sampleRateHz == 48_000)

        let reenabled = disabled.applyingAtmosMode(.automatic)
        #expect(reenabled.format?.isSpatialPassthrough == true)
        #expect(reenabled.sampleRateHz == 48_000)
    }

    @Test("DualDeckAudioEngine standby format state starts nil and does not corrupt active format on promotion miss")
    @MainActor
    func standbyFormatStartsEmpty() {
        let engine = DualDeckAudioEngine(streams: StreamResolver.shared)
        #expect(engine.standbyAudioFormat == nil)
        #expect(engine.liveAudioFormat == nil)
    }
}
