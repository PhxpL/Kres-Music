import Foundation
import Testing
@testable import RushCore

@Suite("Universal Single-Track Link Resolver")
struct MusicLinkResolverTests {
    @Test("Parses YouTube, Apple Music, and Spotify single-track links and rejects unsafe or non-track inputs")
    func parsesTrackLinksStrictly() {
        #expect(MusicTrackLink("https://music.youtube.com/watch?v=dQw4w9WgXcQ&si=abc") == .youTube(videoId: "dQw4w9WgXcQ"))
        #expect(MusicTrackLink("https://youtu.be/dQw4w9WgXcQ?t=42") == .youTube(videoId: "dQw4w9WgXcQ"))
        #expect(MusicTrackLink("https://www.youtube.com/shorts/dQw4w9WgXcQ") == .youTube(videoId: "dQw4w9WgXcQ"))

        #expect(
            MusicTrackLink("https://music.apple.com/us/album/nevermind/1440783617?i=1440783625")
                == .appleMusic(storefront: "us", trackId: "1440783625")
        )
        #expect(
            MusicTrackLink("https://music.apple.com/jp/song/idol/1680892654")
                == .appleMusic(storefront: "jp", trackId: "1680892654")
        )

        #expect(
            MusicTrackLink("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT?si=123")
                == .spotify(trackId: "4cOdK2wGLETKBW3PvgPWqT")
        )
        #expect(
            MusicTrackLink("https://open.spotify.com/intl-th/track/4cOdK2wGLETKBW3PvgPWqT")
                == .spotify(trackId: "4cOdK2wGLETKBW3PvgPWqT")
        )
        #expect(MusicTrackLink("spotify:track:4cOdK2wGLETKBW3PvgPWqT") == .spotify(trackId: "4cOdK2wGLETKBW3PvgPWqT"))

        // Reject playlists/albums, invalid IDs, arbitrary hosts (SSRF), and control chars.
        #expect(MusicTrackLink("https://open.spotify.com/album/4cOdK2wGLETKBW3PvgPWqT") == nil)
        #expect(MusicTrackLink("https://music.apple.com/us/playlist/top-100/pl.12345") == nil)
        #expect(MusicTrackLink("https://evil.example.com/track/4cOdK2wGLETKBW3PvgPWqT") == nil)
        #expect(MusicTrackLink("https://youtu.be/short") == nil)
        #expect(MusicTrackLink("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT\n") == .spotify(trackId: "4cOdK2wGLETKBW3PvgPWqT"))
        #expect(MusicTrackLink("https://open.spotify.com/track/4cOdK2wGLETKB\u{0000}W3PvgPWqT") == nil)
    }

    @Test("Resolves Spotify embed track via TrackMatcher and caches repeated lookups")
    func resolvesSpotifyTrackAndCaches() async throws {
        final class Counter: @unchecked Sendable {
            var loads = 0
        }
        let counter = Counter()

        let html = """
        <html><head><script id="__NEXT_DATA__" type="application/json">
        {"props":{"pageProps":{"status":200,"state":{"data":{"entity":{
        "name":"Midnight City","subtitle":"M83","artists":[{"name":"M83"}],
        "album":{"name":"Hurry Up, We're Dreaming"},"duration":243000,"isExplicit":false
        }}}}}}
        </script></head></html>
        """
        let expected = Track(
            id: "dX3k_QDnzHE",
            title: "Midnight City",
            artists: [ArtistRef(name: "M83")],
            album: AlbumRef(name: "Hurry Up, We're Dreaming"),
            durationSeconds: 243
        )
        let other = Track(
            id: "other123456",
            title: "Midnight City (Live)",
            artists: [ArtistRef(name: "M83")],
            durationSeconds: 260
        )

        let resolver = MusicLinkResolver(
            load: { url in
                counter.loads += 1
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(html.utf8), resp)
            },
            lookupYouTube: { _ in nil },
            searchSongs: { _ in [other, expected] }
        )

        let link = try #require(MusicTrackLink("https://open.spotify.com/track/6GyFP1nfCDB8lbD2bG0Hq9"))
        let first = try await resolver.resolve(link)
        #expect(first.isExactMatch)
        #expect(first.tracks.first?.id == "dX3k_QDnzHE")
        #expect(first.sourceTitle == "Midnight City")
        #expect(first.sourceArtist == "M83")

        let second = try await resolver.resolve(link)
        #expect(second == first)
        #expect(counter.loads == 1)
    }

    @Test("Resolves Apple Music song link and rejects oversized metadata responses")
    func resolvesAppleTrackAndRejectsOversizedPayload() async throws {
        let lookupJSON = """
        {
          "resultCount": 1,
          "results": [{
            "wrapperType": "track",
            "trackName": "Clair de Lune",
            "artistName": "Flight Facilities",
            "collectionName": "Down to Earth",
            "trackTimeMillis": 343000,
            "trackExplicitness": "notExplicit"
          }]
        }
        """
        let match = Track(
            id: "JrlfFTS9k94",
            title: "Clair de Lune",
            artists: [ArtistRef(name: "Flight Facilities")],
            album: AlbumRef(name: "Down to Earth"),
            durationSeconds: 343
        )

        let resolver = MusicLinkResolver(
            load: { url in
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(lookupJSON.utf8), resp)
            },
            lookupYouTube: { _ in nil },
            searchSongs: { _ in [match] }
        )

        let link = try #require(MusicTrackLink("https://music.apple.com/us/album/down-to-earth/929001?i=929010"))
        let resolved = try await resolver.resolve(link)
        #expect(resolved.isExactMatch)
        #expect(resolved.tracks.first?.id == "JrlfFTS9k94")

        let oversizedResolver = MusicLinkResolver(
            load: { url in
                let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(repeating: 0x41, count: 2 * 1024 * 1024 + 1), resp)
            },
            lookupYouTube: { _ in nil },
            searchSongs: { _ in [] }
        )
        await #expect(throws: MusicLinkResolverError.self) {
            try await oversizedResolver.resolve(link)
        }
    }
}
