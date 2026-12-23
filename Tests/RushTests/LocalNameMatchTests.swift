import Testing
@testable import RushCore

@Suite("Songs whose names an English search rewrites")
struct LocalNameMatchTests {
    private func album(_ title: String, _ artist: String) -> ImportedAlbum {
        ImportedAlbum(title: "P", artist: "C", tracks: [
            ImportedTrack(title: title, artist: artist, album: "Al", durationSeconds: 285, isExplicit: false)
        ])
    }

    private func song(_ id: String, _ title: String, _ artist: String) -> Track {
        Track(id: id, title: title, artists: [ArtistRef(name: artist)], durationSeconds: 285)
    }

    @Test("A sure match in the song's own language is taken", arguments: [
        ("白い恋人達", "桑田佳祐", "ja"),
        ("봄날", "방탄소년단", "ko")
    ])
    func testOwnLanguage(title: String, artist: String, language: String) async throws {
        let english = song("v", "\(title) - Romanised", "Romanised Name")
        let own = song("v", title, artist)
        let matcher = AlbumMatcher(search: { _ in [english] }, localSearch: { _, asked in asked == language ? [own] : [] })
        let imports = try await matcher.match(album(title, artist))
        #expect(imports.first?.match == .matched(own))
    }

    @Test("A name in Latin letters, or a song already matched, is not searched again", arguments: [
        ("Song", "Artist"),
        ("夜に駆ける", "YOASOBI")
    ])
    func testNoSecondLanguage(title: String, artist: String) async throws {
        let found = song("v", title, artist)
        let matcher = AlbumMatcher(search: { _ in [found] }, localSearch: { _, _ in
            Issue.record("searched again")
            return []
        })
        let imports = try await matcher.match(album(title, artist))
        #expect(imports.first?.match == .matched(found))
    }
}
