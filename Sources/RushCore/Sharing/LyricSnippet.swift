import Foundation

/// The few neighbouring lines a person picked to share. Kept short: a quote, not the song.
public struct LyricSnippet: Sendable, Equatable {
    public static let mostLines = 4
    public static let longestClip: TimeInterval = 30

    /// Positions in the document's lines.
    public let lines: Range<Int>

    public init?(line: Int, in document: LyricDocument) {
        guard Self.canPick(line, in: document) else { return nil }
        lines = line..<(line + 1)
    }

    private init(lines: Range<Int>) { self.lines = lines }

    public static func canPick(_ line: Int, in document: LyricDocument) -> Bool {
        document.lines.indices.contains(line)
            && document.lines[line].alignment != .instrumental
            && !document.lines[line].text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// The choice after clicking a line: a neighbour joins, an edge leaves, anything else starts over.
    public func toggling(_ line: Int, in document: LyricDocument) -> LyricSnippet {
        guard Self.canPick(line, in: document) else { return self }
        if line == lines.upperBound {
            return Self(lines: max(lines.lowerBound, line + 1 - Self.mostLines)..<(line + 1))
        }
        if line == lines.lowerBound - 1 {
            return Self(lines: line..<min(lines.upperBound, line + Self.mostLines))
        }
        if lines.count > 1 {
            if line == lines.lowerBound { return Self(lines: (line + 1)..<lines.upperBound) }
            if line == lines.upperBound - 1 { return Self(lines: lines.lowerBound..<line) }
        }
        return Self(lines: line..<(line + 1))
    }

    public func chosenLines(in document: LyricDocument) -> [LyricLine] {
        Array(document.lines[lines.clamped(to: document.lines.indices)])
    }

    /// The part of the song a clip shows, or nil when the lyrics have no timing.
    public func clip(in document: LyricDocument) -> ClosedRange<TimeInterval>? {
        let chosen = chosenLines(in: document)
        guard document.isSynced, let first = chosen.first, let last = chosen.last else { return nil }
        let start = TimeInterval(max(0, first.startMs - 400)) / 1000
        let end = TimeInterval(max(last.endMs, last.startMs + 1000) + 600) / 1000
        return start...min(end, start + Self.longestClip)
    }
}
