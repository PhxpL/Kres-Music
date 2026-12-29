import Foundation
import os
import Testing
@testable import RushCore

@Suite("Spotify auth and Apple Music XML import")
struct SpotifyAndAppleXMLTests {

    // MARK: - Apple Music Library XML

    @Test("Apple Music XML parses Name, Artist, Album, Total Time ms→sec, and Explicit")
    func testAppleMusicXMLParsesTracks() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple Computer//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Major Version</key><integer>1</integer>
          <key>Tracks</key>
          <dict>
            <key>20</key>
            <dict>
              <key>Name</key><string>Second Song &amp; Co.</string>
              <key>Artist</key><string>Beta Artist</string>
              <key>Album</key><string>Album B</string>
              <key>Total Time</key><integer>185500</integer>
              <key>Explicit</key><true/>
            </dict>
            <key>5</key>
            <dict>
              <key>Name</key><string>First Song</string>
              <key>Artist</key><string>Alpha Artist</string>
              <key>Album</key><string>Album A</string>
              <key>Total Time</key><integer>240000</integer>
              <key>Explicit</key><false/>
            </dict>
          </dict>
        </dict>
        </plist>
        """

        #expect(PlaylistFileFormat.detect(fileExtension: "xml", text: xml) == .appleMusicXML)
        #expect(PlaylistFileFormat.detect(from: xml) == .appleMusicXML)
        #expect(PlaylistFileFormat.appleMusicXML.displayName == "Apple Music XML")

        let album = try PlaylistFileParser.parse(text: xml, title: "My Library")
        #expect(album.title == "My Library")
        #expect(album.tracks == [
            ImportedTrack(
                title: "First Song",
                artist: "Alpha Artist",
                album: "Album A",
                durationSeconds: 240.0,
                isExplicit: false
            ),
            ImportedTrack(
                title: "Second Song & Co.",
                artist: "Beta Artist",
                album: "Album B",
                durationSeconds: 185.5,
                isExplicit: true
            )
        ])
    }

    @Test("Apple Music XML rejects ENTITY, internal DTD subset, untrusted DOCTYPE, and malformed XML")
    func testAppleMusicXMLSecurityGuards() {
        let withEntity = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd" [
          <!ENTITY lol "lol">
        ]>
        <plist version="1.0"><dict><key>Tracks</key><dict/></dict></plist>
        """
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseAppleMusicXML(withEntity)
        }

        let withInternalSubset = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd" []>
        <plist version="1.0"><dict><key>Tracks</key><dict/></dict></plist>
        """
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseAppleMusicXML(withInternalSubset)
        }

        let withUntrustedDoctype = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist SYSTEM "https://example.invalid/evil.dtd">
        <plist version="1.0"><dict><key>Tracks</key><dict/></dict></plist>
        """
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseAppleMusicXML(withUntrustedDoctype)
        }

        let malformed = "<plist version=\"1.0\"><dict><key>Tracks</key>"
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseAppleMusicXML(malformed)
        }
    }

    @Test("Apple Music XML rejects oversize payloads")
    func testAppleMusicXMLOversize() {
        let huge = String(repeating: "A", count: PlaylistFileParser.maxFileBytes + 16)
        #expect(throws: PlaylistFileImportError.fileTooLarge(PlaylistFileParser.maxFileBytes + 16)) {
            try PlaylistFileParser.parseAppleMusicXML(huge)
        }
    }

    // MARK: - Spotify Token Hygiene

    @Test("sanitizeSpDc trims whitespace, strips sp_dc= prefix, and rejects CRLF or empty")
    func testSanitizeSpDc() {
        #expect(SpotifyAuthManager.sanitizeSpDc("  AQD_testToken123  ") == "AQD_testToken123")
        #expect(SpotifyAuthManager.sanitizeSpDc("sp_dc=AQD_testToken123") == "AQD_testToken123")
        #expect(SpotifyAuthManager.sanitizeSpDc("SP_DC=AQD_testToken123; Path=/") == "AQD_testToken123")
        #expect(SpotifyAuthManager.sanitizeSpDc("") == nil)
        #expect(SpotifyAuthManager.sanitizeSpDc("   ") == nil)
        #expect(SpotifyAuthManager.sanitizeSpDc("sp_dc=") == nil)
        #expect(SpotifyAuthManager.sanitizeSpDc("AQD\r\nX-Injected: 1") == nil)
        #expect(SpotifyAuthManager.sanitizeSpDc("AQD\ntoken") == nil)
        #expect(SpotifyAuthManager.sanitizeSpDc("AQD token") == nil)
    }

    // MARK: - Spotify Decoding & Sign-Out Wipe

    @Test("SpotifyAuthManager decodes playlists and tracks safely")
    func testSpotifyDecoding() throws {
        let playlistJSON = #"""
        {
          "items": [
            {
              "id": "pl123",
              "name": "Late Night",
              "tracks": { "total": 42 },
              "images": [{ "url": "https://i.scdn.co/image/abc" }]
            },
            {
              "id": "",
              "name": "Skipped"
            }
          ],
          "next": "https://evil.example/steal-token"
        }
        """#
        let playlists = try SpotifyAuthManager.decodePlaylists(from: Data(playlistJSON.utf8))
        #expect(playlists.items == [
            SpotifyPlaylistItem(
                id: "pl123",
                name: "Late Night",
                trackCount: 42,
                artworkURL: URL(string: "https://i.scdn.co/image/abc")
            )
        ])
        #expect(playlists.next == nil)

        let tracksJSON = #"""
        {
          "items": [
            {
              "track": {
                "name": "Midnight",
                "artists": [{ "name": "Artist One" }, { "name": "Artist Two" }],
                "album": { "name": "Night Album" },
                "duration_ms": 215000,
                "explicit": true,
                "external_ids": { "isrc": "USRC12300001" }
              }
            },
            {
              "track": null
            }
          ],
          "next": "https://api.spotify.com/v1/me/tracks?offset=50&limit=50"
        }
        """#
        let tracks = try SpotifyAuthManager.decodeTracks(from: Data(tracksJSON.utf8))
        #expect(tracks.tracks == [
            ImportedTrack(
                title: "Midnight",
                artist: "Artist One, Artist Two",
                album: "Night Album",
                durationSeconds: 215.0,
                isExplicit: true,
                isrc: "USRC12300001"
            )
        ])
        #expect(tracks.next?.host == "api.spotify.com")
    }

    @Test("SpotifyAuthManager connect stores token, fetches library, and signOut wipes all state")
    func testConnectAndSignOutWipe() async throws {
        let box = OSAllocatedUnfairLock<String?>(initialState: nil)
        let store = SpotifyAuthManager.CredentialStore(
            load: { box.withLock { $0 } },
            save: { value in box.withLock { $0 = value } },
            delete: { box.withLock { $0 = nil } }
        )

        let manager = SpotifyAuthManager(load: { request in
            let url = request.url!
            let json: String
            if url.host == "open.spotify.com" {
                let expiryMs = Int64((Date().timeIntervalSince1970 + 3600) * 1000)
                json = #"{"accessToken":"mem-bearer-1","accessTokenExpirationTimestampMs":\#(expiryMs),"isAnonymous":false}"#
            } else if url.path == "/v1/me" {
                json = #"{"id":"user1","display_name":"Alex"}"#
            } else if url.path == "/v1/me/playlists" {
                json = #"{"items":[{"id":"p1","name":"Favorites","tracks":{"total":1}}],"next":null}"#
            } else {
                json = #"{"items":[{"track":{"name":"Song A","artists":[{"name":"Artist A"}],"album":{"name":"Alb"},"duration_ms":180000,"explicit":false}}],"next":null}"#
            }
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }, store: store)

        let before = await manager.snapshot()
        #expect(before == SpotifyAuthSnapshot(isConnected: false, displayName: nil))

        let connected = try await manager.connect(spDc: "sp_dc=valid_cookie_value")
        #expect(connected == SpotifyAuthSnapshot(isConnected: true, displayName: "Alex"))
        #expect(box.withLock { $0 } == "valid_cookie_value")

        let playlists = try await manager.playlists()
        #expect(playlists.map(\.name) == ["Favorites"])

        let liked = try await manager.likedTracks()
        #expect(liked.count == 1)
        #expect(liked[0].title == "Song A")

        await manager.signOut()
        #expect(box.withLock { $0 } == nil)
        #expect(await manager.snapshot() == SpotifyAuthSnapshot(isConnected: false, displayName: nil))
        await #expect(throws: SpotifyAuthError.notConnected) {
            try await manager.playlists()
        }
    }
}
