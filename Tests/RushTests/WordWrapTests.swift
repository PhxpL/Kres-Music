import Testing
@testable import RushCore

@Suite("Wrapping of word-timed lyrics")
struct WordWrapTests {
    private func groups(_ parts: [(String, Bool)]) -> [String] {
        LyricLine(id: 0, startMs: 0, endMs: 1000, text: parts.map(\.0).joined(), syllables: parts.enumerated().map {
            LyricSyllable(id: $0.offset, text: $0.element.0, startMs: 0, endMs: 10, trailingSpace: $0.element.1)
        }).wordGroups.map { $0.map(\.text).joined() }
    }

    @Test("Syllables of a word stay together")
    func testLatin() {
        #expect(groups([("hel", false), ("lo", true), ("there", false)]) == ["hello", "there"])
    }

    @Test("Scripts written without spaces can wrap, and closing marks stay with their word")
    func testNoSpaces() {
        #expect(groups([("春", false), ("天", false), ("来", false), ("，", false), ("了", false)]) == ["春", "天", "来，", "了"])
        #expect(groups([("สวัส", false), ("ดี", false)]) == ["สวัส", "ดี"])
        #expect(groups([("さ", false), ("く", false), ("love", false)]) == ["さ", "く", "love"])
    }
}
