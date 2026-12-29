import Foundation

public enum TTMLParser {
    public static let maxPayloadBytes = 2 * 1024 * 1024 // 2 MB

    public static func parse(_ ttml: String) -> [LyricLine] {
        guard ttml.utf8.count <= maxPayloadBytes else { return [] }
        if ttml.range(of: "<!DOCTYPE", options: .caseInsensitive) != nil
            || ttml.range(of: "<!ENTITY", options: .caseInsensitive) != nil {
            return []
        }
        let data = Data(ttml.utf8)
        let delegate = ParserDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return [] }

        let sorted = delegate.paragraphs.sorted { $0.startMs < $1.startMs }
        let primaryAgent = sorted.first(where: { $0.agent != nil })?.agent

        var lines: [LyricLine] = []
        lines.reserveCapacity(sorted.count + 4)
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
            let align: LyricAlignment
            if let agent = p.agent, let primaryAgent, agent != primaryAgent {
                align = .trailing
            } else {
                align = .leading
            }
            lines.append(LyricLine(
                id: nextId,
                startMs: p.startMs,
                endMs: p.endMs,
                text: p.text,
                syllables: p.syllables,
                backgroundText: p.backgroundText,
                alignment: align
            ))
            nextId += 1
        }
        return lines
    }

    private static let maxTimestampMs: Double = 86_400_000 // 24 hours

    static func parseTimestampMs(_ raw: String?) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasSuffix("ms"), let ms = Double(raw.dropLast(2)) {
            return safeMs(ms)
        }
        if raw.hasSuffix("s"), let secs = Double(raw.dropLast()) {
            return safeMs(secs * 1000.0)
        }
        if raw.contains(":") {
            let parts = raw.split(separator: ":")
            if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                return safeMs((m * 60.0 + s) * 1000.0)
            }
            if parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let s = Double(parts[2]) {
                return safeMs((h * 3600.0 + m * 60.0 + s) * 1000.0)
            }
        }
        if let secs = Double(raw) {
            return safeMs(secs * 1000.0)
        }
        return nil
    }

    private static func safeMs(_ value: Double) -> Int? {
        guard value.isFinite, value >= 0, value <= maxTimestampMs else { return nil }
        return Int(value.rounded())
    }

    private struct RawParagraph {
        let startMs: Int
        let endMs: Int
        let text: String
        let syllables: [LyricSyllable]
        let backgroundText: String?
        let agent: String?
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

        private enum SpanRole { case main, background, skipped }

        /// One entry per open `<span>`; nested spans inherit a background or skipped role.
        private var spanRoles: [SpanRole] = []
        private var currentSpanStartMs: Int?
        private var currentSpanEndMs: Int?
        private var currentSpanBuffer = ""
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
                spanRoles = []
            } else if inParagraph && local == "span" && spanRoles.count < 32 {
                let inherited = spanRoles.last ?? .main
                let role: SpanRole
                switch attributeValue(attributeDict, suffix: "role") {
                case "x-translation", "x-roman": role = .skipped
                case "x-bg": role = inherited == .skipped ? .skipped : .background
                default: role = inherited
                }
                spanRoles.append(role)
                if role == .main {
                    currentSpanStartMs = parseTimestampMs(attributeDict["begin"])
                    currentSpanEndMs = parseTimestampMs(attributeDict["end"])
                    currentSpanBuffer = ""
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard inParagraph else { return }
            switch spanRoles.last {
            case .skipped:
                return
            case .background:
                pBgBuffer += string
            case .main:
                currentSpanBuffer += string
            case nil:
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
                if spanRoles.popLast() == .main {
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
            } else if local == "p" && inParagraph {
                let textFromSyllables = pSyllables.map { $0.text + ($0.trailingSpace ? " " : "") }.joined().trimmingCharacters(in: .whitespaces)
                let finalText = textFromSyllables.isEmpty ? pPlainBuffer.trimmingCharacters(in: .whitespacesAndNewlines) : textFromSyllables
                let bg = pBgBuffer.split(whereSeparator: \.isWhitespace).joined(separator: " ")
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
