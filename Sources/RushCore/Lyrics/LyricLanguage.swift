import Foundation
import NaturalLanguage

/// The writing a line of lyrics is in, which says how to read it and what to translate it from.
enum LyricScript: Hashable, Sendable {
    case korean, japanese, chinese, thai, other

    /// Chinese characters alone could be either language, so the rest of the song decides. A Korean line
    /// with an English word in it is still a Korean line.
    static func of(_ text: String, songHasKana: Bool) -> LyricScript? {
        var hasHan = false, hasThai = false, hasLetters = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0xAC00...0xD7A3, 0x1100...0x11FF, 0x3130...0x318F: return .korean
            case 0x3041...0x3096, 0x30A1...0x30FA, 0xFF66...0xFF9D: return .japanese
            case 0x3400...0x9FFF, 0xF900...0xFAFF, 0x20000...0x3FFFF: hasHan = true
            case 0x0E01...0x0E5B: hasThai = true
            default: hasLetters = hasLetters || scalar.properties.isAlphabetic
            }
        }
        if hasHan { return songHasKana ? .japanese : .chinese }
        if hasThai { return .thai }
        return hasLetters ? .other : nil
    }

    static func hasKana(_ lines: [String]) -> Bool {
        lines.contains { of($0, songHasKana: false) == .japanese }
    }
}

public enum LyricLanguage {
    /// One language of a song, and the lines that are in it.
    public struct Part: Sendable, Equatable {
        public let language: String
        public let lines: [Int]
    }

    /// Sorts the lines by language, the language with the most lines first. Lines without words are left out.
    public static func parts(of lines: [String]) -> [Part] {
        let hasKana = LyricScript.hasKana(lines)
        var scripts: [LyricScript: [Int]] = [:]
        for (index, line) in lines.enumerated() {
            if let script = LyricScript.of(line, songHasKana: hasKana) { scripts[script, default: []].append(index) }
        }
        return scripts.compactMap { script, indices in
            language(of: script, text: indices.map { lines[$0] }.joined(separator: "\n")).map { Part(language: $0, lines: indices) }
        }
        .sorted { ($0.lines.count, $1.lines[0]) > ($1.lines.count, $0.lines[0]) }
    }

    /// Whether somebody who reads `target` needs no translation of `language`.
    public static func isSame(_ language: String, as target: String) -> Bool {
        let a = Locale.Language(identifier: language), b = Locale.Language(identifier: target)
        guard a.languageCode == b.languageCode else { return false }
        return a.languageCode?.identifier != "zh" || a.script == b.script
    }

    private static func language(of script: LyricScript, text: String) -> String? {
        switch script {
        case .korean: return "ko"
        case .japanese: return "ja"
        case .thai: return "th"
        case .chinese:
            let recognizer = NLLanguageRecognizer()
            recognizer.languageConstraints = [.simplifiedChinese, .traditionalChinese]
            recognizer.processString(text)
            return recognizer.dominantLanguage == .traditionalChinese ? "zh-Hant" : "zh-Hans"
        case .other:
            return NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
        }
    }
}
