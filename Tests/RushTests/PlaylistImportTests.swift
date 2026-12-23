import Foundation
import Testing
@testable import RushCore

@Suite("Apple Music playlist import")
struct PlaylistImportTests {

    @Test("Playlist links are read, public and personal", arguments: [
        ("https://music.apple.com/us/playlist/todays-hits/pl.f4d106fed2bd41149aaacabb233eb5eb", "us", "pl.f4d106fed2bd41149aaacabb233eb5eb"),
        ("https://music.apple.com/th/playlist/pl.u-KVXBDYLtZ06yNE?l=en", "th", "pl.u-KVXBDYLtZ06yNE")
    ])
    func testLink(text: String, storefront: String, id: String) throws {
        let link = try #require(AppleMusicLink(text))
        #expect(link.kind == .playlist)
        #expect(link.storefront == storefront)
        #expect(link.id == id)
    }

    @Test("A link that is not a playlist id is refused", arguments: [
        "https://music.apple.com/us/playlist/todays-hits",
        "https://music.apple.com/us/playlist/x/1441164426",
        "https://music.apple.com/us/playlist/x/pl.a%2F..%2Fb",
        "https://music.apple.com.example.com/us/playlist/x/pl.abc"
    ])
    func testBadLink(text: String) {
        #expect(AppleMusicLink(text) == nil)
    }

    @Test("The playlist is read from its public page, in order, each song with its own album")
    func testFetch() async throws {
        let requested = Recorder()
        let html = try page(count: 3, songs: [
            song("First", artist: "A", album: "Al One", millis: 200_500),
            song("Second", artist: "B & C", album: "Al Two", millis: 100_000, explicit: true)
        ])
        let playlist = try await catalog(html, recording: requested).album(for: link)

        #expect(await requested.values == ["https://music.apple.com/us/playlist/x/pl.abc"])
        #expect(playlist.title == "My Mix")
        #expect(playlist.artist == "Curator")
        #expect(playlist.tracks.map(\.title) == ["First", "Second"])
        #expect(playlist.tracks.map(\.artist) == ["A", "B & C"])
        #expect(playlist.tracks.map(\.album) == ["Al One", "Al Two"])
        #expect(playlist.tracks[0].durationSeconds == 200.5)
        #expect(playlist.tracks.map(\.isExplicit) == [false, true])
        #expect(playlist.missingTrackCount == 1)
    }

    @Test("A part of the page that is not read cannot break the parts that are")
    func testOtherSectionsIgnored() async throws {
        let html = try page(count: 1, songs: [song("One", artist: "A", album: "X", millis: 1000)],
                            extra: [["itemKind": "bubbleLockup", "items": [["title": ["text": "shaped differently"], "duration": "soon"]]]])
        let playlist = try await catalog(html).album(for: link)
        #expect(playlist.tracks.map(\.title) == ["One"])
    }

    @Test("A personal playlist without structured data still reports songs that are not listed")
    func testFooterCount() async throws {
        let html = try page(count: nil, footer: "1,204 songs, 70 hours", songs: [song("One", artist: "A", album: "X", millis: 1000)])
        let playlist = try await catalog(html).album(for: link)
        #expect(playlist.missingTrackCount == 1203)
    }

    @Test("A missing playlist, an empty one and a changed page are different errors")
    func testErrors() async throws {
        await #expect(throws: AlbumImportError.albumNotFound) {
            try await catalog("", status: 404).album(for: link)
        }
        await #expect(throws: AlbumImportError.noSongs) {
            try await catalog(page(count: 0, songs: [])).album(for: link)
        }
        await #expect(throws: AlbumImportError.unreadablePage) {
            try await catalog("<html>redesigned</html>").album(for: link)
        }
    }

    // MARK: - Fixtures

    private var link: AppleMusicLink {
        AppleMusicLink("https://music.apple.com/us/playlist/my-mix/pl.abc")!
    }

    private func catalog(_ html: String, status: Int = 200, recording: Recorder? = nil) -> AppleMusicCatalog {
        AppleMusicCatalog { url in
            await recording?.add(url.absoluteString)
            return (Data(html.utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func song(_ title: String, artist: String, album: String, millis: Int, explicit: Bool = false) -> [String: Any] {
        ["title": title, "artistName": artist, "duration": millis, "showExplicitBadge": explicit,
         "tertiaryLinks": [["title": album]]]
    }

    /// The parts of a playlist page that are read, shaped like the real one.
    private func page(count: Int?, footer: String = "", songs: [[String: Any]], extra: [[String: Any]] = []) throws -> String {
        let sections: [[String: Any]] = [
            ["itemKind": "containerDetailHeaderLockup",
             "items": [["title": "My Mix", "subtitleLinks": [["title": "Curator"]]]]],
            ["itemKind": "trackLockup", "items": songs],
            ["itemKind": "containerDetailTracklistFooterLockup", "items": [["description": footer]]]
        ]
        let data = try JSONSerialization.data(withJSONObject: ["data": [["data": ["sections": sections + extra]]]])
        var html = "<html><head>"
        if let count {
            html += "<script id=schema:music-playlist type=\"application/ld+json\">{\"numTracks\":\(count)}</script>"
        }
        return html + "<script type=\"application/json\" id=\"serialized-server-data\">"
            + String(decoding: data, as: UTF8.self) + "</script></head></html>"
    }
}

private actor Recorder {
    private(set) var values: [String] = []
    func add(_ value: String) { values.append(value) }
}
