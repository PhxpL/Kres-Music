/// How Korean is said, in Latin letters (Revised Romanization). Converting letter by letter gives
/// "salanghae" for 사랑해; here a final consonant moves to, or changes with, the syllable after it: "saranghae".
enum HangulReading {
    private static let onsets = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
    private static let vowels = [
        "a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"
    ]

    private enum Onset {
        static let g = 0, n = 2, d = 3, r = 5, m = 6, s = 9, silent = 11, j = 12, h = 18
    }

    private static let vowelI = 20

    /// A final consonant: how it closes a syllable, what stays, and what moves when a vowel follows.
    private struct Final {
        let closed: String
        let stays: String
        let moves: String
        /// ㅎ, ㄶ and ㅀ make the consonant after them breathy.
        var hasH = false

        init(_ closed: String, _ stays: String, _ moves: String, hasH: Bool = false) {
            self.closed = closed
            self.stays = stays
            self.moves = moves
            self.hasH = hasH
        }
    }

    private static let finals: [Final] = [
        Final("", "", ""), Final("k", "", "g"), Final("k", "", "kk"), Final("k", "k", "s"), // - ㄱ ㄲ ㄳ
        Final("n", "", "n"), Final("n", "n", "j"), Final("n", "", "n", hasH: true), Final("t", "", "d"), // ㄴ ㄵ ㄶ ㄷ
        Final("l", "", "r"), Final("k", "l", "g"), Final("m", "l", "m"), Final("l", "l", "b"), // ㄹ ㄺ ㄻ ㄼ
        Final("l", "l", "s"), Final("l", "l", "t"), Final("p", "l", "p"), Final("l", "", "r", hasH: true), // ㄽ ㄾ ㄿ ㅀ
        Final("m", "", "m"), Final("p", "", "b"), Final("p", "p", "s"), Final("t", "", "s"), // ㅁ ㅂ ㅄ ㅅ
        Final("t", "", "ss"), Final("ng", "ng", ""), Final("t", "", "j"), Final("t", "", "ch"), // ㅆ ㅇ ㅈ ㅊ
        Final("k", "", "k"), Final("t", "", "t"), Final("p", "", "p"), Final("", "", "", hasH: true) // ㅋ ㅌ ㅍ ㅎ
    ]

    private struct Syllable {
        let onset: Int
        let vowel: Int
        let final: Int

        init?(_ scalar: Unicode.Scalar) {
            guard (0xAC00...0xD7A3).contains(scalar.value) else { return nil }
            let index = Int(scalar.value) - 0xAC00
            onset = index / 588
            vowel = index % 588 / 28
            final = index % 28
        }
    }

    /// Anything that is not Korean is kept as it is.
    static func latin(_ text: String) -> String {
        let scalars = Array(text.precomposedStringWithCanonicalMapping.unicodeScalars)
        let syllables = scalars.map(Syllable.init)
        var out = ""
        var nextOnset: String?
        for index in scalars.indices {
            guard let syllable = syllables[index] else {
                out.unicodeScalars.append(scalars[index])
                continue
            }
            out += nextOnset ?? onsets[syllable.onset]
            out += vowels[syllable.vowel]
            nextOnset = nil
            let final = finals[syllable.final]
            if index + 1 < syllables.count, let next = syllables[index + 1] {
                let joined = join(syllable.final, final, next)
                out += joined.end
                nextOnset = joined.start
            } else {
                out += final.closed
            }
        }
        return out
    }

    private static func join(_ index: Int, _ final: Final, _ next: Syllable) -> (end: String, start: String) {
        let onset = onsets[next.onset]
        guard index != 0 else { return ("", onset) }
        if next.onset == Onset.silent {
            return joinSilentOnset(index: index, final: final, nextVowel: next.vowel)
        }
        if final.hasH, let aspirated = joinFinalH(final: final, nextOnset: next.onset) {
            return aspirated
        }
        if next.onset == Onset.h, let aspirated = joinNextH(index: index, final: final, nextVowel: next.vowel) {
            return aspirated
        }
        return joinNasalOrLiquid(final: final, nextOnset: next.onset, onset: onset)
    }

    private static func joinSilentOnset(index: Int, final: Final, nextVowel: Int) -> (end: String, start: String) {
        // 같이 is "gachi" and 굳이 is "guji".
        if nextVowel == vowelI {
            if index == 7 { return ("", "j") }
            if index == 25 { return ("", "ch") }
            if index == 13 { return ("l", "ch") }
        }
        return (final.stays, final.moves)
    }

    private static func joinFinalH(final: Final, nextOnset: Int) -> (end: String, start: String)? {
        let end = final.closed
        switch nextOnset {
        case Onset.g: return (end, "k")
        case Onset.d: return (end, "t")
        case Onset.j: return (end, "ch")
        case Onset.s: return (end, "ss")
        case Onset.n where end.isEmpty: return ("n", "n")
        case Onset.h where end.isEmpty: return ("", "h")
        default: return nil
        }
    }

    private static func joinNextH(index: Int, final: Final, nextVowel: Int) -> (end: String, start: String)? {
        switch final.closed {
        case "k": return (final.stays, "k")
        case "p": return (final.stays, "p")
        // 못해 is "motae", and 잊혀 is "ichyeo".
        case "t":
            let aspirated = index == 22 || index == 23 || (index == 7 && nextVowel == vowelI)
            return ("", aspirated ? "ch" : "t")
        default: return nil
        }
    }

    private static func joinNasalOrLiquid(final: Final, nextOnset: Int, onset: String) -> (end: String, start: String) {
        let nasal = ["k": "ng", "t": "n", "p": "m"][final.closed]
        switch nextOnset {
        case Onset.n, Onset.m:
            if final.closed == "l", nextOnset == Onset.n { return ("l", "l") }
            return (nasal ?? final.closed, onset)
        case Onset.r:
            if final.closed == "l" || final.closed == "n" { return ("l", "l") }
            return (nasal ?? final.closed, "n")
        default:
            return (final.closed, onset)
        }
    }
}
