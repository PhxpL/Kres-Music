import Foundation
import Testing
@testable import RushCore

@Suite("Spotify import")
struct SpotifyImportTests {
    private static let id = "37i9dQZF1DXcBWIGoYBM5M"

    @Test("Playlist and album links are read", arguments: [
        ("https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M?si=abc", SpotifyLink.Kind.playlist),
        ("https://open.spotify.com/intl-th/album/37i9dQZF1DXcBWIGoYBM5M", .album),
        ("open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M", .playlist),
        (" spotify:playlist:37i9dQZF1DXcBWIGoYBM5M ", .playlist)
    ])
    func testLinks(text: String, kind: SpotifyLink.Kind) {
        #expect(SpotifyLink(text)?.kind == kind)
        #expect(SpotifyLink(text)?.id == Self.id)
    }

    @Test("Anything else is refused", arguments: [
        "", "https://open.spotify.com/track/37i9dQZF1DXcBWIGoYBM5M", "https://open.spotify.com/playlist/short",
        "https://evil.example/playlist/37i9dQZF1DXcBWIGoYBM5M", "https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYB/5M"
    ])
    func testRefused(text: String) {
        #expect(SpotifyLink(text) == nil)
    }

    @Test("One field takes links from either service")
    func testEitherService() {
        #expect(ImportLink("https://open.spotify.com/album/\(Self.id)")?.service == .spotify)
        #expect(ImportLink("https://music.apple.com/us/album/x/1499378108")?.service == .appleMusic)
        #expect(ImportLink("https://example.com") == nil)
    }

    private func embed(_ tracks: String) -> String {
        """
        <html><script id="__NEXT_DATA__" type="application/json">{"props":{"pageProps":{"state":{"data":{"entity":\
        {"type":"playlist","name":"Hits","title":"Hits","subtitle":"Spotify","trackList":[\(tracks)]}}}}}}</script></html>
        """
    }

    private func catalog(embed: String, page: String = "", status: Int = 200) -> SpotifyCatalog {
        SpotifyCatalog { url in
            let isEmbed = url.path().hasPrefix("/embed/")
            return (Data((isEmbed ? embed : page).utf8),
                    HTTPURLResponse(url: url, statusCode: isEmbed ? status : 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    private let two = """
    {"title":"One","subtitle":"Ashe,\\u00a0Finneas","isExplicit":true,"duration":198840},{"title":"Two","subtitle":"Adele","duration":0}
    """

    @Test("Songs keep their order, artists, length and explicit flag, and unlisted ones are counted")
    func testPlaylist() async throws {
        let page = #"<meta name="music:song_count" content="150"/>"#
        let list = try await catalog(embed: embed(two), page: page).album(for: #require(SpotifyLink("spotify:playlist:\(Self.id)")))
        #expect(list.title == "Hits")
        #expect(list.artist == "Spotify")
        #expect(list.tracks == [
            ImportedTrack(title: "One", artist: "Ashe, Finneas", album: "", durationSeconds: 198.84, isExplicit: true),
            ImportedTrack(title: "Two", artist: "Adele", album: "", durationSeconds: nil, isExplicit: false)
        ])
        #expect(list.missingTrackCount == 148)
    }

    @Test("Album songs carry the album's name")
    func testAlbum() async throws {
        let album = try await catalog(embed: embed(two)).album(for: #require(SpotifyLink("spotify:album:\(Self.id)")))
        #expect(album.tracks.map(\.album) == ["Hits", "Hits"])
        #expect(album.missingTrackCount == 0)
    }

    @Test("A private or missing playlist, an empty one and a changed page are different errors")
    func testErrors() async throws {
        let link = try #require(SpotifyLink("spotify:playlist:\(Self.id)"))
        let missing = #"<script id="__NEXT_DATA__" type="application/json">{"props":{"pageProps":{"status":404}}}</script>"#
        await #expect(throws: SpotifyImportError.notFound) { try await catalog(embed: missing).album(for: link) }
        await #expect(throws: SpotifyImportError.noSongs) { try await catalog(embed: embed("")).album(for: link) }
        await #expect(throws: SpotifyImportError.unreadablePage) { try await catalog(embed: "<html>").album(for: link) }
        await #expect(throws: SpotifyImportError.requestFailed(429)) { try await catalog(embed: "", status: 429).album(for: link) }
    }
}
