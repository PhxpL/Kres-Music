import Foundation

public enum LRCParser {
    public static let maxPayloadBytes = 512 * 1024
    public static let maxLines = 4_000
    private static let leadingTagRegex = try? NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
    private static let wordRegex = try? NSRegularExpression(pattern: #"<(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?>\s*([^<]*)"#)
    private static let trailingBackgroundRegex = try? NSRegularExpression(
        pattern: #"^(.+?)\s*[(\（]([^()（）]+)[)\）]\s*$"#
    )
    private static let standaloneBackgroundRegex = try? NSRegularExpression(
        pattern: #"^\s*[(\（]([^()（）]+)[)\）]\s*$"#
    )
    private static let nonVocalMarkerRegex = try? NSRegularExpression(
        pattern: #"^(?:x\s*\d+|\d+\s*x|×\s*\d+|intro|outro|verse(?:\s+\d+)?|pre-?\s*chorus(?:\s+\d+)?|chorus(?:\s+\d+)?|post-?\s*chorus(?:\s+\d+)?|bridge(?:\s+\d+)?|hook(?:\s+\d+)?|refrain|solo|(?:guitar|piano|drum|bass|sax|synth|violin)\s+solo|instrumental|inst\.?|interlude|breakdown|break|repeat(?:\s+\d+x?|(?:\s+x\d+))?|fade\s*out|end|music|beat\s+drop|drop|(?:feat|ft|prod|with)\.?\s+.+)$"#,
        options: [.caseInsensitive]
    )

    public static func parse(_ lrc: String) -> [LyricLine] {
        guard lrc.utf8.count <= maxPayloadBytes else { return [] }
        var rawEntries = extractRawEntries(from: lrc)
        rawEntries.sort { $0.startMs < $1.startMs }

        var lines: [LyricLine] = []
        lines.reserveCapacity(rawEntries.count)
        for (idx, entry) in rawEntries.enumerated() {
            let nextStart = (idx + 1 < rawEntries.count) ? rawEntries[idx + 1].startMs : (entry.startMs + 4000)
            if let line = buildLyricLine(id: idx, entry: entry, nextStart: nextStart) {
                lines.append(line)
            }
        }
        return lines
    }

    public static func parsePlain(_ text: String) -> [LyricLine] {
        guard text.utf8.count <= maxPayloadBytes else { return [] }
        return text.split(whereSeparator: \.isNewline)
            .prefix(maxLines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .enumerated()
            .filter { !$0.element.isEmpty }
            .map { idx, line in
                let split = splitBackgroundVocal(line)
                return LyricLine(id: idx, startMs: 0, endMs: 0, text: split.main, backgroundText: split.background)
            }
    }

    private static func extractRawEntries(from lrc: String) -> [(startMs: Int, body: String)] {
        guard let leadingTagRegex else { return [] }
        var rawEntries: [(startMs: Int, body: String)] = []
        for rawLine in lrc.split(whereSeparator: \.isNewline).prefix(maxLines) {
            let remaining = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !remaining.isEmpty else { continue }

            var timestamps: [Int] = []
            let ns = remaining as NSString
            var offset = 0
            while offset < ns.length {
                let searchRange = NSRange(location: offset, length: ns.length - offset)
                guard let match = leadingTagRegex.firstMatch(in: remaining, options: .anchored, range: searchRange) else {
                    break
                }
                timestamps.append(parseTimestampMs(from: ns, match: match))
                offset += match.range.length
            }

            guard !timestamps.isEmpty else { continue }
            let body = ns.substring(from: offset).trimmingCharacters(in: .whitespaces)
            for startMs in timestamps {
                rawEntries.append((startMs, body))
            }
        }
        return rawEntries
    }

    private static func buildLyricLine(
        id: Int,
        entry: (startMs: Int, body: String),
        nextStart: Int
    ) -> LyricLine? {
        let nsBody = entry.body as NSString
        let wordMatches = wordRegex?.matches(in: entry.body, range: NSRange(location: 0, length: nsBody.length)) ?? []
        guard !wordMatches.isEmpty else {
            guard !entry.body.isEmpty else { return nil }
            let split = splitBackgroundVocal(entry.body)
            return LyricLine(
                id: id,
                startMs: entry.startMs,
                endMs: nextStart,
                text: split.main,
                backgroundText: split.background
            )
        }

        var syllables: [LyricSyllable] = []
        var cleanWords: [String] = []
        syllables.reserveCapacity(wordMatches.count)
        cleanWords.reserveCapacity(wordMatches.count)

        for (wIdx, match) in wordMatches.enumerated() {
            let text = nsBody.substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }

            let wStart = parseTimestampMs(from: nsBody, match: match)
            let wEnd = (wIdx + 1 < wordMatches.count)
                ? parseTimestampMs(from: nsBody, match: wordMatches[wIdx + 1])
                : nextStart
            syllables.append(LyricSyllable(id: wIdx, text: text, startMs: wStart, endMs: wEnd, trailingSpace: true))
            cleanWords.append(text)
        }

        let joined = cleanWords.joined(separator: " ")
        guard !joined.isEmpty else { return nil }
        let split = splitBackgroundVocal(joined)
        let mainSyllables = trimTrailingBackgroundSyllables(from: syllables, expectedBackground: split.background)
        return LyricLine(
            id: id,
            startMs: entry.startMs,
            endMs: nextStart,
            text: split.main,
            syllables: mainSyllables,
            backgroundText: split.background
        )
    }

    /// Separates trailing or standalone parenthetical backing vocals (e.g. `ได้มั้ยยย (ได้ม้ายย--)`)
    /// into `background` without parentheses, ignoring metadata tags like `(x2)` or `(Intro)`.
    static func splitBackgroundVocal(_ raw: String) -> (main: String, background: String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", nil) }

        let ns = trimmed as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        if let standalone = standaloneBackgroundRegex?.firstMatch(in: trimmed, range: fullRange) {
            let inner = ns.substring(with: standalone.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            if isLikelyBackgroundVocal(inner) {
                return ("", inner)
            }
            return (trimmed, nil)
        }

        if let trailing = trailingBackgroundRegex?.firstMatch(in: trimmed, range: fullRange) {
            let main = ns.substring(with: trailing.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let inner = ns.substring(with: trailing.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !main.isEmpty && isLikelyBackgroundVocal(inner) {
                return (main, inner)
            }
        }

        return (trimmed, nil)
    }

    private static func isLikelyBackgroundVocal(_ inner: String) -> Bool {
        let candidate = inner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.count >= 2 else { return false }
        // Must contain at least one letter (skip pure punctuation / numbers).
        guard candidate.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }) else {
            return false
        }
        let ns = candidate as NSString
        let range = NSRange(location: 0, length: ns.length)
        if nonVocalMarkerRegex?.firstMatch(in: candidate, range: range) != nil {
            return false
        }
        return true
    }

    private static func trimTrailingBackgroundSyllables(
        from syllables: [LyricSyllable],
        expectedBackground: String?
    ) -> [LyricSyllable] {
        guard let bg = expectedBackground, !syllables.isEmpty else { return syllables }
        let normalizedBg = bg.replacingOccurrences(of: " ", with: "")
        var endIdx = syllables.count
        var collected = ""
        while endIdx > 0 {
            let word = syllables[endIdx - 1].text
            collected = word + collected
            let stripped = collected
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "()（）"))
                .replacingOccurrences(of: " ", with: "")
            endIdx -= 1
            if stripped == normalizedBg {
                return Array(syllables.prefix(endIdx))
            }
            if stripped.count > normalizedBg.count {
                break
            }
        }
        return syllables
    }

    private static func parseTimestampMs(from ns: NSString, match: NSTextCheckingResult) -> Int {
        let min = Int(ns.substring(with: match.range(at: 1))) ?? 0
        let sec = Int(ns.substring(with: match.range(at: 2))) ?? 0
        let fracStr = match.range(at: 3).location != NSNotFound ? ns.substring(with: match.range(at: 3)) : "0"
        return (min * 60 + sec) * 1000 + parseFractionMs(fracStr)
    }

    private static func parseFractionMs(_ frac: String) -> Int {
        switch frac.count {
        case 1: return (Int(frac) ?? 0) * 100
        case 2: return (Int(frac) ?? 0) * 10
        default: return Int(frac.prefix(3)) ?? 0
        }
    }
}
