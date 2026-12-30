import Foundation
import Testing
@testable import RushCore

@Suite("Per-device audio profiles and AutoEq matching")
struct AudioDeviceProfileTests {
    @Test("HeadphoneCorrection.match prioritizes specific models and ignores speakers")
    func autoEqMatching() {
        #expect(HeadphoneCorrection.match(deviceName: "Leo’s AirPods Pro 2")?.name == "Apple AirPods Pro 2")
        #expect(HeadphoneCorrection.match(deviceName: "AirPods Pro")?.name == "Apple AirPods Pro")
        #expect(HeadphoneCorrection.match(deviceName: "WH-1000XM5")?.name == "Sony WH-1000XM5")
        #expect(HeadphoneCorrection.match(deviceName: "Sennheiser HD 650")?.name == "Sennheiser HD 650")
        #expect(HeadphoneCorrection.match(deviceName: "Bose QuietComfort Ultra Earbuds")?.name == "Bose QuietComfort Ultra Earbuds")
        #expect(HeadphoneCorrection.match(deviceName: "Nothing Ear (2)")?.name == "Nothing Ear")
        #expect(HeadphoneCorrection.match(deviceName: "MacBook Pro Speakers") == nil)
        #expect(HeadphoneCorrection.match(deviceName: "Studio Display Speakers") == nil)
        #expect(HeadphoneCorrection.match(deviceName: "External Ear Monitor") == nil)
    }

    @Test("Device switch auto-matches headphones, guards speakers, and recalls per-device tweaks")
    @MainActor
    func deviceSwitchingAndPersistence() throws {
        let suite = "AudioDeviceProfileTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioDeviceProfileManager(store: defaults, startMonitoring: false)
        let speakers = AudioOutputDevice(id: "built-in-spk", name: "MacBook Pro Speakers", transport: .builtIn)
        let airPods = AudioOutputDevice(id: "bt-airpods", name: "Alex's AirPods Pro 2", transport: .bluetooth)
        let usbDac = AudioOutputDevice(id: "usb-dac", name: "Schiit Modi USB", transport: .usb)

        var base = AudioDSPSettings()
        base.reducesVocals = true
        base.keyShift = 2

        // 1. Connecting AirPods auto-matches AutoEq while keeping transient karaoke flags.
        let onAirPods = try #require(manager.applyDeviceChange(airPods, currentSettings: base))
        #expect(onAirPods.headphones == "Apple AirPods Pro 2")
        #expect(onAirPods.reducesVocals)
        #expect(onAirPods.keyShift == 2)

        // 2. Switching to Built-In Speakers activates Safe Speaker Guard (clears headphone AutoEq).
        let onSpeakers = try #require(manager.applyDeviceChange(speakers, currentSettings: onAirPods))
        #expect(onSpeakers.headphones == nil)
        #expect(onSpeakers.reducesVocals)

        // 3. Customize USB DAC and confirm it saves & recalls independently.
        var onUsb = try #require(manager.applyDeviceChange(usbDac, currentSettings: onSpeakers))
        onUsb.isEQEnabled = true
        onUsb.bandGains = [3, 2, 0, 0, 0, 0, 0, 0, 1, 2]
        onUsb.isSpatialEnabled = true
        onUsb.spatialPreset = .wideStage
        manager.recordSettingsChange(onUsb)

        _ = manager.applyDeviceChange(speakers, currentSettings: onUsb)
        let recalledUsb = try #require(manager.applyDeviceChange(usbDac, currentSettings: onSpeakers))
        #expect(recalledUsb.isEQEnabled)
        #expect(recalledUsb.bandGains[0] == 3)
        #expect(recalledUsb.isSpatialEnabled)
        #expect(recalledUsb.spatialPreset == .wideStage)
    }

    @Test("Wired headphones on built-in jack are not treated as speakers")
    func wiredHeadphonesNotGuarded() {
        let wired = AudioOutputDevice(
            id: "built-in#headphones",
            name: "External Headphones",
            transport: .builtIn,
            isWiredHeadphones: true
        )
        #expect(!wired.isSpeakerLike)
        #expect(wired.displaySymbolName == "headphones")
    }

    @Test("Per-device maxVolume cap and preampDb trim clamp safely and persist")
    @MainActor
    func perDeviceSafetyVolumeLimits() throws {
        let suite = "AudioDeviceProfileTests.safety.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioDeviceProfileManager(store: defaults, startMonitoring: false)
        let iem = AudioOutputDevice(id: "iem-1", name: "Moondrop Blessing 3", transport: .usb)
        _ = manager.applyDeviceChange(iem, currentSettings: AudioDSPSettings())

        manager.setSafetyLimits(maxVolume: 0.6, preampDb: -6.0, for: iem.id)
        let capped = manager.clampedVolume(1.0, for: iem.id)
        let expected = Float(0.6 * pow(10.0, -6.0 / 20.0))
        #expect(abs(capped - expected) < 0.002)
        #expect(manager.clampedVolume(.nan, for: iem.id) == 0)

        // Unknown device or out-of-range values clamp safely.
        manager.setSafetyLimits(maxVolume: 2.0, preampDb: 6.0, for: iem.id)
        #expect(manager.profiles[iem.id]?.maxVolume == 1.0)
        #expect(manager.profiles[iem.id]?.preampDb == 0.0)
        #expect(manager.clampedVolume(0.8, for: "unknown-device") == 0.8)
    }
}
