import Foundation
import Testing
@testable import RushCore

@Suite("HangulReading pure romanization")
struct HangulReadingTests {
    @Test("Empty string and non-Korean text pass through unchanged", arguments: [
        ("", ""),
        ("Hello, world! 123", "Hello, world! 123"),
        ("   \n\t", "   \n\t"),
        ("♪ ♬", "♪ ♬"),
        ("東京", "東京"),
        ("สวัสดี", "สวัสดี")
    ])
    func passthrough(input: String, expected: String) {
        #expect(HangulReading.latin(input) == expected)
    }

    @Test("Mixed Korean and ASCII preserves non-Korean characters and boundaries")
    func mixedText() {
        #expect(HangulReading.latin("사랑해, baby!") == "saranghae, baby!")
        #expect(HangulReading.latin("Oh 괜찮아 2026") == "Oh gwaenchana 2026")
        #expect(HangulReading.latin("좋 아") == "jo a")
        #expect(HangulReading.latin("사랑 해") == "sarang hae")
    }

    @Test("Single syllables and trailing finals close properly", arguments: [
        ("가", "ga"),
        ("아", "a"),
        ("각", "gak"),
        ("안", "an"),
        ("갇", "gat"),
        ("갈", "gal"),
        ("감", "gam"),
        ("갑", "gap"),
        ("강", "gang"),
        ("좋", "jo")
    ])
    func singleSyllables(text: String, expected: String) {
        #expect(HangulReading.latin(text) == expected)
    }

    @Test("Liaison moves final consonants to a following silent onset", arguments: [
        ("사랑해", "saranghae"),
        ("없어", "eopseo"),
        ("읽어", "ilgeo"),
        ("꽃이", "kkochi"),
        ("앉아", "anja"),
        ("넓어", "neolbeo"),
        ("값이", "gapsi"),
        ("삶이", "salmi"),
        ("흙을", "heulgeul")
    ])
    func liaison(text: String, expected: String) {
        #expect(HangulReading.latin(text) == expected)
    }

    @Test("Palatalization handles ㄷ, ㅌ, and ㄾ before 이", arguments: [
        ("굳이", "guji"),
        ("같이", "gachi"),
        ("훑이", "hulchi")
    ])
    func palatalization(text: String, expected: String) {
        #expect(HangulReading.latin(text) == expected)
    }

    @Test("Aspiration handles finals containing ㅎ and following ㅎ", arguments: [
        ("좋다", "jota"),
        ("좋고", "joko"),
        ("많다", "manta"),
        ("좋소", "josso"),
        ("놓자", "nocha"),
        ("놓는", "nonneun"),
        ("놓히", "nohi"),
        ("좋아", "joa"),
        ("싫어", "sireo"),
        ("축하해", "chukahae"),
        ("입학", "ipak"),
        ("못해", "motae"),
        ("잊혀", "ichyeo"),
        ("닫히", "dachi"),
        ("영원히", "yeongwonhi")
    ])
    func aspiration(text: String, expected: String) {
        #expect(HangulReading.latin(text) == expected)
    }

    @Test("Nasalization and lateralization assimilate batchim across syllables", arguments: [
        ("한국말", "hangungmal"),
        ("국물", "gungmul"),
        ("있는", "inneun"),
        ("꽃말", "kkonmal"),
        ("입니다", "imnida"),
        ("설날", "seollal"),
        ("신라", "silla"),
        ("관리", "gwalli"),
        ("독립", "dongnip"),
        ("협력", "hyeomnyeok")
    ])
    func assimilation(text: String, expected: String) {
        #expect(HangulReading.latin(text) == expected)
    }

    @Test("Decomposed NFD Hangul Jamo is normalized before romanizing")
    func decomposedHangul() {
        let decomposed = "사랑해".decomposedStringWithCanonicalMapping
        #expect(HangulReading.latin(decomposed) == "saranghae")
    }
}
