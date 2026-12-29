import Foundation
import Testing
@testable import KresUI

@Suite("BackupManager")
struct BackupManagerTests {
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "com.kresmusic.tests.backup.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test("Round-trips allowed preferences while excluding secrets")
    func roundTripExcludesSecrets() throws {
        let source = makeDefaults("source")
        source.set("Automatic", forKey: "rush.dolbyAtmosMode")
        source.set(true, forKey: "rush.fadeOutOnPause")
        source.set(6.0, forKey: "rush.crossfadeSeconds")
        source.set(false, forKey: "rush.showQueueHistory")
        source.set("liquidGlass", forKey: "rush.notch.surfaceStyle")
        // Secret keys must never be exported.
        source.set("SECRET_PIN", forKey: "rush.remoteToken")
        source.set("SECRET_TOKEN", forKey: "listenBrainzToken")
        source.set("SECRET_LASTFM", forKey: "lastFmApiSecret")

        let data = try BackupManager.exportJSON(from: source)
        let rawText = String(bytes: data, encoding: .utf8) ?? ""
        #expect(!rawText.contains("SECRET_PIN"))
        #expect(!rawText.contains("SECRET_TOKEN"))
        #expect(!rawText.contains("SECRET_LASTFM"))

        let target = makeDefaults("target")
        let restored = try BackupManager.importJSON(data, into: target)
        #expect(restored == 5)
        #expect(target.string(forKey: "rush.dolbyAtmosMode") == "Automatic")
        #expect(target.bool(forKey: "rush.fadeOutOnPause") == true)
        #expect(target.double(forKey: "rush.crossfadeSeconds") == 6.0)
        #expect(target.bool(forKey: "rush.showQueueHistory") == false)
        #expect(target.string(forKey: "rush.notch.surfaceStyle") == "liquidGlass")
    }

    @Test("Ignores injected secret keys during import")
    func ignoresInjectedSecrets() throws {
        let json = """
        {
          "schemaVersion": 1,
          "exportedAt": "2026-12-27T00:00:00Z",
          "preferences": {
            "rush.dolbyAtmosMode": { "type": "string", "stringValue": "Always On" },
            "rush.remoteToken": { "type": "string", "stringValue": "EVIL_TOKEN" }
          }
        }
        """
        let target = makeDefaults("import")
        let restored = try BackupManager.importJSON(Data(json.utf8), into: target)
        #expect(restored == 1)
        #expect(target.string(forKey: "rush.dolbyAtmosMode") == "Always On")
        #expect(target.string(forKey: "rush.remoteToken") == nil)
    }

    @Test("Rejects oversized backup payloads and unsupported schema versions")
    func rejectsOversizedAndUnsupportedSchema() {
        let target = makeDefaults("bounds")
        let huge = Data(repeating: 0x20, count: BackupManager.maxPayloadBytes + 1)
        #expect(throws: BackupError.self) {
            try BackupManager.importJSON(huge, into: target)
        }

        let futureSchema = """
        {
          "schemaVersion": 99,
          "exportedAt": "2026-12-29T00:00:00Z",
          "preferences": {}
        }
        """
        #expect(throws: BackupError.self) {
            try BackupManager.importJSON(Data(futureSchema.utf8), into: target)
        }
    }

    @Test("Skips oversized strings on import")
    func skipsOversizedStrings() throws {
        let longString = String(repeating: "a", count: BackupManager.maxStringLength + 10)
        let json = """
        {
          "schemaVersion": 1,
          "exportedAt": "2026-12-29T00:00:00Z",
          "preferences": {
            "rush.dolbyAtmosMode": { "type": "string", "stringValue": "\(longString)" },
            "rush.fadeOutOnPause": { "type": "bool", "boolValue": true }
          }
        }
        """
        let target = makeDefaults("longstr")
        let restored = try BackupManager.importJSON(Data(json.utf8), into: target)
        #expect(restored == 1)
        #expect(target.string(forKey: "rush.dolbyAtmosMode") == nil)
        #expect(target.bool(forKey: "rush.fadeOutOnPause") == true)
    }
}
