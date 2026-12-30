import Foundation
import Testing
@testable import RushCore

@Suite("BS2B Headphone Crossfeed")
struct BS2BCrossfeedTests {
    @Test("Mono signals preserve exact 0 dB unity response across presets and frequencies")
    func monoSumIsUnity() {
        let sampleRate = 48_000.0
        let frames = 2048
        for preset in [CrossfeedPreset.natural, .chuMoy, .meier] {
            for freq in [100.0, 700.0, 5_000.0] {
                var filter = BS2BCrossfeedFilter(preset: preset, sampleRate: sampleRate)
                var left = (0..<frames).map { Float(0.5 * sin(2.0 * .pi * freq * Double($0) / sampleRate)) }
                var right = left
                let expected = left

                left.withUnsafeMutableBufferPointer { lBuf in
                    right.withUnsafeMutableBufferPointer { rBuf in
                        filter.process(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frames: frames)
                    }
                }

                for idx in 0..<frames {
                    #expect(abs(left[idx] - expected[idx]) < 1e-4)
                    #expect(abs(right[idx] - expected[idx]) < 1e-4)
                }
            }
        }
    }

    @Test("Low-frequency hard-panned DC converges to preset feedDb crossfeed ratio")
    func dcCrossfeedMatchesTargetDecibels() {
        let sampleRate = 48_000.0
        let frames = 4096
        for preset in [CrossfeedPreset.natural, .chuMoy, .meier] {
            var filter = BS2BCrossfeedFilter(preset: preset, sampleRate: sampleRate)
            var left = [Float](repeating: 0.5, count: frames)
            var right = [Float](repeating: 0.0, count: frames)

            left.withUnsafeMutableBufferPointer { lBuf in
                right.withUnsafeMutableBufferPointer { rBuf in
                    filter.process(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frames: frames)
                }
            }

            let outL = Double(left[frames - 1])
            let outR = Double(right[frames - 1])
            let measuredDb = -20.0 * log10(outR / outL)
            #expect(abs(measuredDb - preset.feedDb) < 0.05)
            #expect(abs((outL + outR) - 0.5) < 1e-4)
        }
    }

    @Test("High-frequency hard-panned stereo keeps strong channel separation")
    func highFrequencyStaysSeparated() {
        let sampleRate = 48_000.0
        let frames = 2048
        var filter = BS2BCrossfeedFilter(preset: .natural, sampleRate: sampleRate)
        var left = (0..<frames).map { Float(0.6 * sin(2.0 * .pi * 10_000.0 * Double($0) / sampleRate)) }
        var right = [Float](repeating: 0.0, count: frames)

        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                filter.process(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frames: frames)
            }
        }

        let peakL = left.suffix(512).map { abs($0) }.max() ?? 0
        let peakR = right.suffix(512).map { abs($0) }.max() ?? 0
        #expect(peakL > 0.5)
        #expect(peakR < peakL * 0.1)
    }

    @Test("AudioDSPSettings persists crossfeed and backward-decodes legacy payloads")
    func settingsPersistenceAndLegacyDecode() throws {
        var settings = AudioDSPSettings()
        #expect(!settings.isAnyProcessingActive)
        settings.crossfeed = .chuMoy
        #expect(settings.isAnyProcessingActive)

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AudioDSPSettings.self, from: data)
        #expect(decoded.crossfeed == .chuMoy)

        let legacyJSON = Data(#"{"isEQEnabled":false,"preset":"Flat","bandGains":[0,0,0,0,0,0,0,0,0,0]}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(AudioDSPSettings.self, from: legacyJSON)
        #expect(legacyDecoded.crossfeed == .off)
    }

    @Test("Speaker guard clears crossfeed when switching to built-in speakers")
    @MainActor
    func speakerGuardClearsCrossfeed() throws {
        let suite = "BS2BCrossfeedTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioDeviceProfileManager(store: defaults, startMonitoring: false)
        let headphones = AudioOutputDevice(id: "hp-1", name: "Sennheiser HD 650", transport: .usb)
        let speakers = AudioOutputDevice(id: "spk-1", name: "MacBook Pro Speakers", transport: .builtIn)

        var hpSettings = AudioDSPSettings()
        hpSettings.crossfeed = .natural
        _ = manager.applyDeviceChange(headphones, currentSettings: hpSettings)

        let spkSettings = try #require(manager.applyDeviceChange(speakers, currentSettings: hpSettings))
        #expect(spkSettings.crossfeed == .off)
    }
}
