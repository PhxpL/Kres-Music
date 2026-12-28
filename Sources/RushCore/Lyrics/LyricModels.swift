public enum LyricAlignment: String, Sendable, Hashable {
    case leading
    case trailing
    case instrumental
}

public enum LyricSourceKind: String, Sendable, Hashable {
    case betterLyrics = "BetterLyrics"
    case lrcRed = "lrc.red"
    case simpMusic = "SimpMusic"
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
        self.wordGroups = Self.words(in: syllables)
        self.backgroundText = backgroundText
        self.alignment = alignment
    }

    private static func words(in syllables: [LyricSyllable]) -> [[LyricSyllable]] {
        var words: [[LyricSyllable]] = []
        words.reserveCapacity(syllables.count)
        var current: [LyricSyllable] = []
        for (index, syllable) in syllables.enumerated() {
            current.append(syllable)
            let next = index + 1 < syllables.count ? syllables[index + 1] : nil
            if next == nil || syllable.trailingSpace || canWrap(between: syllable.text, and: next?.text ?? "") {
                words.append(current)
                current = []
            }
        }
        return words
    }

    /// Thai, Chinese, Japanese and others write no spaces, so without this a line of them would
    /// be one long word that never wraps.
    private static func canWrap(between text: String, and next: String) -> Bool {
        guard let last = text.unicodeScalars.last, let first = next.unicodeScalars.first else { return false }
        return (isSpaceless(last) || isSpaceless(first)) && !staysWithPrevious(first)
    }

    private static func isSpaceless(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, // Thai, Lao, Burmese, Khmer
             0x3000...0x30FF, 0x3400...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x3FFFF: // Chinese, Japanese
            true
        default:
            false
        }
    }

    private static func staysWithPrevious(_ scalar: Unicode.Scalar) -> Bool {
        "，。、！？）」』】〕》〉：；…ーっッゃゅょャュョๆฯ,.!?;:)'’\"”".unicodeScalars.contains(scalar)
            || scalar.properties.generalCategory == .nonspacingMark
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
