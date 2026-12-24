import Foundation
import Testing
@testable import RushCore

@Suite("Parsing and lyrics regressions")
struct ParsingRegressionTests {

    // MARK: - Lyrics

    @Test("Background vocals split into syllables stay out of the main line")
    func testNestedBackgroundVocals() throws {
        let ttml = """
        <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>\
        <p begin="1s" end="6s"><span begin="1s" end="2s">Hello</span> \
        <span ttm:role="x-bg"><span begin="2s" end="3s">(oh</span> <span begin="3s" end="4s">yeah</span> \
        <span begin="4s" end="5s">baby)</span></span> <span begin="5s" end="6s">world</span></p>\
        </div></body></tt>
        """
        let line = try #require(TTMLParser.parse(ttml).first)
        #expect(line.text == "Hello world")
        #expect(line.backgroundText == "(oh yeah baby)")
        #expect(line.syllables.map(\.text) == ["Hello", "world"])
    }

    @Test("Translations split into spans are skipped entirely")
    func testNestedTranslation() throws {
        let ttml = """
        <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>\
        <p begin="1s" end="6s"><span begin="1s" end="2s">Hello</span>\
        <span ttm:role="x-translation"><span begin="1s" end="2s">Hola</span> <span begin="2s" end="3s">amigo</span></span></p>\
        </div></body></tt>
        """
        let line = try #require(TTMLParser.parse(ttml).first)
        #expect(line.text == "Hello")
        #expect(line.backgroundText == nil)
    }

    @Test("lrc.red hits for another song are rejected so the right lyrics win", arguments: [
        #"{"isrc":"HIT1","title":"Totally Different","artist":"Someone Else","duration":90.0}"#,
        #"{"isrc":"HIT1","artist":"My Artist","duration":200.0}"#,
        #"{"isrc":"HIT1","title":"My Song","artist":"Someone Else","duration":231.0}"#,
        #"{"isrc":"HIT1","title":"My Song","artist":"Someone Else","duration":196.5}"#
    ])
    func testUnrelatedLyricHitRejected(hit: String) async {
        let doc = await fetchLyrics(hits: "[\(hit)]")
        #expect(doc?.source == .lrclib)
    }

    @Test("lrc.red picks the hit by the same artist, not just the first with that title")
    func testLyricHitMatchesArtist() async {
        let doc = await fetchLyrics(hits: """
        [{"isrc":"HIT1","title":"My Song","artist":"Someone Else","duration":200.0},\
        {"isrc":"HIT2","title":"My Song","artist":"MY ARTIST, Guest","duration":201.0}]
        """)
        #expect(doc?.source == .lrcRed)
        #expect(doc?.lines.first?.text == "HIT2")
    }

    private func fetchLyrics(hits: String) async -> LyricDocument? {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LyricsStub.self]
        config.httpAdditionalHeaders = ["X-Stub-Hits": Data(hits.utf8).base64EncodedString()]
        let repository = LyricsRepository(session: URLSession(configuration: config))
        return await repository.fetchLyrics(for: Track(
            id: "stub", title: "My Song", artists: [ArtistRef(name: "My Artist")], durationSeconds: 200
        ))
    }

    // MARK: - Albums and playlists

    @Test("Album rows without an artist take artist, cover and album from the header")
    func testAlbumTracksInheritHeader() throws {
        let detail = InnerTubeParser.parsePlaylistDetail(id: "MPREb_abc", json: albumPage(rows: [
            row(id: "v1", columns: [["15 Step"], [], ["24M plays"]]),
            row(id: "v2", columns: [["Duet"], ["Guest Singer"], ["1M plays"]])
        ]))
        let first = try #require(detail.tracks.first)
        #expect(first.artists == [ArtistRef(id: "UCradiohead", name: "Radiohead")])
        #expect(first.album == AlbumRef(id: "MPREb_abc", name: "In Rainbows"))
        #expect(first.artworkURL?.absoluteString == "https://lh3.googleusercontent.com/cover=w544-h544")
        #expect(detail.tracks.last?.artistDisplay == "Guest Singer")
    }

    @Test("Playlist rows read the album from its own column")
    func testPlaylistTrackAlbumColumn() throws {
        var item = row(id: "v1", columns: [["Nude"], ["Radiohead"]])
        var renderer = try #require(item["musicResponsiveListItemRenderer"] as? [String: Any])
        var columns = try #require(renderer["flexColumns"] as? [[String: Any]])
        columns.append(column([linkedRun("In Rainbows", browseId: "MPREb_abc")]))
        renderer["flexColumns"] = columns
        item["musicResponsiveListItemRenderer"] = renderer
        let detail = InnerTubeParser.parsePlaylistDetail(id: "VLx", json: playlistPage(entries: [item]))
        #expect(detail.tracks.first?.album == AlbumRef(id: "MPREb_abc", name: "In Rainbows"))
    }

    @Test("An artist page takes its name, picture and about text from its own header",
          arguments: ["musicImmersiveHeaderRenderer", "musicVisualHeaderRenderer"])
    func testArtistHeader(renderer: String) {
        var json = playlistPage(entries: [row(id: "v1", columns: [["A"], ["B"]])])
        json["header"] = [renderer: [
            "title": ["runs": [["text": "Radiohead"]]],
            "description": ["runs": [["text": "A band."]]],
            "thumbnail": ["musicThumbnailRenderer": ["thumbnail": ["thumbnails": [
                ["url": "https://lh3.googleusercontent.com/band=w540-h225", "width": 540]
            ]]]]
        ]]
        let detail = InnerTubeParser.parsePlaylistDetail(id: "UCradiohead", json: json)
        #expect(detail.title == "Radiohead")
        #expect(detail.descriptionText == "A band.")
        #expect(detail.artworkURL?.absoluteString == "https://lh3.googleusercontent.com/band=w540-h225")
        #expect(detail.tracks.count == 1)
    }

    @Test("An artist page without a header is not called Playlist")
    func testArtistWithoutHeader() {
        let detail = InnerTubeParser.parsePlaylistDetail(id: "UCradiohead", json: playlistPage(entries: []))
        #expect(detail.title.isEmpty)
    }

    @Test("A long playlist reports the token for its next page")
    func testPlaylistContinuationToken() {
        let detail = InnerTubeParser.parsePlaylistDetail(id: "VLx", json: playlistPage(entries: [
            row(id: "v1", columns: [["A"], ["B"]]), continuationEntry("NEXT")
        ]))
        #expect(detail.tracks.count == 1)
        #expect(detail.continuation == "NEXT")
    }

    @Test("Explicit songs are marked")
    func testExplicitBadge() throws {
        var item = row(id: "v1", columns: [["A"], ["B"]])
        var renderer = try #require(item["musicResponsiveListItemRenderer"] as? [String: Any])
        renderer["badges"] = [["musicInlineBadgeRenderer": ["icon": ["iconType": "MUSIC_EXPLICIT_BADGE"]]]]
        item["musicResponsiveListItemRenderer"] = renderer
        let detail = InnerTubeParser.parsePlaylistDetail(id: "VLx", json: playlistPage(entries: [
            item, row(id: "v2", columns: [["C"], ["D"]])
        ]))
        #expect(detail.tracks.map(\.isExplicit) == [true, false])
    }

    @Test("A linked artist whose name looks like a time is not read as a duration")
    func testClockLikeArtistName() throws {
        let item: [String: Any] = ["musicResponsiveListItemRenderer": [
            "playlistItemData": ["videoId": "v1"],
            "flexColumns": [column([["text": "Song"]]), column([linkedRun("4:44", browseId: "UCclock")])]
        ]]
        let track = try #require(InnerTubeParser.parsePlaylistDetail(id: "VLx", json: playlistPage(entries: [item])).tracks.first)
        #expect(track.artistDisplay == "4:44")
        #expect(track.durationSeconds == nil)
    }

    @Test("Search reads results placed directly in their section, without a shelf")
    func testSearchResultsWithoutShelf() {
        let album: [String: Any] = ["musicResponsiveListItemRenderer": [
            "navigationEndpoint": ["browseEndpoint": ["browseId": "MPREb_abc"]],
            "flexColumns": [column([["text": "After Hours"]]), column([["text": "Album"]])]
        ]]
        let song = row(id: "v1", columns: [["After Hours"], ["Song", " • ", "The Weeknd"]])
        let results = InnerTubeParser.parseSearchResults(["contents": ["tabbedSearchResultsRenderer": ["tabs": [
            ["tabRenderer": ["content": ["sectionListRenderer": ["contents": [
                ["itemSectionRenderer": ["contents": [album]]],
                ["itemSectionRenderer": ["contents": [song]]]
            ]]]]]
        ]]]])
        #expect(results.albums.map(\.title) == ["After Hours"])
        #expect(results.tracks.map(\.id) == ["v1"])
        #expect(results.tracks.first?.artistDisplay == "The Weeknd")
    }

    @Test("Songs under an artist's top result show that artist")
    func testArtistCardSongs() {
        let card: [String: Any] = [
            "title": ["runs": [linkedRun("Radiohead", browseId: "UCradiohead")]],
            "contents": [row(id: "v1", columns: [["Karma Police"], ["Song", " • ", "4:22"]])]
        ]
        let results = InnerTubeParser.parseSearchResults(["contents": ["sectionListRenderer": ["contents": [
            ["musicCardShelfRenderer": card],
            ["itemSectionRenderer": ["contents": [row(id: "v2", columns: [["Untitled"], ["Video"]])]]]
        ]]]])
        #expect(results.tracks.map(\.artists) == [[ArtistRef(id: "UCradiohead", name: "Radiohead")], []])
    }

    @Test("Artwork upgrade leaves larger YouTube thumbnails intact", arguments: [
        ("hqdefault.jpg", "sddefault.jpg"), ("mqdefault.jpg", "sddefault.jpg"), ("default.jpg", "sddefault.jpg"),
        ("sddefault.jpg", "sddefault.jpg"), ("maxresdefault.jpg", "maxresdefault.jpg")
    ])
    func testArtworkUpgrade(input: String, expected: String) {
        let upgraded = ArtworkURLHelper.upgrade(URL(string: "https://i.ytimg.com/vi/abc/\(input)"))
        #expect(upgraded?.lastPathComponent == expected)
    }
}

// MARK: - InnerTube fixtures (shapes copied from live WEB_REMIX responses)

func linkedRun(_ text: String, browseId: String) -> [String: Any] {
    ["text": text, "navigationEndpoint": ["browseEndpoint": ["browseId": browseId]]]
}

func column(_ runs: [[String: Any]]) -> [String: Any] {
    ["musicResponsiveListItemFlexColumnRenderer": ["text": runs.isEmpty ? [:] : ["runs": runs]]]
}

func row(id: String, columns: [[String]]) -> [String: Any] {
    ["musicResponsiveListItemRenderer": [
        "playlistItemData": ["videoId": id],
        "flexColumns": columns.map { column($0.map { ["text": $0] }) }
    ]]
}

func continuationEntry(_ token: String) -> [String: Any] {
    ["continuationItemRenderer": ["continuationEndpoint": ["continuationCommand": ["token": token]]]]
}

func playlistPage(entries: [[String: Any]]) -> [String: Any] {
    ["contents": ["twoColumnBrowseResultsRenderer": ["secondaryContents": ["sectionListRenderer": [
        "contents": [["musicPlaylistShelfRenderer": ["contents": entries]]]
    ]]]]]
}

func albumPage(rows: [[String: Any]]) -> [String: Any] {
    let header: [String: Any] = [
        "title": ["runs": [["text": "In Rainbows"]]],
        "subtitle": ["runs": [["text": "Album"], ["text": " • "], ["text": "2007"]]],
        "straplineTextOne": ["runs": [linkedRun("Radiohead", browseId: "UCradiohead")]],
        "thumbnail": ["musicThumbnailRenderer": ["thumbnail": ["thumbnails": [
            ["url": "https://lh3.googleusercontent.com/cover=w544-h544", "width": 544, "height": 544]
        ]]]]
    ]
    return ["contents": ["twoColumnBrowseResultsRenderer": [
        "tabs": [["tabRenderer": ["content": ["sectionListRenderer": [
            "contents": [["musicResponsiveHeaderRenderer": header]]
        ]]]]],
        "secondaryContents": ["sectionListRenderer": ["contents": [["musicShelfRenderer": ["contents": rows]]]]]
    ]]]
}

/// Serves lrc.red search hits from a request header; every `.ttml` contains its own ISRC as text.
private final class LyricsStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        var body: String?
        if url.absoluteString.contains("lrc.red/search.json"),
           let encoded = request.value(forHTTPHeaderField: "X-Stub-Hits"),
           let hits = Data(base64Encoded: encoded) {
            body = #"{"hits":"# + String(decoding: hits, as: UTF8.self) + "}"
        } else if url.pathExtension == "ttml" {
            let isrc = url.deletingPathExtension().lastPathComponent
            body = #"<tt><body><div><p begin="1s" end="2s"><span begin="1s" end="2s">\#(isrc)</span></p></div></body></tt>"#
        } else if url.host == "lrclib.net" {
            body = #"{"syncedLyrics":"[00:01.00]right song"}"#
        }
        let response = HTTPURLResponse(url: url, statusCode: body == nil ? 404 : 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((body ?? "").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
