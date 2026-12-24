import Foundation
import os
import Testing
@testable import RushCore

@Suite("Moving covers")
struct MovingCoverTests {

    private static let track = Track(
        id: "v1", title: "Night Bus (feat. Ada)", artists: [ArtistRef(id: nil, name: "Mira Vale")],
        album: AlbumRef(id: nil, name: "City Lights"), durationSeconds: 200
    )

    private static func song(_ title: String, by artist: String = "Mira Vale", on album: String, id: Int, seconds: Int = 200) -> String {
        """
        {"trackName":"\(title)","artistName":"\(artist)","collectionName":"\(album)","collectionId":\(id),
         "trackTimeMillis":\(seconds * 1000),"collectionViewUrl":"https://music.apple.com/us/album/x/\(id)?i=1&uo=4"}
        """
    }

    private static func page(video: String?) -> String {
        let motion = video.map { #","videoArtwork":{"dictionary":{"motionDetailSquare":{"video":"\#($0)"}}}"# } ?? ""
        return """
        <html><script type="application/json" id="serialized-server-data">{"data":[{"data":{"sections":[
        {"itemKind":"containerDetailHeaderLockup","items":[{"title":"City Lights"\(motion)}]}]}}]}</script></html>
        """
    }

    private static let master = """
    #EXTM3U
    #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=97245,VIDEO-RANGE=SDR,CODECS="avc1",RESOLUTION=960x960,URI="frames.m3u8"
    #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=1,BANDWIDTH=2300000,VIDEO-RANGE=SDR,CODECS="hvc1",RESOLUTION=768x768
    small.m3u8
    #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=1,BANDWIDTH=3492000,VIDEO-RANGE=PQ,CODECS="hvc1",RESOLUTION=960x960
    hdr.m3u8
    #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=1,BANDWIDTH=4484000,VIDEO-RANGE=SDR,CODECS="avc1",RESOLUTION=960x960
    big.m3u8
    #EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=9,BANDWIDTH=3493000,VIDEO-RANGE=SDR,CODECS="hvc1",RESOLUTION=960x960
    right.m3u8
    """

    private static let playlist = """
    #EXTM3U
    #EXT-X-MAP:URI="loop-.mp4",BYTERANGE="897@0"
    #EXTINF:3.73333,
    #EXT-X-BYTERANGE:1016903@897
    loop-.mp4
    #EXT-X-ENDLIST
    """

    private final class Web: Sendable {
        let pages: [String: String]
        let asked = OSAllocatedUnfairLock(initialState: [String]())
        init(_ pages: [String: String]) { self.pages = pages }

        var load: MovingCoverFinder.Load {
            { [self] url in
                let key = url.host() == "itunes.apple.com" ? "search" : url.absoluteString
                asked.withLock { $0.append(key) }
                guard let text = pages[key] else { throw URLError(.notConnectedToInternet) }
                return (Data(text.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }
    }

    private static let video = "https://mvod.itunes.apple.com/a/cover.m3u8"

    private static func web(songs: [String], pages: [Int: String?]) -> Web {
        var all = [
            "search": #"{"results":[\#(songs.joined(separator: ","))]}"#,
            video: master,
            "https://mvod.itunes.apple.com/a/right.m3u8": playlist
        ]
        for (id, video) in pages { all["https://music.apple.com/us/album/x/\(id)"] = page(video: video) }
        return Web(all)
    }

    @Test("The loop of the song's own album is found")
    func testFinds() async throws {
        let web = Self.web(
            songs: [
                Self.song("Night Bus", on: "Night Bus - Single", id: 1),
                Self.song("Night Bus", on: "City Lights (Deluxe Edition)", id: 2)
            ],
            pages: [1: "https://mvod.itunes.apple.com/other.m3u8", 2: Self.video]
        )
        let loop = try await MovingCoverFinder(load: web.load).loop(for: Self.track)
        #expect(loop?.absoluteString == "https://mvod.itunes.apple.com/a/loop-.mp4")
    }

    @Test("Another edition of the album is tried when the first has a still cover")
    func testNextEdition() async throws {
        let web = Self.web(
            songs: [Self.song("Night Bus", on: "City Lights", id: 1), Self.song("Night Bus", on: "City Lights", id: 2)],
            pages: [1: nil, 2: Self.video]
        )
        #expect(try await MovingCoverFinder(load: web.load).loop(for: Self.track) != nil)
    }

    @Test("A cover that belongs to something else is never used", arguments: [
        song("Night Bus", on: "Night Bus - Single", id: 1),
        song("Night Bus", by: "Karaoke Stars", on: "City Lights", id: 1),
        song("Day Bus", on: "City Lights", id: 1)
    ])
    func testOtherCover(result: String) async throws {
        let web = Self.web(songs: [result], pages: [1: Self.video])
        #expect(try await MovingCoverFinder(load: web.load).loop(for: Self.track) == nil)
        #expect(web.asked.withLock { $0 } == ["search"])
    }

    @Test("Without an album name the length has to agree", arguments: [(200, true), (260, false)])
    func testNoAlbum(seconds: Int, found: Bool) async throws {
        let track = Track(
            id: "v2", title: "Night Bus", artists: [ArtistRef(id: nil, name: "Mira Vale")], durationSeconds: 200
        )
        let web = Self.web(songs: [Self.song("Night Bus", on: "Any", id: 1, seconds: seconds)], pages: [1: Self.video])
        let loop = try await MovingCoverFinder(load: web.load).loop(for: track)
        #expect((loop != nil) == found)
    }

    @Test("A video from anywhere but Apple is refused", arguments: [
        "http://mvod.itunes.apple.com/a/cover.m3u8", "https://example.com/apple.com/cover.m3u8", "https://evilapple.com/cover.m3u8"
    ])
    func testForeignVideo(video: String) async throws {
        let web = Self.web(songs: [Self.song("Night Bus", on: "City Lights", id: 1)], pages: [1: video])
        #expect(try await MovingCoverFinder(load: web.load).loop(for: Self.track) == nil)
        #expect(web.asked.withLock { $0 }.count == 2)
    }

    @Test("A single borrows the loop of the album with the same recording", arguments: [(200, true), (260, false)])
    func testSingleBorrows(seconds: Int, found: Bool) async throws {
        let single = Track(
            id: "v3", title: "Night Bus", artists: [ArtistRef(id: nil, name: "Mira Vale")],
            album: AlbumRef(id: nil, name: "Night Bus"), durationSeconds: 200
        )
        let web = Self.web(
            songs: [
                Self.song("Night Bus", on: "City Lights", id: 2, seconds: seconds),
                Self.song("Night Bus", on: "Night Bus - Single", id: 1)
            ],
            pages: [1: nil, 2: Self.video]
        )
        let loop = try await MovingCoverFinder(load: web.load).loop(for: single)
        #expect((loop != nil) == found)
        // Its own release is asked first.
        #expect(web.asked.withLock { $0 }.dropFirst().first == "https://music.apple.com/us/album/x/1")
    }

    // MARK: - Community list

    private static let list = URL(string: "https://list.example/canvas.json")!

    private static func listed(_ url: String, song: String = "Night Bus", artist: String = "Mira Vale") -> Web {
        Web([
            "search": #"{"results":[]}"#,
            list.absoluteString: #"{"items":[{"song":"\#(song)","artist":"\#(artist)","album":"City Lights","url":"\#(url)"}]}"#,
            video: master,
            "https://mvod.itunes.apple.com/a/right.m3u8": playlist
        ])
    }

    @Test("The list's loop is used when Apple has none", arguments: [
        ("https://list.example/1.mp4", "https://list.example/1.mp4"),
        (video, "https://mvod.itunes.apple.com/a/loop-.mp4")
    ])
    func testListed(entry: String, loop: String) async throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let web = Self.listed(entry)
        let asked = OSAllocatedUnfairLock(initialState: [String]())
        let store = MovingCoverStore(folder: folder, finder: MovingCoverFinder(load: web.load, community: Self.list)) { url in
            asked.withLock { $0.append(url.absoluteString) }
            return Data("film".utf8)
        }
        #expect(await store.file(for: Self.track) != nil)
        #expect(asked.withLock { $0 } == [loop])
    }

    @Test("Another song, and an address from elsewhere, are refused", arguments: [
        ("https://list.example/1.mp4", "Day Bus", "Mira Vale"),
        ("https://list.example/1.mp4", "Night Bus", "Karaoke Stars"),
        ("https://elsewhere.example/1.mp4", "Night Bus", "Mira Vale"),
        ("http://list.example/1.mp4", "Night Bus", "Mira Vale")
    ])
    func testListRefuses(url: String, song: String, artist: String) async throws {
        let web = Self.listed(url, song: song, artist: artist)
        let finder = MovingCoverFinder(load: web.load, community: Self.list)
        #expect(try await finder.listedLoop(for: Self.track) == nil)
    }

    // MARK: - Files

    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("moving-covers-\(UUID().uuidString)")
    }

    @Test("A loop is downloaded once, for every song of its album")
    func testDownloadsOnce() async throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let web = Self.web(songs: [Self.song("Night Bus", on: "City Lights", id: 1)], pages: [1: Self.video])
        let downloads = OSAllocatedUnfairLock(initialState: 0)
        let store = MovingCoverStore(folder: folder, finder: MovingCoverFinder(load: web.load)) { _ in
            downloads.withLock { $0 += 1 }
            return Data("film".utf8)
        }
        async let first = store.file(for: Self.track)
        async let second = store.file(for: Self.track)
        let files = await [first, second]
        #expect(files[0] == files[1])
        #expect(try Data(contentsOf: #require(files[0])) == Data("film".utf8))

        let later = MovingCoverStore(folder: folder, finder: MovingCoverFinder(load: web.load)) { _ in
            downloads.withLock { $0 += 1 }
            return Data()
        }
        #expect(await later.file(for: Self.track) == files[0])
        #expect(downloads.withLock { $0 } == 1)
    }

    @Test("A song without a moving cover is asked about once, a lost connection again")
    func testRemembersNone() async throws {
        let none = Self.web(songs: [], pages: [:])
        let store = MovingCoverStore(folder: folder(), finder: MovingCoverFinder(load: none.load)) { _ in Data() }
        #expect(await store.file(for: Self.track) == nil)
        #expect(await store.file(for: Self.track) == nil)
        #expect(none.asked.withLock { $0 }.count == 1)

        let offline = Web([:])
        let retrying = MovingCoverStore(folder: folder(), finder: MovingCoverFinder(load: offline.load)) { _ in Data() }
        _ = await retrying.file(for: Self.track)
        _ = await retrying.file(for: Self.track)
        #expect(offline.asked.withLock { $0 }.count == 2)
    }

    @Test("The oldest loops go when the folder is full, never the new one")
    func testTrims() async throws {
        let folder = folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, age) in [("old", 300.0), ("newer", 100.0)] {
            let file = folder.appendingPathComponent("\(name).mp4")
            try Data(count: 60).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: file.path)
        }
        let web = Self.web(songs: [Self.song("Night Bus", on: "City Lights", id: 1)], pages: [1: Self.video])
        let store = MovingCoverStore(folder: folder, limit: 120, finder: MovingCoverFinder(load: web.load)) { _ in Data(count: 60) }
        let file = try #require(await store.file(for: Self.track))
        let left = try Set(FileManager.default.contentsOfDirectory(atPath: folder.path))
        #expect(left == ["newer.mp4", file.lastPathComponent])
    }
}
