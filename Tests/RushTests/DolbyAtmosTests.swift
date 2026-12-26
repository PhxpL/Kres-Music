import AVFoundation
import CoreAudioTypes
import Testing
@testable import RushCore

@Suite("Dolby Atmos & Spatial Audio")
struct DolbyAtmosTests {
    @Test("Recognizes E-AC-3 as genuine Dolby Atmos multichannel")
    func recognizesEAC3() {
        let fmt = LiveAudioFormat.from(formatSubType: kAudioFormatEnhancedAC3, channelCount: 6, sampleRateHz: 48_000)
        #expect(fmt.isDolbyAtmos)
        #expect(fmt.isMultichannel)
        #expect(!fmt.isLossless)
        #expect(fmt.codecName == "Dolby Atmos (E-AC-3)")
        #expect(fmt.channelLabel == "Dolby Atmos")
    }

    @Test("Recognizes AC-3 5.1, ALAC lossless, FLAC lossless, and AAC stereo")
    func recognizesCommonCodecs() {
        let ac3 = LiveAudioFormat.from(formatSubType: kAudioFormatAC3, channelCount: 6, sampleRateHz: 48_000)
        #expect(ac3.isMultichannel)
        #expect(ac3.isDolbyAtmos)

        let alac = LiveAudioFormat.from(formatSubType: kAudioFormatAppleLossless, channelCount: 2, sampleRateHz: 96_000)
        #expect(alac.isLossless)
        #expect(!alac.isDolbyAtmos)
        #expect(alac.channelLabel == "Stereo")

        let flac = LiveAudioFormat.from(formatSubType: kAudioFormatFLAC, channelCount: 2, sampleRateHz: 44_100)
        #expect(flac.isLossless)
        #expect(flac.codecName == "FLAC Lossless")

        let aac = LiveAudioFormat.from(formatSubType: kAudioFormatMPEG4AAC, channelCount: 2, sampleRateHz: 44_100)
        #expect(!aac.isLossless)
        #expect(!aac.isDolbyAtmos)
        #expect(!aac.isMultichannel)
        #expect(aac.codecName == "AAC")
    }

    @Test("Detects multichannel MIME types accurately")
    func detectsMultichannelMime() {
        #expect(LiveAudioFormat.isMultichannelMime(#"audio/mp4; codecs="ec-3""#))
        #expect(LiveAudioFormat.isMultichannelMime(#"audio/mp4; codecs="ac-3""#))
        #expect(!LiveAudioFormat.isMultichannelMime(#"audio/mp4; codecs="mp4a.40.2""#))
    }

    @Test("Passthrough only activates for multichannel/Atmos when mode is not off")
    func passthroughPolicy() {
        let atmos = LiveAudioFormat.from(formatSubType: kAudioFormatEnhancedAC3, channelCount: 6, sampleRateHz: 48_000)
        let stereo = LiveAudioFormat.from(formatSubType: kAudioFormatMPEG4AAC, channelCount: 2, sampleRateHz: 48_000)

        #expect(LiveAudioFormat.shouldPassthroughAtmos(mode: .automatic, format: atmos))
        #expect(LiveAudioFormat.shouldPassthroughAtmos(mode: .alwaysOn, format: atmos))
        #expect(!LiveAudioFormat.shouldPassthroughAtmos(mode: .off, format: atmos))
        #expect(!LiveAudioFormat.shouldPassthroughAtmos(mode: .automatic, format: stereo))
        #expect(!LiveAudioFormat.shouldPassthroughAtmos(mode: .alwaysOn, format: stereo))
    }

    @Test("Maps DolbyAtmosMode to native AVAudioSpatializationFormats")
    func mapsSpatializationFormats() {
        #expect(DolbyAtmosMode.automatic.spatializationFormats == .multichannel)
        #expect(DolbyAtmosMode.alwaysOn.spatializationFormats == .monoStereoAndMultichannel)
        #expect(DolbyAtmosMode.off.spatializationFormats == [])
    }
}
