import Foundation
import Testing
@testable import RushCore

@Suite("Search ranking")
struct SearchRankingTests {

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static func song(_ id: String, _ title: String, by artist: String = "Mira Vale") -> Track {
        Track(id: id, title: title, artists: [ArtistRef(id: nil, name: artist)])
    }
    private static func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86400) }

    private static let index = SongIndex(
        songs: [song("a", "Night Bus"), song("b", "Midnight Rain"), song("c", "Night Drive"),
                song("d", "Café del Mar"), song("e", "คิดถึงเธอ", by: "Bodyslam")],
        plays: [("c", ago(1)), ("c", ago(2)), ("a", ago(90))],
        now: now
    )

    private func ids(_ query: String) -> [String] { Self.index.matches(query).map(\.id) }

    @Test("Titles that start as typed come first, most played at the top")
    func testOrder() {
        #expect(ids("night") == ["c", "a", "b"])
    }

    @Test("Accents, artists, several words and Thai without spaces are found", arguments: [
        ("cafe", "d"), ("body", "e"), ("bus mira", "a"), ("ถึง", "e")
    ])
    func testFinds(query: String, id: String) {
        #expect(ids(query).first == id)
    }

    @Test("One slip is forgiven in a longer word", arguments: ["nihgt bus", "nigt bus", "nighr bus", "niight bus"])
    func testTypo(query: String) {
        #expect(ids(query) == ["a"])
    }

    @Test("Short or far-off words are not guessed", arguments: ["bsu", "naght bos", "zzzz", "n"])
    func testNoGuess(query: String) {
        #expect(ids(query).isEmpty)
    }

    @Test("A song you play moves up, but not past an exact first title")
    func testReorder() {
        let online = [Self.song("1", "Sunrise"), Self.song("2", "Other"), Self.song("3", "Sunrise (Live)")]
        let scores = ["3": 8.0]
        #expect(SearchRanking.reordered(online, for: "sunrise", scores: scores).map(\.id) == ["1", "3", "2"])
        #expect(SearchRanking.reordered(online, for: "sun", scores: scores).map(\.id) == ["3", "1", "2"])
        #expect(SearchRanking.reordered(online, for: "sun", scores: [:]).map(\.id) == ["1", "2", "3"])
    }

    @Test("The top result is the song named as typed, yours first")
    func testTopResult() {
        let other = Self.song("1", "Drive Me Crazy", by: "Espresso")
        let online = Self.song("2", "Espresso (Remastered)")
        let mine = Self.song("3", "Espresso")
        func top(_ mine: [Track], _ found: [Track]) -> String? {
            SearchRanking.topResult(for: "espresso ", mine: mine, online: found)?.id
        }
        #expect(top([mine], [other, online]) == "3")
        #expect(top([], [other, online]) == "2")
        #expect(top([other], [other]) == "1")
        #expect(top([], []) == nil)
    }

    @Test("Your own searches lead, without repeats")
    func testSuggestions() {
        let uses = ["night bus": [Self.ago(1)], "Night Drive": [Self.ago(1), Self.ago(2)], "rain": [Self.ago(1)]]
        let found = SearchRanking.suggestions(
            for: "ni", uses: uses, online: ["NIGHT BUS", "nina", "nirvana", "nine"], now: Self.now
        )
        #expect(found == ["Night Drive", "night bus", "nina", "nirvana"])
    }
}
