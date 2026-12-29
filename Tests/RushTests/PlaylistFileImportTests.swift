import Foundation
import os
import Testing
@testable import RushCore

@Suite("Playlist file import (CSV, M3U, PLS, XSPF)")
struct PlaylistFileImportTests {

    @Test("Exportify CSV parses quoted fields, escaped quotes, semicolons, duration, explicit, and ISRC")
    func testExportifyCSV() throws {
        let csv = #"""
        \#u{FEFF}Track URI,Track Name,Artist Name(s),Album Name,Duration (ms),Explicit,ISRC
        spotify:track:1,"Hello, ""World""",Ashe;FINNEAS,"Moral of the Story, Vol. 1",198840,true,USRC12345678
        spotify:track:2,Simple Song,Solo Artist,Debut,180000,false,GBUM71505078
        """#
        let album = try PlaylistFileParser.parse(text: csv, format: .csv, title: "Private Likes")
        #expect(album.title == "Private Likes")
        #expect(album.tracks.count == 2)
        #expect(album.tracks[0] == ImportedTrack(
            title: "Hello, \"World\"",
            artist: "Ashe, FINNEAS",
            album: "Moral of the Story, Vol. 1",
            durationSeconds: 198.84,
            isExplicit: true,
            isrc: "USRC12345678"
        ))
        #expect(album.tracks[1] == ImportedTrack(
            title: "Simple Song",
            artist: "Solo Artist",
            album: "Debut",
            durationSeconds: 180.0,
            isExplicit: false,
            isrc: "GBUM71505078"
        ))
    }

    @Test("CSV handles embedded newlines inside quoted fields and >100 songs")
    func testCSVLargeAndMultiline() throws {
        var lines = ["Track Name,Artist Name(s),Album Name,Duration (ms),Explicit"]
        lines.append("\"Line 1\nLine 2\",Artist 0,Album 0,200000,false")
        for i in 1...125 {
            lines.append("Track \(i),Artist \(i),Album \(i),\(150_000 + i * 1000),false")
        }
        let album = try PlaylistFileParser.parseCSV(lines.joined(separator: "\r\n"), title: "Big Export")
        try #require(album.tracks.count == 126)
        #expect(album.tracks[0].title == "Line 1\nLine 2")
        #expect(album.tracks[125].title == "Track 125")
        #expect(album.tracks[125].durationSeconds == 275.0)
    }

    @Test("M3U8 parses #PLAYLIST, #EXTINF artist/title/duration, and bare paths")
    func testM3U8() throws {
        let m3u = """
        #EXTM3U
        #PLAYLIST:Late Night Drive
        #EXTINF:245,Daft Punk - Instant Crush
        /Users/me/Music/Daft Punk - Instant Crush.flac
        #EXTINF:-1,Just A Title
        https://example.com/stream.mp3
        /Users/me/Music/Radiohead%20-%20Nude.m4a
        """
        let album = try PlaylistFileParser.parse(text: m3u, title: "Fallback")
        #expect(album.title == "Late Night Drive")
        #expect(album.tracks == [
            ImportedTrack(title: "Instant Crush", artist: "Daft Punk", album: "", durationSeconds: 245, isExplicit: false),
            ImportedTrack(title: "Just A Title", artist: "", album: "", durationSeconds: nil, isExplicit: false),
            ImportedTrack(title: "Nude", artist: "Radiohead", album: "", durationSeconds: nil, isExplicit: false)
        ])
    }

    @Test("PLS parses TitleN, LengthN, and FileN in numeric order")
    func testPLS() throws {
        let pls = """
        [playlist]
        File10=/music/tenth.mp3
        Title10=Band Ten - Song Ten
        Length10=300
        File2=/music/Artist Two - Song Two.flac
        Length2=120
        File1=/music/first.mp3
        Title1=Solo Song
        Length1=-1
        NumberOfEntries=3
        """
        let album = try PlaylistFileParser.parse(text: pls, title: "PLS Mix")
        #expect(album.tracks == [
            ImportedTrack(title: "Solo Song", artist: "", album: "", durationSeconds: nil, isExplicit: false),
            ImportedTrack(title: "Song Two", artist: "Artist Two", album: "", durationSeconds: 120, isExplicit: false),
            ImportedTrack(title: "Song Ten", artist: "Band Ten", album: "", durationSeconds: 300, isExplicit: false)
        ])
    }

    @Test("XSPF parses playlist title and track metadata")
    func testXSPF() throws {
        let xspf = """
        <?xml version="1.0" encoding="UTF-8"?>
        <playlist version="1" xmlns="http://xspf.org/ns/0/">
          <title>Roadtrip</title>
          <trackList>
            <track>
              <title>Dreams</title>
              <creator>Fleetwood Mac</creator>
              <album>Rumours</album>
              <duration>257000</duration>
            </track>
            <track>
              <title>Mystery</title>
            </track>
          </trackList>
        </playlist>
        """
        let album = try PlaylistFileParser.parse(text: xspf, title: "Default")
        #expect(album.title == "Roadtrip")
        #expect(album.tracks == [
            ImportedTrack(title: "Dreams", artist: "Fleetwood Mac", album: "Rumours", durationSeconds: 257, isExplicit: false),
            ImportedTrack(title: "Mystery", artist: "", album: "", durationSeconds: nil, isExplicit: false)
        ])
    }

    @Test("Malformed XSPF and empty playlists throw descriptive errors")
    func testErrors() {
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseXSPF("<playlist><trackList><track></playlist>")
        }
        #expect(throws: PlaylistFileImportError.noSongs) {
            try PlaylistFileParser.parseCSV("Track Name,Artist Name(s)\n")
        }
        #expect(throws: PlaylistFileImportError.noSongs) {
            try PlaylistFileParser.parseM3U("#EXTM3U\n")
        }
        #expect(throws: PlaylistFileImportError.unsupportedFormat("")) {
            try PlaylistFileParser.parse(text: "just some random text")
        }
    }

    @Test("File URL parsing detects extension and uses filename as fallback title")
    func testParseFromURL() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("kres-playlist-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let fileURL = dir.appendingPathComponent("My Export.csv")
        let content = "Track Name,Artist Name(s),Duration (ms)\nTrack A,Artist A,123000\n"
        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        let parsed = try PlaylistFileParser.parse(url: fileURL)
        #expect(parsed.format == .csv)
        #expect(parsed.album.title == "My Export")
        #expect(parsed.album.tracks.count == 1)
    }

    @Test("AlbumMatcher limits concurrent in-flight searches to 4 and preserves track order")
    func testBoundedConcurrency() async throws {
        let tracker = ConcurrencyTracker()
        let tracks = (0..<12).map { i in
            ImportedTrack(title: "Song \(i)", artist: "Artist", album: "Album", durationSeconds: 200, isExplicit: false)
        }
        let album = ImportedAlbum(title: "Album", artist: "Artist", tracks: tracks)

        let matcher = AlbumMatcher { query in
            await tracker.enter()
            try? await Task.sleep(for: .milliseconds(25))
            await tracker.exit()
            let parts = query.split(separator: " ")
            let number = parts.count >= 2 ? String(parts[1]) : "0"
            return [Track(
                id: "id-\(number)",
                title: "Song \(number)",
                artists: [ArtistRef(name: "Artist")],
                album: AlbumRef(name: "Album"),
                durationSeconds: 200
            )]
        }

        let results = try await matcher.match(album)
        #expect(results.map(\.source.title) == tracks.map(\.title))
        #expect(results.allSatisfy {
            if case .matched = $0.match { return true }
            return false
        })
        let peak = await tracker.peak
        #expect(peak >= 2 && peak <= AlbumMatcher.maxConcurrentSearches)
    }

    @Test("Catalog URL builders throw unreadablePage instead of force-unwrapping")
    func testSafeCatalogRequests() async throws {
        let link = try #require(SpotifyLink("spotify:playlist:37i9dQZF1DXcBWIGoYBM5M"))
        let catalog = SpotifyCatalog { url in
            (Data("invalid".utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        await #expect(throws: SpotifyImportError.unreadablePage) {
            try await catalog.album(for: link)
        }
    }

    @Test("Rejects playlist files larger than maxFileBytes before loading into memory")
    func rejectsOversizedPlaylistFile() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-oversized-\(UUID().uuidString).m3u")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(repeating: 0x23, count: PlaylistFileParser.maxFileBytes + 1).write(to: url)
        #expect(throws: PlaylistFileImportError.fileTooLarge(PlaylistFileParser.maxFileBytes + 1)) {
            try PlaylistFileParser.parse(url: url)
        }
    }

    @Test("Rejects XSPF containing DOCTYPE or ENTITY declarations")
    func rejectsXSPFWithDoctypeOrEntity() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE playlist [<!ENTITY lol "lol">]>
        <playlist version="1" xmlns="http://xspf.org/ns/0/">
          <trackList><track><title>&lol;</title></track></trackList>
        </playlist>
        """
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseXSPF(xml)
        }
    }

    private actor ConcurrencyTracker {
        private var current = 0
        private(set) var peak = 0

        func enter() {
            current += 1
            if current > peak { peak = current }
        }

        func exit() {
            current -= 1
        }
    }
}
