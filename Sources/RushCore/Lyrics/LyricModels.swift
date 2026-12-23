public enum LyricAlignment: String, Sendable, Hashable {
    case leading
    case trailing
    case instrumental
}

public enum LyricSourceKind: String, Sendable, Hashable {
    case betterLyrics = "BetterLyrics"
    case lrcRed = "lrc.red"
    case lrclib = "LRCLIB"
    case youtubeMusic = "YouTube Music"
}

public struct LyricSyllable: Sendable, Hashable, Identifiable {
    public let id: Int
    public let text: String
    public let startMs: Int
    public let endMs: Int
    public let trailingSpace: Bool

    public init(id: Int, text: String, startMs: Int, endMs: Int, trailingSpace: Bool = false) {
        self.id = id
        self.text = text
        self.startMs = startMs
        self.endMs = max(startMs, endMs)
        self.trailingSpace = trailingSpace
    }

    public func progress(atMs ms: Int) -> Double {
        if ms <= startMs { return 0 }
        if ms >= endMs { return 1 }
        let span = max(1, endMs - startMs)
        return Double(ms - startMs) / Double(span)
    }
}

public struct LyricLine: Sendable, Hashable, Identifiable {
    public let id: Int
    public let startMs: Int
    public let endMs: Int
    public let text: String
    public let syllables: [LyricSyllable]
    /// Syllables pre-grouped into words once at parse time so 60Hz rendering does zero regrouping allocations.
    public let wordGroups: [[LyricSyllable]]
    public let backgroundText: String?
    public let alignment: LyricAlignment

    public var isWordSynced: Bool {
        !syllables.isEmpty
    }

    public init(
        id: Int,
        startMs: Int,
        endMs: Int,
        text: String,
        syllables: [LyricSyllable] = [],
        backgroundText: String? = nil,
        alignment: LyricAlignment = .leading
    ) {
        self.id = id
        self.startMs = startMs
        self.endMs = max(startMs, endMs)
        self.text = text
        self.syllables = syllables
        var groups: [[LyricSyllable]] = []
        if !syllables.isEmpty {
            groups.reserveCapacity(syllables.count)
            var current: [LyricSyllable] = []
            for s in syllables {
                current.append(s)
                if s.trailingSpace {
                    groups.append(current)
                    current = []
                }
            }
            if !current.isEmpty {
                groups.append(current)
            }
        }
        self.wordGroups = groups
        self.backgroundText = backgroundText
        self.alignment = alignment
    }

    /// The playback position at which this line is highlighted, given the listener's timing offset.
    public func seekTime(offsetSeconds: Double) -> Double {
        max(0, Double(startMs) / 1000.0 - offsetSeconds)
    }
}

public struct LyricDocument: Sendable, Hashable {
    public let source: LyricSourceKind
    public let lines: [LyricLine]
    public let isSynced: Bool
    public let isWordSynced: Bool

    public init(source: LyricSourceKind, lines: [LyricLine], isSynced: Bool = true) {
        self.source = source
        self.lines = lines
        self.isSynced = isSynced
        self.isWordSynced = lines.contains { $0.isWordSynced }
    }
}
