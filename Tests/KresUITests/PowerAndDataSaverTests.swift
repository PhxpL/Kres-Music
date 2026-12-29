import Foundation
import RushCore
import Testing
@testable import KresUI

@MainActor
@Suite("Power and Data Saver")
struct PowerAndDataSaverTests {
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "com.kresmusic.tests.powerdata.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test("Defaults enable automatic detection with manual overrides off")
    func defaults() {
        let saver = PowerAndDataSaver(store: makeDefaults(#function))
        #expect(saver.batterySaverAutoEnabled)
        #expect(!saver.batterySaverManual)
        #expect(saver.dataSaverAutoEnabled)
        #expect(!saver.dataSaverManual)
        #expect(!saver.isBatterySaverActive)
        #expect(!saver.isDataSaverActive)
    }

    @Test("Battery Saver auto-activates in Low Power Mode and turns off when auto disabled")
    func batteryAutoToggle() {
        let saver = PowerAndDataSaver(store: makeDefaults(#function))
        saver.applySystemState(lowPower: true, expensive: false, constrained: false)
        #expect(saver.isBatterySaverActive)
        #expect(saver.isBatterySaverAutoActive)

        // Turning auto off disables Battery Saver immediately while macOS stays in Low Power Mode.
        saver.batterySaverAutoEnabled = false
        #expect(!saver.isBatterySaverActive)
        #expect(!saver.isBatterySaverAutoActive)

        // Manual override still works even when auto is disabled.
        saver.batterySaverManual = true
        #expect(saver.isBatterySaverActive)
        #expect(!saver.isBatterySaverAutoActive)
    }

    @Test("Data Saver notice fires once per Hotspot transition and skips when auto is off or manual is on")
    func hotspotNoticeEdgeTrigger() {
        let saver = PowerAndDataSaver(store: makeDefaults(#function))
        var events: [Bool] = []
        saver.onDataSaverAutoActivated = { isHotspot in events.append(isHotspot) }

        // Connecting to Hotspot triggers once.
        saver.applySystemState(lowPower: false, expensive: true, constrained: false)
        #expect(saver.isDataSaverActive)
        #expect(saver.isDataSaverAutoActive)
        #expect(events == [true])

        // Duplicate path updates while still on Hotspot do not re-alert.
        saver.applySystemState(lowPower: false, expensive: true, constrained: true)
        #expect(events == [true])

        // Disconnecting clears active state; reconnecting notifies again.
        saver.applySystemState(lowPower: false, expensive: false, constrained: false)
        #expect(!saver.isDataSaverActive)
        saver.applySystemState(lowPower: false, expensive: false, constrained: true)
        #expect(saver.isDataSaverActive)
        #expect(events == [true, false])

        // Disabling auto suppresses future alerts and deactivates immediately.
        saver.dataSaverAutoEnabled = false
        #expect(!saver.isDataSaverActive)
        saver.applySystemState(lowPower: false, expensive: false, constrained: false)
        saver.applySystemState(lowPower: false, expensive: true, constrained: false)
        #expect(events == [true, false])

        // Manual override never triggers auto notice.
        saver.dataSaverAutoEnabled = true
        saver.dataSaverManual = true
        saver.applySystemState(lowPower: false, expensive: false, constrained: false)
        saver.applySystemState(lowPower: false, expensive: true, constrained: false)
        #expect(events == [true, false])
    }

    @Test("Preferences persist and round-trip through BackupManager")
    func persistenceAndBackup() throws {
        let defaults = makeDefaults(#function)
        let saver = PowerAndDataSaver(store: defaults)
        saver.batterySaverAutoEnabled = false
        saver.batterySaverManual = true
        saver.dataSaverAutoEnabled = false
        saver.dataSaverManual = true

        let exported = try BackupManager.exportJSON(from: defaults)
        let restored = makeDefaults("\(#function).restored")
        let count = try BackupManager.importJSON(exported, into: restored)
        #expect(count == 4)

        let reloaded = PowerAndDataSaver(store: restored)
        #expect(!reloaded.batterySaverAutoEnabled)
        #expect(reloaded.batterySaverManual)
        #expect(!reloaded.dataSaverAutoEnabled)
        #expect(reloaded.dataSaverManual)
    }

    @Test("DualDeckAudioEngine effectiveAudioQuality caps to low without overwriting saved quality")
    func engineDataSaverQualityOverride() {
        let engine = DualDeckAudioEngine()
        let saved = engine.audioQuality
        engine.audioQuality = .high
        defer {
            engine.dataSaverEnabled = false
            engine.audioQuality = saved
        }

        #expect(engine.effectiveAudioQuality == .high)
        engine.dataSaverEnabled = true
        #expect(engine.effectiveAudioQuality == .low)
        #expect(engine.audioQuality == .high)

        engine.dataSaverEnabled = false
        #expect(engine.effectiveAudioQuality == .high)
    }
}
