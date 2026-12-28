import Foundation
import os
import Testing
@testable import RushCore

@Suite("Apple Music album import")
struct AlbumImportTests {

    // MARK: - Link

    @Test("Album links give the storefront and album id", arguments: [
        ("https://music.apple.com/us/album/abbey-road-remastered/1441164426", "us", "1441164426"),
        ("  https://music.apple.com/th/album/1441164426\n", "th", "1441164426"),
        ("https://music.apple.com/us/album/abbey-road/1441164426?i=1441164430&l=th", "us", "1441164426"),
        ("https://itunes.apple.com/gb/album/abbey-road/id1441164426?uo=4", "gb", "1441164426"),
        ("https://music.apple.com/jp/album/夜に駆ける/1490256978", "jp", "1490256978")
    ])
    func testAlbumLink(text: String, storefront: String, albumId: String) throws {
        let link = try #require(AppleMusicLink(text))
        #expect(link.storefront == storefront)
        #expect(link.id == albumId)
    }

    @Test("Anything that is not an Apple Music album link is refused", arguments: [
        "",
        "abbey road",
        "https://music.apple.com/us/artist/the-beatles/136975",
        "https://music.apple.com.example.com/us/album/abbey-road/1441164426",
        "https://open.spotify.com/album/0ETFjACtuP2ADo6LFhL6HN",
        "https://music.apple.com/us/album/abbey-road",
        "ftp://music.apple.com/us/album/abbey-road/1441164426"
    ])
    func testNotAnAlbumLink(text: String) {
        #expect(AppleMusicLink(text) == nil)
    }

    // MARK: - Fetch

    @Test("The album is read with its songs in disc and track order")
    func testFetchAlbum() async throws {
        let album = try await catalog(results: [
            collectionRow,
            songRow("Second", disc: 1, number: 2, of: 2, millis: 200_500),
            songRow("Third", disc: 2, number: 1, of: 1, explicitness: "explicit"),
            songRow("First", disc: 1, number: 1, of: 2)
        ]).album(for: link)

        #expect(album.title == "My Album")
        #expect(album.artist == "My Artist")
        #expect(album.tracks.map(\.title) == ["First", "Second", "Third"])
        #expect(album.tracks[1].durationSeconds == 200.5)
        #expect(album.tracks.map(\.isExplicit) == [false, false, true])
        #expect(album.tracks.allSatisfy { $0.album == "My Album" && $0.artist == "My Artist" })
        #expect(album.missingTrackCount == 0)
    }

    @Test("Songs Apple leaves out of the answer are counted")
    func testMissingSongsCounted() async throws {
        let album = try await catalog(results: [
            collectionRow,
            songRow("First", disc: 1, number: 1, of: 3),
            songRow("Third", disc: 1, number: 3, of: 3)
        ]).album(for: link)
        #expect(album.missingTrackCount == 1)
    }

    @Test("The request asks for the album's songs in the link's storefront")
    func testRequestURL() async throws {
        let requested = Recorder()
        let data = try lookupData([collectionRow, songRow("First", disc: 1, number: 1, of: 1)])
        let catalog = AppleMusicCatalog { url in
            await requested.add(url.absoluteString)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        _ = try await catalog.album(for: link)
        #expect(await requested.values == ["https://itunes.apple.com/lookup?id=42&entity=song&country=th&limit=200"])
    }

    @Test("An unknown album, an album without songs and a refused request are different errors")
    func testFetchErrors() async throws {
        await #expect(throws: AlbumImportError.albumNotFound) {
            try await catalog(results: []).album(for: link)
        }
        await #expect(throws: AlbumImportError.noSongs) {
            try await catalog(results: [collectionRow]).album(for: link)
        }
        await #expect(throws: AlbumImportError.requestFailed(403)) {
            try await catalog(results: [], status: 403).album(for: link)
        }
    }

    // MARK: - Matching

    @Test("Same title, artist and length is a match, however the title is dressed", arguments: [
        ("Come Together", "Come Together"),
        ("Come Together (Remastered 2009)", "Come Together"),
        ("Come Together", "Come Together - 2019 Remaster"),
        ("Come Together [feat. Guest]", "Come Together"),
        ("Come Together", "Come Together feat. Guest"),
        ("Don’t Stop & Go", "Don't Stop and Go"),
        ("Café", "CAFE"),
        ("?", "?")
    ])
    func testDressedTitleMatches(wanted: String, found: String) {
        let candidate = track("a", found, ["My Artist"], seconds: 202)
        #expect(TrackMatcher.match(source(wanted), in: [candidate]) == .matched(candidate))
    }

    @Test("A different song is not found", arguments: [
        ("Come Together", "Something"),
        ("?", "+"),
        ("ปา", "ป่า"),
        ("กิน", "กัน")
    ])
    func testDifferentSong(wanted: String, found: String) {
        let candidate = track("a", found, ["My Artist"], seconds: 200)
        #expect(TrackMatcher.match(source(wanted), in: [candidate]) == .notFound)
    }

    @Test("A live version or remix is never taken without asking", arguments: [
        "My Song (Live)", "My Song - Acoustic", "My Song (Remix)"
    ])
    func testOtherVersionIsUncertain(found: String) {
        let candidate = track("a", found, ["My Artist"], seconds: 200)
        #expect(TrackMatcher.match(source("My Song"), in: [candidate]) == .uncertain([candidate]))
    }

    @Test("A length or artist that disagrees needs a look")
    func testDisagreementIsUncertain() {
        let longer = track("a", "My Song", ["My Artist"], seconds: 260)
        let otherArtist = track("b", "My Song", ["Somebody Else"], seconds: 200)
        let unknownLength = track("c", "My Song", ["My Artist"], seconds: nil)
        for candidate in [longer, otherArtist, unknownLength] {
            #expect(TrackMatcher.match(source("My Song"), in: [candidate]) == .uncertain([candidate]))
        }
    }

    @Test("A cover of another length by someone else is not offered")
    func testUnrelatedCover() {
        let cover = track("a", "My Song", ["Somebody Else"], seconds: 260)
        #expect(TrackMatcher.match(source("My Song"), in: [cover]) == .notFound)
    }

    @Test("Artists match as a whole or by any one of them", arguments: [
        ("The Band", ["Band"]),
        ("Simon & Garfunkel", ["Simon & Garfunkel"]),
        ("Simon & Garfunkel", ["Simon", "Garfunkel"]),
        ("My Artist, Guest & Friend", ["Guest"]),
        ("My Artist", ["Other", "My Artist"])
    ])
    func testArtists(wanted: String, found: [String]) {
        let candidate = track("a", "My Song", found, seconds: 200)
        #expect(TrackMatcher.match(source("My Song", artist: wanted), in: [candidate]) == .matched(candidate))
    }

    @Test("An artist name inside a longer one is not the same artist")
    func testArtistSubstring() {
        let candidate = track("a", "My Song", ["Airbourne"], seconds: 200)
        #expect(TrackMatcher.match(source("My Song", artist: "Air"), in: [candidate]) == .uncertain([candidate]))
    }

    @Test("Among several matches the same album wins, then the explicit flag, then the closer length")
    func testPreference() {
        let compilation = track("a", "My Song", ["My Artist"], album: "Greatest Hits", seconds: 200)
        let clean = track("b", "My Song", ["My Artist"], album: "My Album", seconds: 200)
        let explicitFar = track("c", "My Song", ["My Artist"], album: "My Album", seconds: 203, explicit: true)
        let explicitNear = track("d", "My Song", ["My Artist"], album: "My Album (Deluxe Edition)", seconds: 201, explicit: true)
        let all = [compilation, clean, explicitFar, explicitNear]
        let wanted = source("My Song", explicit: true)

        #expect(TrackMatcher.match(wanted, in: all) == .matched(explicitNear))
        #expect(TrackMatcher.match(wanted, in: [compilation, clean, explicitFar]) == .matched(explicitFar))
        #expect(TrackMatcher.match(wanted, in: [compilation, clean]) == .matched(clean))
    }

    // MARK: - Whole album

    @Test("Each song is searched by its plain title and artist, in album order")
    func testAlbumMatch() async throws {
        let queries = Recorder()
        let hit = track("a", "First", ["My Artist"], seconds: 200)
        let matcher = AlbumMatcher { query in
            await queries.add(query)
            return query.hasPrefix("First") ? [hit] : []
        }
        let album = ImportedAlbum(
            title: "My Album",
            artist: "My Artist",
            tracks: [source("First (Remastered)"), source("Second")]
        )
        let results = try await matcher.match(album)

        #expect(Set(await queries.values) == Set(["First My Artist", "Second My Artist", "Second My Artist My Album"]))
        #expect(results.map(\.source.title) == ["First (Remastered)", "Second"])
        #expect(results.map(\.match) == [.matched(hit), .notFound])
    }

    @Test("A song without a sure match is searched again with the album's name")
    func testSecondSearch() async throws {
        let live = track("live", "First (Live)", ["My Artist"], seconds: 200)
        let studio = track("studio", "First", ["My Artist"], seconds: 200)
        let matcher = AlbumMatcher { query in
            query.hasSuffix("My Album") ? [live, studio] : [live]
        }
        let album = ImportedAlbum(title: "My Album (Remastered)", artist: "My Artist", tracks: [source("First")])
        #expect(try await matcher.match(album).map(\.match) == [.matched(studio)])

        let stillUnsure = AlbumMatcher { _ in [live] }
        #expect(try await stillUnsure.match(album).map(\.match) == [.uncertain([live])])
    }

    @Test("A failed search stops the import instead of reporting songs as not found")
    func testSearchFailure() async {
        let matcher = AlbumMatcher { _ in throw URLError(.notConnectedToInternet) }
        let album = ImportedAlbum(title: "My Album", artist: "My Artist", tracks: [source("First")])
        await #expect(throws: URLError.self) {
            try await matcher.match(album)
        }
    }

    @Test("Songs are searched signed out and in a fixed language, not the device's")
    func testSongSearchRequest() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SearchStub.self]
        let client = InnerTubeClient(session: URLSession(configuration: config))

        _ = try await client.searchSongs(query: "First My Artist")
        _ = try await client.searchSongs(query: "First My Artist", language: "fr")

        let sent = SearchStub.sent.withLock { $0 }
        #expect(sent.map(\.path) == ["/youtubei/v1/search", "/youtubei/v1/search"])
        #expect(sent.map(\.language) == ["en", "fr"])
        #expect(sent.map(\.query) == ["First My Artist", "First My Artist"])
        #expect(sent.allSatisfy { !$0.isSignedIn && $0.params == "EgWKAQIIAWoMEAMQBBAJEAoQBRAV" })
    }

    // MARK: - Helpers

    private actor Recorder {
        private(set) var values: [String] = []
        func add(_ value: String) { values.append(value) }
    }

    private var link: AppleMusicLink {
        AppleMusicLink("https://music.apple.com/th/album/my-album/42")!
    }

    private var collectionRow: [String: Any] {
        ["wrapperType": "collection", "collectionName": "My Album", "artistName": "My Artist"]
    }

    private func songRow(
        _ title: String,
        disc: Int,
        number: Int,
        of count: Int,
        millis: Int = 200_000,
        explicitness: String = "notExplicit"
    ) -> [String: Any] {
        [
            "wrapperType": "track", "kind": "song", "trackName": title, "artistName": "My Artist",
            "collectionName": "My Album", "discNumber": disc, "trackNumber": number, "trackCount": count,
            "trackTimeMillis": millis, "trackExplicitness": explicitness
        ]
    }

    private func lookupData(_ results: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["resultCount": results.count, "results": results])
    }

    private func catalog(results: [[String: Any]], status: Int = 200) throws -> AppleMusicCatalog {
        let data = try lookupData(results)
        return AppleMusicCatalog { url in
            (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func source(
        _ title: String,
        artist: String = "My Artist",
        explicit: Bool = false
    ) -> ImportedTrack {
        ImportedTrack(title: title, artist: artist, album: "My Album", durationSeconds: 200, isExplicit: explicit)
    }

    private func track(
        _ id: String,
        _ title: String,
        _ artists: [String],
        album: String? = nil,
        seconds: TimeInterval?,
        explicit: Bool = false
    ) -> Track {
        Track(
            id: id,
            title: title,
            artists: artists.map { ArtistRef(name: $0) },
            album: album.map { AlbumRef(name: $0) },
            durationSeconds: seconds,
            isExplicit: explicit
        )
    }
}

private final class SearchStub: URLProtocol, @unchecked Sendable {
    struct Sent: Sendable {
        let path: String
        let query: String?
        let params: String?
        let language: String?
        let isSignedIn: Bool
    }

    static let sent = OSAllocatedUnfairLock<[Sent]>(initialState: [])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let body = (try? JSONSerialization.jsonObject(with: bodyData())) as? [String: Any]
        let context = (body?["context"] as? [String: Any])?["client"] as? [String: Any]
        let entry = Sent(
            path: url.path,
            query: body?["query"] as? String,
            params: body?["params"] as? String,
            language: context?["hl"] as? String,
            isSignedIn: request.value(forHTTPHeaderField: "Authorization") != nil
                || request.value(forHTTPHeaderField: "Cookie") != nil
        )
        Self.sent.withLock { $0.append(entry) }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession hands a protocol the body as a stream.
    private func bodyData() -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}
