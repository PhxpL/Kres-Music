import Foundation
import KresShared
import Testing

@Suite("Desktop widget")
struct WidgetSnapshotTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test("What the app saves is what the widget reads")
    func testRoundTrip() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let song = NowPlayingSnapshot(title: "Song", artist: "Artist", isPlaying: true, upNext: ["Next"])
        try song.save(cover: Data([1, 2, 3]), in: folder)
        #expect(NowPlayingSnapshot.load(from: folder) == song)
        #expect(NowPlayingSnapshot.cover(in: folder) == Data([1, 2, 3]))
    }

    @Test("A song without a cover does not show the last one's")
    func testCoverRemoved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let song = NowPlayingSnapshot(title: "Song", artist: "Artist", isPlaying: true, upNext: [])
        try song.save(cover: Data([1]), in: folder)
        try song.save(cover: nil, in: folder)
        #expect(NowPlayingSnapshot.cover(in: folder) == nil)
    }

    @Test("Clearing leaves nothing about the song behind")
    func testClear() throws {
        let song = NowPlayingSnapshot(title: "Song", artist: "Artist", isPlaying: true, upNext: [])
        try song.save(cover: Data([1]), in: folder)
        NowPlayingSnapshot.clear(folder)
        #expect(NowPlayingSnapshot.load(from: folder) == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }
}
