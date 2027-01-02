import Foundation

/// Which of two singers a line belongs to.
public enum DuetParts {
    /// The lyrics may say so themselves. Otherwise the two take turns, two lines each.
    public static func singers(for lines: [LyricLine]) -> [Int] {
        let sung = lines.filter { $0.alignment != .instrumental && !$0.isBackgroundOnly }
        let isMarked = sung.contains { $0.alignment == .trailing } && sung.contains { $0.alignment == .leading }
        var turn = 0
        return lines.map { line in
            guard line.alignment != .instrumental, !line.isBackgroundOnly else { return (turn / 2) % 2 }
            if isMarked { return line.alignment == .trailing ? 1 : 0 }
            defer { turn += 1 }
            return (turn / 2) % 2
        }
    }
}

/// Points for singing along, for fun: being there for each line, holding notes steady and coming in on
/// time. It does not know the song's melody, and does not claim to.
public struct SingingScore: Sendable, Equatable {
    public struct Line: Sendable, Equatable {
        public let index: Int
        public let singer: Int
        /// 0...100
        public let points: Int
    }

    private struct Take: Sendable, Equatable {
        var index: Int
        var singer: Int
        var start: TimeInterval
        var end: TimeInterval
        var frames = 0
        var voiced = 0
        var steady = 0
        var compared = 0
        var firstVoice: TimeInterval?
        var lastNote: Double?
    }

    public private(set) var lines: [Line] = []
    private var take: Take?

    public init() {}

    /// Called about twenty times a second. `note` is what is sung now, in hertz.
    public mutating func hear(note: Double?, at time: TimeInterval, line: LyricLine?, index: Int?, singer: Int) {
        if take?.index != index {
            finishLine()
            if let line, let index, line.alignment != .instrumental, !line.isBackgroundOnly, line.endMs > line.startMs {
                take = Take(index: index, singer: singer, start: Double(line.startMs) / 1000, end: Double(line.endMs) / 1000)
            }
        }
        guard var take, time <= take.end else { return }
        take.frames += 1
        let validNote = note.flatMap { ($0.isFinite && $0 > 0) ? $0 : nil }
        if let note = validNote {
            take.voiced += 1
            if take.firstVoice == nil { take.firstVoice = time }
            if let last = take.lastNote, last.isFinite, last > 0 {
                let semitones = abs(12 * log2(note / last))
                if semitones.isFinite {
                    take.compared += 1
                    // Staying on a note or moving cleanly to another counts; wavering in between does not.
                    if semitones < 0.45 || abs(semitones - semitones.rounded()) < 0.18 { take.steady += 1 }
                }
            }
        }
        take.lastNote = validNote
        self.take = take
    }

    /// Ends the line being sung, at the end of a song.
    public mutating func finishLine() {
        defer { take = nil }
        guard let take, take.frames >= 4 else { return }
        // People breathe, and words have consonants: half of the time is a full voice.
        let presence = min(1, Double(take.voiced) / Double(take.frames) / 0.5)
        let steadiness = take.compared > 0 ? Double(take.steady) / Double(take.compared) : 0
        let late = max(0, (take.firstVoice ?? take.end) - take.start - 0.25)
        let timing = max(0, 1 - late / 1.2)
        let points = presence == 0 ? 0 : 100 * (0.5 * presence + 0.3 * steadiness * presence + 0.2 * timing * min(1, presence * 2))
        // Singing a line again after going back replaces it.
        lines.removeAll { $0.index == take.index }
        lines.append(Line(index: take.index, singer: take.singer, points: Int(points.rounded())))
    }

    /// Nil before the first line is done.
    public func total(singer: Int? = nil) -> Int? {
        let counted = lines.filter { singer == nil || $0.singer == singer }
        guard !counted.isEmpty else { return nil }
        return Int((Double(counted.reduce(0) { $0 + $1.points }) / Double(counted.count)).rounded())
    }
}
