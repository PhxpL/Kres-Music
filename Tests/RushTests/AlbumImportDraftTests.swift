import Foundation
import Testing
@testable import RushCore

@Suite("Album import choices")
struct AlbumImportDraftTests {
    private func source(_ title: String) -> ImportedTrack {
        ImportedTrack(title: title, artist: "A", album: "Al", durationSeconds: 100, isExplicit: false)
    }

    private func draft() -> AlbumImportDraft {
        AlbumImportDraft(
            album: ImportedAlbum(title: "Al", artist: "A", tracks: [source("one"), source("two"), source("three")]),
            imports: [
                TrackImport(source: source("one"), match: .matched(Track(id: "m", title: "one"))),
                TrackImport(source: source("two"), match: .uncertain([Track(id: "u1", title: "two"), Track(id: "u2", title: "two live")])),
                TrackImport(source: source("three"), match: .notFound)
            ]
        )
    }

    @Test("Only confident matches go in until the person picks")
    func testDefaults() {
        #expect(draft().videoIds == ["m"])
        #expect(draft().reviewCount == 1)
        #expect(draft().notFoundCount == 1)
    }

    @Test("A picked song goes in at its album position, and can be skipped again")
    func testPick() {
        var d = draft()
        d.pick("u2", at: 1)
        #expect(d.videoIds == ["m", "u2"])
        #expect(d.reviewCount == 0)
        d.pick(nil, at: 1)
        #expect(d.videoIds == ["m"])
    }

    @Test("A song that was not offered cannot be picked")
    func testForeignPick() {
        var d = draft()
        d.pick("zzz", at: 1)
        d.pick("u1", at: 0)
        d.pick("u1", at: 9)
        #expect(d.videoIds == ["m"])
    }

    @Test("Two songs matched to one video are counted once, as the playlist will hold it")
    func testSharedVideo() {
        let same = Track(id: "m", title: "one")
        let d = AlbumImportDraft(
            album: ImportedAlbum(title: "Al", artist: "A", tracks: [source("one"), source("one")]),
            imports: [
                TrackImport(source: source("one"), match: .matched(same)),
                TrackImport(source: source("one"), match: .matched(same))
            ]
        )
        #expect(d.videoIds == ["m"])
    }

    @Test("One failed search is tried again instead of losing the whole album")
    func testRetry() async throws {
        let calls = Counter()
        let matcher = AlbumMatcher(search: { _ in
            await calls.add(1)
            if await calls.values.count == 1 { throw URLError(.networkConnectionLost) }
            return [Track(id: "m", title: "one", artists: [ArtistRef(name: "A")], durationSeconds: 100)]
        })
        let imports = try await matcher.match(ImportedAlbum(title: "Al", artist: "A", tracks: [source("one")]))
        #expect(imports.first?.match != .notFound)
    }

    @Test("Matching reports each finished song")
    func testProgress() async throws {
        let counts = Counter()
        let matcher = AlbumMatcher(search: { _ in [] })
        _ = try await matcher.match(
            ImportedAlbum(title: "Al", artist: "A", tracks: [source("one"), source("two")]),
            onProgress: { await counts.add($0) }
        )
        #expect(await counts.values == [1, 2])
    }
}

private actor Counter {
    private(set) var values: [Int] = []
    func add(_ value: Int) { values.append(value) }
}
