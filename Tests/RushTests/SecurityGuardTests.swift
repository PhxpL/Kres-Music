import Foundation
import Testing
@testable import RushCore

@Suite("Security guard regressions")
struct SecurityGuardTests {
    @Test("SubsonicServerConfig enforces HTTPS for remote hosts and allows HTTP on LAN/loopback")
    func subsonicRequiresHTTPSForRemoteHosts() {
        #expect(SubsonicServerConfig(baseURL: "https://music.example.com", username: "u", password: "p").isValid)
        #expect(SubsonicServerConfig(baseURL: "http://localhost:4533", username: "u", password: "p").isValid)
        #expect(SubsonicServerConfig(baseURL: "http://127.0.0.1:4533", username: "u", password: "p").isValid)
        #expect(SubsonicServerConfig(baseURL: "http://192.168.1.10:4533", username: "u", password: "p").isValid)
        #expect(SubsonicServerConfig(baseURL: "http://nas.local:4533", username: "u", password: "p").isValid)
        #expect(!SubsonicServerConfig(baseURL: "http://music.example.com:4533", username: "u", password: "p").isValid)
        #expect(!SubsonicServerConfig(baseURL: "ftp://music.example.com", username: "u", password: "p").isValid)
    }

    @Test("Discord presence strips Subsonic artwork URLs and watch links")
    func discordHidesSubsonicCredentials() throws {
        let track = Track(
            id: "\(SubsonicFiles.idPrefix)home:song-42",
            title: "Midnight Drive",
            artists: [ArtistRef(name: "Synthwave")],
            artworkURL: URL(string: "https://music.example.com/rest/getCoverArt?u=alice&t=deadbeef&s=salt&id=al-9")
        )
        let activity = DiscordIPCClient.buildActivityDictionary(
            track: track,
            isPlaying: true,
            startMs: 0,
            endMs: 180_000
        )
        let assets = try #require(activity["assets"] as? [String: Any])
        let largeImage = try #require(assets["large_image"] as? String)
        #expect(largeImage == DiscordAppConfig.appIconURL)
        #expect(!largeImage.contains("u="))
        #expect(!largeImage.contains("t="))
        #expect(!largeImage.contains("s="))
        #expect(assets["large_url"] == nil)
    }

    @Test("KeychainStore encodes special account names and excludes files from backup")
    func keychainStoreEncodesAndExcludesBackup() throws {
        let account = "test/guard:\(UUID().uuidString)"
        defer { KeychainStore.delete(forAccount: account) }

        let payload = Data("secret-test-bytes".utf8)
        #expect(KeychainStore.saveData(payload, forAccount: account))
        #expect(KeychainStore.loadData(forAccount: account) == payload)

        let safeName = account.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? account
        let fileURL = KeychainStore.directoryURL.appendingPathComponent(safeName, isDirectory: false)
        let values = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }
}
