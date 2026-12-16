import Foundation

public enum LRCParser {
    public static func parse(_ lrc: String) -> [LyricLine] {
        let lineRegex = try! NSRegularExpression(pattern: #"^\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\](.*)$"#)
        let wordRegex = try! NSRegularExpression(pattern: #"<(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?>\s*([^<]*)"#)

        var rawEntries: [(startMs: Int, body: String)] = []
        for rawLine in lrc.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let ns = trimmed as NSString
            if let m = lineRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) {
                let min = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Int(ns.substring(with: m.range(at: 2))) ?? 0
                let fracStr = m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : "0"
                let ms = parseFractionMs(fracStr)
                let startMs = (min * 60 + sec) * 1000 + ms
                let body = ns.substring(with: m.range(at: 4)).trimmingCharacters(in: .whitespaces)
                rawEntries.append((startMs, body))
            }
        }

        rawEntries.sort { $0.startMs < $1.startMs }
        var lines: [LyricLine] = []

        for (idx, entry) in rawEntries.enumerated() {
            let nextStart = (idx + 1 < rawEntries.count) ? rawEntries[idx + 1].startMs : (entry.startMs + 4000)
            let nsBody = entry.body as NSString
            let wordMatches = wordRegex.matches(in: entry.body, range: NSRange(location: 0, length: nsBody.length))

            if !wordMatches.isEmpty {
                var syllables: [LyricSyllable] = []
                var cleanWords: [String] = []
                for (wIdx, wm) in wordMatches.enumerated() {
                    let min = Int(nsBody.substring(with: wm.range(at: 1))) ?? 0
                    let sec = Int(nsBody.substring(with: wm.range(at: 2))) ?? 0
                    let fracStr = wm.range(at: 3).location != NSNotFound ? nsBody.substring(with: wm.range(at: 3)) : "0"
                    let wStart = (min * 60 + sec) * 1000 + parseFractionMs(fracStr)
                    let text = nsBody.substring(with: wm.range(at: 4)).trimmingCharacters(in: .whitespaces)
                    guard !text.isEmpty else { continue }

                    let wEnd: Int
                    if wIdx + 1 < wordMatches.count {
                        let nextMatch = wordMatches[wIdx + 1]
                        let nMin = Int(nsBody.substring(with: nextMatch.range(at: 1))) ?? 0
                        let nSec = Int(nsBody.substring(with: nextMatch.range(at: 2))) ?? 0
                        let nFrac = nextMatch.range(at: 3).location != NSNotFound ? nsBody.substring(with: nextMatch.range(at: 3)) : "0"
                        wEnd = (nMin * 60 + nSec) * 1000 + parseFractionMs(nFrac)
                    } else {
                        wEnd = nextStart
                    }
                    syllables.append(LyricSyllable(id: wIdx, text: text, startMs: wStart, endMs: wEnd, trailingSpace: true))
                    cleanWords.append(text)
                }
                let joined = cleanWords.joined(separator: " ")
                if !joined.isEmpty {
                    lines.append(LyricLine(id: idx, startMs: entry.startMs, endMs: nextStart, text: joined, syllables: syllables))
                }
            } else if !entry.body.isEmpty {
                lines.append(LyricLine(id: idx, startMs: entry.startMs, endMs: nextStart, text: entry.body))
            }
        }
        return lines
    }

    public static func parsePlain(_ text: String) -> [LyricLine] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .enumerated()
            .filter { !$0.element.isEmpty }
            .map { idx, line in
                LyricLine(id: idx, startMs: 0, endMs: 0, text: line)
            }
    }

    private static func parseFractionMs(_ frac: String) -> Int {
        switch frac.count {
        case 1: return (Int(frac) ?? 0) * 100
        case 2: return (Int(frac) ?? 0) * 10
        default: return Int(frac.prefix(3)) ?? 0
        }
    }
}
