import Foundation

public enum LRCParser {
    public static let maxPayloadBytes = 512 * 1024
    public static let maxLines = 4_000
    private static let leadingTagRegex = try? NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]"#)
    private static let wordRegex = try? NSRegularExpression(pattern: #"<(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?>\s*([^<]*)"#)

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
                LyricLine(id: idx, startMs: 0, endMs: 0, text: line)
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
            return LyricLine(id: id, startMs: entry.startMs, endMs: nextStart, text: entry.body)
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
        return LyricLine(id: id, startMs: entry.startMs, endMs: nextStart, text: joined, syllables: syllables)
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
