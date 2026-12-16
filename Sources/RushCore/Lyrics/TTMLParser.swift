import Foundation

public enum TTMLParser {
    public static func parse(_ ttml: String) -> [LyricLine] {
        guard let data = ttml.data(using: .utf8) else { return [] }
        let delegate = ParserDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return [] }

        var sorted = delegate.paragraphs.sorted { $0.startMs < $1.startMs }
        let primaryAgent = sorted.first(where: { $0.agent != nil })?.agent
        sorted = sorted.enumerated().map { idx, p in
            let align: LyricAlignment
            if let agent = p.agent, let primaryAgent, agent != primaryAgent {
                align = .trailing
            } else {
                align = .leading
            }
            return RawParagraph(
                startMs: p.startMs,
                endMs: p.endMs,
                text: p.text,
                syllables: p.syllables,
                backgroundText: p.backgroundText,
                agent: p.agent,
                alignment: align,
                index: idx
            )
        }

        var lines: [LyricLine] = []
        var nextId = 0
        for (i, p) in sorted.enumerated() {
            if i > 0 {
                let prevEnd = sorted[i - 1].endMs
                let gap = p.startMs - prevEnd
                if gap >= 5000 {
                    lines.append(LyricLine(
                        id: nextId,
                        startMs: prevEnd + 400,
                        endMs: p.startMs - 400,
                        text: "• • •",
                        alignment: .instrumental
                    ))
                    nextId += 1
                }
            }
            lines.append(LyricLine(
                id: nextId,
                startMs: p.startMs,
                endMs: p.endMs,
                text: p.text,
                syllables: p.syllables,
                backgroundText: p.backgroundText,
                alignment: p.alignment
            ))
            nextId += 1
        }
        return lines
    }

    static func parseTimestampMs(_ raw: String?) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasSuffix("s"), let secs = Double(raw.dropLast()) {
            return Int((secs * 1000.0).rounded())
        }
        if raw.contains(":") {
            let parts = raw.split(separator: ":")
            if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                return Int(((m * 60.0 + s) * 1000.0).rounded())
            }
            if parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let s = Double(parts[2]) {
                return Int(((h * 3600.0 + m * 60.0 + s) * 1000.0).rounded())
            }
        }
        if let secs = Double(raw) {
            return Int((secs * 1000.0).rounded())
        }
        return nil
    }

    private struct RawParagraph {
        let startMs: Int
        let endMs: Int
        let text: String
        let syllables: [LyricSyllable]
        let backgroundText: String?
        let agent: String?
        var alignment: LyricAlignment = .leading
        var index: Int = 0
    }

    private final class ParserDelegate: NSObject, XMLParserDelegate {
        var paragraphs: [RawParagraph] = []

        private var inParagraph = false
        private var pStartMs = 0
        private var pEndMs = 0
        private var pAgent: String?
        private var pSyllables: [LyricSyllable] = []
        private var pPlainBuffer = ""
        private var pBgBuffer = ""

        private var spanDepth = 0
        private var currentSpanStartMs: Int?
        private var currentSpanEndMs: Int?
        private var currentSpanBuffer = ""
        private var skippedRoleDepth = 0
        private var bgRoleDepth = 0
        private var syllableIndex = 0

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let local = elementName.components(separatedBy: ":").last ?? elementName
            if local == "p" {
                inParagraph = true
                pStartMs = parseTimestampMs(attributeDict["begin"]) ?? 0
                pEndMs = parseTimestampMs(attributeDict["end"]) ?? (pStartMs + 3000)
                pAgent = attributeValue(attributeDict, suffix: "agent")
                pSyllables = []
                pPlainBuffer = ""
                pBgBuffer = ""
                syllableIndex = 0
                spanDepth = 0
                skippedRoleDepth = 0
                bgRoleDepth = 0
            } else if inParagraph && local == "span" {
                spanDepth += 1
                let role = attributeValue(attributeDict, suffix: "role")
                if role == "x-translation" || role == "x-roman" {
                    skippedRoleDepth += 1
                    return
                }
                if role == "x-bg" {
                    bgRoleDepth += 1
                    return
                }
                if skippedRoleDepth == 0 && bgRoleDepth == 0 {
                    currentSpanStartMs = parseTimestampMs(attributeDict["begin"])
                    currentSpanEndMs = parseTimestampMs(attributeDict["end"])
                    currentSpanBuffer = ""
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard inParagraph, skippedRoleDepth == 0 else { return }
            if bgRoleDepth > 0 {
                pBgBuffer += string
                return
            }
            if spanDepth > 0 {
                currentSpanBuffer += string
            } else {
                // Whitespace between spans separates words
                if string.contains(where: \.isWhitespace), !pSyllables.isEmpty {
                    let last = pSyllables.removeLast()
                    pSyllables.append(LyricSyllable(
                        id: last.id,
                        text: last.text,
                        startMs: last.startMs,
                        endMs: last.endMs,
                        trailingSpace: true
                    ))
                }
                pPlainBuffer += string
            }
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            let local = elementName.components(separatedBy: ":").last ?? elementName
            if local == "span" && inParagraph {
                if skippedRoleDepth > 0 {
                    skippedRoleDepth -= 1
                } else if bgRoleDepth > 0 {
                    bgRoleDepth -= 1
                } else {
                    let trimmed = currentSpanBuffer.trimmingCharacters(in: .newlines)
                    if !trimmed.isEmpty, let s = currentSpanStartMs {
                        let e = currentSpanEndMs ?? (s + 250)
                        let hasTrailing = trimmed.last?.isWhitespace ?? false
                        let clean = trimmed.trimmingCharacters(in: .whitespaces)
                        if !clean.isEmpty {
                            pSyllables.append(LyricSyllable(
                                id: syllableIndex,
                                text: clean,
                                startMs: s,
                                endMs: e,
                                trailingSpace: hasTrailing
                            ))
                            syllableIndex += 1
                            pPlainBuffer += clean + (hasTrailing ? " " : "")
                        }
                    }
                    currentSpanStartMs = nil
                    currentSpanEndMs = nil
                    currentSpanBuffer = ""
                }
                spanDepth = max(0, spanDepth - 1)
            } else if local == "p" && inParagraph {
                let textFromSyllables = pSyllables.map { $0.text + ($0.trailingSpace ? " " : "") }.joined().trimmingCharacters(in: .whitespaces)
                let finalText = textFromSyllables.isEmpty ? pPlainBuffer.trimmingCharacters(in: .whitespacesAndNewlines) : textFromSyllables
                let bg = pBgBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !finalText.isEmpty {
                    paragraphs.append(RawParagraph(
                        startMs: pStartMs,
                        endMs: pEndMs,
                        text: finalText,
                        syllables: pSyllables,
                        backgroundText: bg.isEmpty ? nil : bg,
                        agent: pAgent
                    ))
                }
                inParagraph = false
            }
        }

        private func attributeValue(_ dict: [String: String], suffix: String) -> String? {
            if let direct = dict["ttm:\(suffix)"] ?? dict[suffix] {
                return direct
            }
            for (k, v) in dict where k.hasSuffix(":\(suffix)") {
                return v
            }
            return nil
        }
    }
}
