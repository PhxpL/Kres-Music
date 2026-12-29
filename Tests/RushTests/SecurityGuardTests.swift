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

    @Test("Spotify cookie domain check rejects lookalike suffixes like evilspotify.com")
    func spotifyCookieDomainValidation() {
        #expect(SpotifyAuthManager.isTrustedCookieDomain("spotify.com"))
        #expect(SpotifyAuthManager.isTrustedCookieDomain(".spotify.com"))
        #expect(SpotifyAuthManager.isTrustedCookieDomain("open.spotify.com"))
        #expect(!SpotifyAuthManager.isTrustedCookieDomain("evilspotify.com"))
        #expect(!SpotifyAuthManager.isTrustedCookieDomain("spotify.com.evil.example"))
        #expect(!SpotifyAuthManager.isTrustedCookieDomain(""))
    }

    @Test("RangeProxyServer rejects cross-origin headers and non-loopback hosts")
    func rangeProxyOriginAndHostValidation() {
        #expect(RangeProxyServer.isTrustedLocalRequest(host: "127.0.0.1:50000", origin: nil))
        #expect(RangeProxyServer.isTrustedLocalRequest(host: "localhost:50000", origin: nil))
        #expect(RangeProxyServer.isTrustedLocalRequest(host: "[::1]:50000", origin: nil))
        #expect(!RangeProxyServer.isTrustedLocalRequest(host: "127.0.0.1:50000", origin: "https://evil.example"))
        #expect(!RangeProxyServer.isTrustedLocalRequest(host: "evil.example:50000", origin: nil))
    }

    @Test("DSP headroom fast-path returns zero for cut-only EQ and negative attenuation for boosts")
    func dspHeadroomFastPath() {
        var cutOnly = AudioDSPSettings()
        cutOnly.isEQEnabled = true
        cutOnly.bandGains = [-3.0, -2.0, 0.0, -1.5, 0.0, 0.0, 0.0, 0.0, 0.0, -4.0]
        #expect(cutOnly.computedHeadroomAttenuationDb(sampleRate: 48_000) == 0.0)

        var boosted = AudioDSPSettings()
        boosted.isEQEnabled = true
        boosted.bandGains = [6.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
        #expect(boosted.computedHeadroomAttenuationDb(sampleRate: 48_000) < -4.0)
    }

    @Test("TTMLParser rejects non-finite or overflow timestamps and DTD/ENTITY declarations")
    func ttmlSafetyGuards() {
        #expect(TTMLParser.parseTimestampMs("NaN") == nil)
        #expect(TTMLParser.parseTimestampMs("inf") == nil)
        #expect(TTMLParser.parseTimestampMs("99999999999999999s") == nil)
        #expect(TTMLParser.parseTimestampMs("-5s") == nil)
        #expect(TTMLParser.parseTimestampMs("12.5s") == 12_500)
        #expect(TTMLParser.parse("<!doctype tt><tt><body><p begin=\"0s\">hi</p></body></tt>").isEmpty)
        #expect(TTMLParser.parse("<!ENTITY a \"x\"><tt><body><p begin=\"0s\">hi</p></body></tt>").isEmpty)
    }

    @Test("Discord presence rejects non-HTTPS artwork URLs and encodes track IDs")
    func discordRejectsInsecureArtworkAndEncodesID() throws {
        let track = Track(
            id: "abc 123&x=1",
            title: "Test Song",
            artists: [ArtistRef(name: "Artist")],
            artworkURL: URL(string: "http://insecure.example.com/art.jpg")
        )
        let activity = DiscordIPCClient.buildActivityDictionary(
            track: track,
            isPlaying: true,
            startMs: 0,
            endMs: 60_000
        )
        let assets = try #require(activity["assets"] as? [String: Any])
        #expect(assets["large_image"] as? String == DiscordAppConfig.appIconURL)
        let url = try #require(activity["details_url"] as? String)
        #expect(url.contains("abc%20123"))
    }
}
