import Foundation
@testable import RushCore
import Testing

@Suite("Background vocals display & LRC extraction")
struct BackgroundVocalTests {
    @Test("Extracts trailing Thai and English background vocals without parentheses")
    func extractsTrailingBackground() {
        let thai = LRCParser.parse("[00:10.00]ได้มั้ยยย (ได้ม้ายย--)")
        #expect(thai.count == 1)
        #expect(thai[0].text == "ได้มั้ยยย")
        #expect(thai[0].displayBackgroundText == "ได้ม้ายย--")
        #expect(!thai[0].isBackgroundOnly)

        let eng = LRCParser.parse("[00:12.00]Can you stay （stay with me）")
        #expect(eng.count == 1)
        #expect(eng[0].text == "Can you stay")
        #expect(eng[0].displayBackgroundText == "stay with me")
    }

    @Test("Standalone parenthetical line becomes a background-only line keeping its timestamp")
    func extractsStandaloneBackgroundLine() {
        let lines = LRCParser.parse("[00:10.00]ได้มั้ยยย\n[00:12.50](ได้ม้ายย--)\n[00:15.00]บอกกันสักคำ")
        #expect(lines.count == 3)
        #expect(lines[1].startMs == 12_500)
        #expect(lines[1].text.isEmpty)
        #expect(lines[1].displayBackgroundText == "ได้ม้ายย--")
        #expect(lines[1].isBackgroundOnly)
    }

    @Test("Word-synced ELRC separates trailing background syllables cleanly")
    func extractsFromEnhancedLRC() {
        let elrc = "[00:10.00]<00:10.00>Stay <00:10.50>here <00:11.00>(oh <00:11.40>yeah)"
        let lines = LRCParser.parse(elrc)
        #expect(lines.count == 1)
        #expect(lines[0].text == "Stay here")
        #expect(lines[0].displayBackgroundText == "oh yeah")
        #expect(lines[0].syllables.map(\.text) == ["Stay", "here"])
    }

    @Test("Ignores non-vocal markers like (x2), (Intro), (Guitar Solo), and (feat. Artist)")
    func ignoresNonVocalMarkers() {
        for raw in [
            "[00:01.00](Intro)",
            "[00:02.00](Guitar Solo)",
            "[00:03.00]Chorus line (x2)",
            "[00:04.00]Track title (feat. Someone)",
            "[00:05.00]Keep going (2x)"
        ] {
            let line = LRCParser.parse(raw).first
            #expect(line?.backgroundText == nil)
        }
    }

    @Test("TTML keeps raw backgroundText for parser compatibility while display strips outer parens")
    func ttmlDisplayStripsOuterParens() throws {
        let ttml = """
        <tt xmlns:ttm="http://www.w3.org/ns/ttml#metadata"><body><div>\
        <p begin="1s" end="5s"><span begin="1s" end="2s">Hello</span> \
        <span ttm:role="x-bg">(oh yeah baby)</span></p>\
        </div></body></tt>
        """
        let line = try #require(TTMLParser.parse(ttml).first)
        #expect(line.backgroundText == "(oh yeah baby)")
        #expect(line.displayBackgroundText == "oh yeah baby")
    }

    @Test("Plain text lyrics also extract trailing background vocals")
    func extractsFromPlainText() {
        let lines = LRCParser.parsePlain("ได้มั้ยยย (ได้ม้ายย--)\nเธอ (และฉัน) เดินไปด้วยกัน")
        #expect(lines[0].text == "ได้มั้ยยย")
        #expect(lines[0].displayBackgroundText == "ได้ม้ายย--")
        // Mid-sentence parentheses are left untouched so sentences aren't broken.
        #expect(lines[1].text == "เธอ (และฉัน) เดินไปด้วยกัน")
        #expect(lines[1].backgroundText == nil)
    }

    @Test("Karaoke duet rotation and scoring ignore background-only lines")
    func karaokeSkipsBackgroundOnly() {
        let lines = [
            LyricLine(id: 0, startMs: 0, endMs: 2000, text: "Line 1"),
            LyricLine(id: 1, startMs: 2000, endMs: 3000, text: "", backgroundText: "oh yeah"),
            LyricLine(id: 2, startMs: 3000, endMs: 5000, text: "Line 2"),
            LyricLine(id: 3, startMs: 5000, endMs: 7000, text: "Line 3")
        ]
        #expect(DuetParts.singers(for: lines) == [0, 0, 0, 1])

        var score = SingingScore()
        score.hear(note: nil, at: 2.1, line: lines[1], index: 1, singer: 0)
        score.hear(note: nil, at: 2.5, line: lines[1], index: 1, singer: 0)
        score.finishLine()
        #expect(score.lines.isEmpty)
    }
}
