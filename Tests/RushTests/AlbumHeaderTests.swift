import Foundation
import Testing
@testable import RushCore

struct AlbumHeaderTests {
    private func page(_ header: [String: Any]) -> [String: Any] {
        ["contents": ["musicResponsiveHeaderRenderer": header]]
    }

    @Test func albumSubtitleNamesTheArtist() {
        let detail = InnerTubeParser.parsePlaylistDetail(id: "MPREb_abc", json: page([
            "title": ["runs": [["text": "In Rainbows"]]],
            "straplineTextOne": ["runs": [["text": "Radiohead"]]],
            "subtitle": ["runs": [["text": "Album"], ["text": " • "], ["text": "2007"]]]
        ]))
        #expect(detail.subtitle == "Radiohead • Album • 2007")
    }

    @Test func playlistSubtitleIsLeftAlone() {
        let detail = InnerTubeParser.parsePlaylistDetail(id: "VLPLabc", json: page([
            "title": ["runs": [["text": "Mix"]]],
            "straplineTextOne": ["runs": [["text": "Someone"]]],
            "subtitle": ["runs": [["text": "Playlist"]]]
        ]))
        #expect(detail.subtitle == "Playlist")
    }
}
