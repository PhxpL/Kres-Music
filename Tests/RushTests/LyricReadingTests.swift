import Foundation
import Testing
@testable import RushCore

@Suite("Reading and translating lyrics")
struct LyricReadingTests {
    @Test("Korean is written the way it is said", arguments: [
        ("사랑해 너를", "saranghae neoreul"), ("같이 걷던 그 길", "gachi geotdeon geu gil"),
        ("괜찮아 울지 마", "gwaenchana ulji ma"), ("좋은 날이 올 거야", "joeun nari ol geoya"),
        ("좋다", "jota"), ("못해", "motae"), ("한국말", "hangungmal"), ("설날", "seollal"), ("신라", "silla"),
        ("없어", "eopseo"), ("읽어", "ilgeo"), ("입니다", "imnida"), ("독립", "dongnip"), ("영원히", "yeongwonhi"),
        ("있잖아 baby", "itjana baby"), ("싫어", "sireo"), ("축하해", "chukahae"), ("많다", "manta"), ("꽃이", "kkochi")
    ])
    func korean(text: String, latin: String) {
        #expect(LyricReading.readings(of: [text]) == [latin])
    }

    @Test("Japanese particles and small tsu are put right")
    func japaneseFixes() {
        func said(_ words: [(String, String?)]) -> String? {
            LyricReading.japanese(words.map { LyricReading.Word(text: $0.0, latin: $0.1) })
        }
        #expect(said([("明日", "asu"), ("へ", "he"), ("走っ", "hashi~tsu"), ("て", "te"), ("いく", "iku")]) == "asu e hashitte iku")
        #expect(said([("今日", "kyou"), ("は", "ha"), ("空", "sora"), ("を", "wo")]) == "kyou wa sora o")
        #expect(said([("ありがとう", "arigatou"), ("、", nil), ("また", "mata"), ("ね", "ne")]) == "arigatou, mata ne")
        #expect(said([("待っ", "ma~tsu"), ("ちゃう", "chau")]) == "matchau")
        #expect(said([("あっ", "a~tsu")]) == "a")
        #expect(said([("ラーメン", "rāmen"), ("こんな", "kon'na")]) == "raamen konna")
        #expect(said([("こんにちは", "kon'nichiha")]) == "konnichiwa")
        #expect(said([("「", nil), ("好き", "suki"), ("」", nil), ("と", "to")]) == "“suki” to")
    }

    @Test("Songs in Latin or Thai letters get no reading")
    func noReading() {
        #expect(LyricReading.readings(of: ["Hello there", "สวัสดี", "", "♪"]) == nil)
        #expect(!LyricReading.canRead(["Hello there", "สวัสดี"]))
        #expect(LyricReading.readings(of: ["Hello", "사랑"]) == [nil, "sarang"])
    }

    @Test("Chinese characters are Japanese in a song that has kana")
    func script() {
        #expect(LyricScript.of("東京", songHasKana: true) == .japanese)
        #expect(LyricScript.of("東京", songHasKana: false) == .chinese)
        #expect(LyricScript.of("Oh 사랑 baby", songHasKana: false) == .korean)
        #expect(LyricScript.of("♪ 12 !", songHasKana: false) == nil)
    }

    @Test("A translation is kept for the same words and language only, and the oldest go first")
    func store() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lyrics-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LyricTranslationStore(folder: folder, limit: 2)
        await store.save(["หนึ่ง", nil], of: ["one", ""], into: "th")
        #expect(await store.translation(of: ["one", ""], into: "th") == ["หนึ่ง", nil])
        #expect(await store.translation(of: ["one", ""], into: "ja") == nil)
        #expect(await store.translation(of: ["two", ""], into: "th") == nil)
        for word in ["two", "three"] {
            try await Task.sleep(for: .milliseconds(20))
            await store.save([word], of: [word], into: "th")
        }
        #expect(await store.translation(of: ["one", ""], into: "th") == nil)
        #expect(await store.translation(of: ["three"], into: "th") == ["three"])
    }

    #if canImport(Darwin)
    @Test("Apple's dictionary reads whole Japanese and Chinese words")
    func dictionary() {
        #expect(LyricReading.readings(of: ["君の名前を呼ぶ", "明日へ走っていく", "東京"]) == ["kimi no namae o yobu", "asu e hashitte iku", "toukyou"])
        #expect(LyricReading.readings(of: ["「好き」と言った", "Loveを歌う", "待って"]) == ["“suki” to itta", "Love o utau", "matte"])
        #expect(LyricReading.readings(of: ["我喜欢你"]) == ["wǒ xǐhuān nǐ"])
    }

    @Test("A song in two languages is sorted into both, and only the foreign one needs translating")
    func parts() {
        let parts = LyricLanguage.parts(of: ["사랑해 너를", "같이 걷던 그 길", "", "I keep your light on in the window"])
        #expect(parts == [.init(language: "ko", lines: [0, 1]), .init(language: "en", lines: [3])])
        #expect(LyricLanguage.isSame("en", as: "en-US"))
        #expect(LyricLanguage.isSame("pt", as: "pt-BR"))
        #expect(!LyricLanguage.isSame("zh-Hans", as: "zh-Hant"))
        #expect(!LyricLanguage.isSame("ko", as: "th"))
    }
    #endif
}
