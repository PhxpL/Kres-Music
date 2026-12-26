import Foundation
import Testing
@testable import RushCore

@Suite("Large artwork")
struct LargeArtworkTests {
    private func names(_ text: String) -> [String] {
        ArtworkURLHelper.largeCandidates(for: URL(string: text)!).map(\.absoluteString)
    }

    @Test("A video preview is tried at full size first, then smaller, then as given")
    func testVideo() {
        let given = "https://i.ytimg.com/vi/abc123/sddefault.jpg?sqp=-oaymw&rs=AMz"
        #expect(names(given) == [
            "https://i.ytimg.com/vi/abc123/maxresdefault.jpg",
            "https://i.ytimg.com/vi/abc123/hq720.jpg",
            given
        ])
    }

    @Test("Covers from every Google picture host can be asked for larger", arguments: [
        "https://lh3.googleusercontent.com/x",
        "https://yt3.googleusercontent.com/x",
        "https://yt3.ggpht.com/x"
    ])
    func testGoogleHosts(base: String) {
        let small = URL(string: base + "=w120-h120-l90-rj")
        #expect(ArtworkURLHelper.upgrade(small, size: 1200)?.absoluteString == base + "=w1200-h1200-l90-rj")
    }

    @Test("Any other picture is only fetched as given", arguments: [
        "https://lh3.googleusercontent.com/x=w1200-h1200-l90-rj",
        "https://i.ytimg.com/an_webp/abc123/mqdefault_6s.webp",
        "https://example.com/vi/abc123/sddefault.jpg"
    ])
    func testOther(text: String) {
        #expect(names(text) == [text])
    }
}
