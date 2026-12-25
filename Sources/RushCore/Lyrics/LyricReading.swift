import Foundation

/// How a line is said, in Latin letters, for songs in Japanese, Korean and Chinese. Everything happens in the app.
public enum LyricReading {
    /// One entry per line, `nil` where Latin letters would not help. `nil` for a song that needs none.
    public static func readings(of lines: [String]) -> [String?]? {
        let hasKana = LyricScript.hasKana(lines)
        let readings = lines.map { line -> String? in
            switch LyricScript.of(line, songHasKana: hasKana) {
            case .korean: tidy(HangulReading.latin(line))
            case .japanese: japanese(words(in: line, language: "ja"))
            case .chinese: joined(words(in: line, language: "zh-Hans"))
            default: nil
            }
        }
        return readings.contains { $0 != nil } ? readings : nil
    }

    public static func canRead(_ lines: [String]) -> Bool {
        lines.contains { line in
            switch LyricScript.of(line, songHasKana: false) {
            case .korean, .japanese, .chinese: true
            default: false
            }
        }
    }

    struct Word: Equatable {
        let text: String
        /// `nil` for spaces, punctuation and what is in Latin letters already.
        let latin: String?
    }

    /// Particles are written with one letter and said as another.
    private static let japaneseParticles = ["は": "wa", "へ": "e", "を": "o", "こんにちは": "konnichiwa", "こんばんは": "konbanwa"]

    static func japanese(_ words: [Word]) -> String? {
        var fixed: [Word] = []
        for word in words {
            var latin = word.latin
            if let particle = japaneseParticles[word.text] { latin = particle }
            // A small っ at the end of a word doubles the consonant that follows: hashi~tsu + te is "hashitte".
            if let last = fixed.last, let before = last.latin, before.hasSuffix("~tsu") {
                let stem = String(before.dropLast(4))
                fixed.removeLast()
                if let first = latin?.first, !"aiueon".contains(first) {
                    let doubled = latin?.hasPrefix("ch") == true ? "t" : String(first)
                    fixed.append(Word(text: last.text + word.text, latin: stem + doubled + (latin ?? "")))
                    continue
                }
                fixed.append(Word(text: last.text, latin: stem))
            }
            fixed.append(Word(text: word.text, latin: latin))
        }
        if let last = fixed.last, let latin = last.latin, latin.hasSuffix("~tsu") {
            fixed[fixed.count - 1] = Word(text: last.text, latin: String(latin.dropLast(4)))
        }
        return joined(fixed.map { Word(text: $0.text, latin: $0.latin.map(plain)) })
    }

    /// Long vowels are spelled out everywhere, as in "toukyou", and こんな is "konna" and not "kon'na".
    private static func plain(_ latin: String) -> String {
        [("~", ""), ("n'n", "nn"), ("ā", "aa"), ("ī", "ii"), ("ū", "uu"), ("ē", "ee"), ("ō", "oo")]
            .reduce(latin) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    static func joined(_ words: [Word]) -> String? {
        tidy(words.map { word in word.latin.map { " \($0) " } ?? word.text }.joined())
    }

    private static let punctuation: [Character: String] = [
        "、": ", ", "，": ", ", "。": ". ", "！": "! ", "？": "? ", "：": ": ", "；": "; ", "…": "… ", "　": " ", "・": " ",
        "（": " (", "）": ") ", "「": " “", "」": "” ", "『": " “", "』": "” ", "《": " “", "》": "” ", "～": "~", "〜": "~"
    ]

    /// One space between words, and none before a comma or after a bracket.
    private static func tidy(_ text: String) -> String? {
        let spaced = text.reduce(into: "") { $0 += punctuation[$1] ?? String($1) }
        var out = ""
        for word in spaced.split(whereSeparator: \.isWhitespace) {
            let joinsBefore = word.first.map { ",.!?:;…)”~".contains($0) } ?? false
            let joinsAfter = out.last.map { "(“".contains($0) } ?? true
            if !joinsBefore && !joinsAfter { out += " " }
            out += word
        }
        return out.isEmpty ? nil : out
    }

    #if canImport(Darwin)
    /// Apple's own dictionary, which knows that 今日 is said "kyou" where reading letter by letter would not.
    static func words(in line: String, language: String) -> [Word] {
        let text = line as NSString
        let tokenizer = CFStringTokenizerCreate(
            nil, text, CFRange(location: 0, length: text.length), kCFStringTokenizerUnitWordBoundary,
            Locale(identifier: language) as CFLocale
        )
        var words: [Word] = []
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            let word = text.substring(with: NSRange(location: range.location, length: range.length))
            let isForeign = word.unicodeScalars.contains { $0.value >= 0x3041 && $0.properties.isAlphabetic }
            let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String
            words.append(Word(text: word, latin: isForeign ? latin : nil))
        }
        return words
    }
    #endif
}
