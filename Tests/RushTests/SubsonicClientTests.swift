import Foundation
import Testing
@testable import RushCore

@Suite("Subsonic / Navidrome Client", .serialized)
struct SubsonicClientTests {
    @Test("Builds salted MD5 OpenSubsonic REST URLs")
    func buildsAuthURL() throws {
        let config = SubsonicServerConfig(
            id: "home",
            name: "Home Navidrome",
            baseURL: "https://music.example.com/",
            username: "alice",
            password: "secret"
        )
        let url = try SubsonicClient.buildEndpointURL(
            config: config,
            endpoint: "ping",
            salt: "abc123"
        )
        let comps = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(comps.path == "/rest/ping")
        let items = Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["u"] == "alice")
        #expect(items["s"] == "abc123")
        #expect(items["t"] == SubsonicClient.md5Token(password: "secret", salt: "abc123"))
        #expect(items["v"] == "1.16.1")
        #expect(items["c"] == "KresMusic")
        #expect(items["f"] == "json")
    }

    @Test("Decodes search3 tracks and registers SubsonicFiles stream URLs")
    func decodesSearch3AndRegistersStreams() throws {
        SubsonicFiles.clear()
        let config = SubsonicServerConfig(
            id: "nav",
            name: "Navidrome",
            baseURL: "https://nav.local",
            username: "u",
            password: "p"
        )
        let json = """
        {
          "subsonic-response": {
            "status": "ok",
            "version": "1.16.1",
            "searchResult3": {
              "song": [
                {
                  "id": "song-42",
                  "title": "Midnight Drive",
                  "artist": "Synthwave",
                  "album": "Neon Nights",
                  "duration": 215,
                  "coverArt": "al-9",
                  "explicitStatus": "explicit"
                }
              ]
            }
          }
        }
        """.data(using: .utf8)!

        let tracks = try SubsonicClient.decodeSearchTracks(json, config: config)
        #expect(tracks.count == 1)
        let track = try #require(tracks.first)
        #expect(track.id == "subsonic:nav:song-42")
        #expect(track.isSubsonicTrack == true)
        #expect(track.isExplicit == true)
        #expect(track.title == "Midnight Drive")
        #expect(track.artistDisplay == "Synthwave")
        #expect(track.durationSeconds == 215)
        #expect(SubsonicFiles.url(for: track.id) != nil)
    }

    @Test("StreamResolver resolves subsonic: prefix without hitting YouTube")
    func streamResolverHandlesSubsonic() async throws {
        let id = SubsonicFiles.trackId(serverId: "test", songId: "99")
        let expected = URL(string: "https://nav.local/rest/stream?id=99")!
        SubsonicFiles.register([id: expected])

        let asset = try await StreamResolver.shared.resolve(videoId: id)
        #expect(asset.url == expected)
        #expect(asset.clientName == "subsonic")
        #expect(asset.isSubsonicTrack == true)
    }
}
