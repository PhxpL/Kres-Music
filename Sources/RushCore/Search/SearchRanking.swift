import Foundation

/// The songs you know (played, liked, downloaded), ready to match as you type.
public struct SongIndex: Sendable {
    private struct Entry: Sendable {
        let track: Track
        let title: String
        let words: [String]
        let text: String
        let score: Double
    }

    private let entries: [Entry]
    /// How much each song is yours, by id. A play counts 1 today and half that a month later.
    public let scores: [String: Double]

    public init() {
        entries = []
        scores = [:]
    }

    /// `songs` may name a song more than once; the first one, with the fullest details, is shown.
    public init(songs: [Track], plays: [(id: String, at: Date)], liked: Set<String> = [], now: Date = Date()) {
        var scores: [String: Double] = [:]
        for play in plays { scores[play.id, default: 0] += SearchRanking.weight(of: play.at, now: now) }
        for id in liked { scores[id, default: 0] += 1 }

        var seen = Set<String>()
        entries = songs.compactMap { track -> Entry? in
            guard seen.insert(track.id).inserted else { return nil }
            let title = SearchRanking.folded(track.title)
            let text = title + " " + SearchRanking.folded(track.artists.map(\.name).joined(separator: " "))
            return Entry(
                track: track, title: title,
                words: text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init),
                text: text, score: scores[track.id] ?? 0
            )
        }
        self.scores = scores
    }

    /// Titles that start with the typed text first, then other matches, then likely typos;
    /// within each, the songs you play most.
    public func matches(_ query: String, limit: Int = 4) -> [Track] {
        let query = SearchRanking.folded(query)
        let typed = query.split(separator: " ").map(String.init)
        guard query.count >= 2, !typed.isEmpty else { return [] }

        return entries.compactMap { entry -> (rank: Int, score: Double, track: Track)? in
            var rank = entry.title.hasPrefix(query) ? 0 : 1
            // Any part of the text counts, since Thai has no spaces between words.
            for word in typed where !entry.text.contains(word) {
                guard entry.words.contains(where: { SearchRanking.isOneSlip(word, from: $0) }) else { return nil }
                rank = 2
            }
            return (rank, entry.score, entry.track)
        }
        .sorted { ($0.rank, -$0.score, $0.track.title) < ($1.rank, -$1.score, $1.track.title) }
        .prefix(limit)
        .map(\.track)
    }
}

public enum SearchRanking {
    private static let halfLife: TimeInterval = 30 * 24 * 3600
    private static let personalWeight = 0.01
    private static let personalCap = 10.0

    static func weight(of date: Date, now: Date) -> Double {
        pow(0.5, max(0, now.timeIntervalSince(date)) / halfLife)
    }

    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One letter wrong, missing, extra or swapped, in a word typed so far. Short words must be exact.
    static func isOneSlip(_ typed: String, from word: String) -> Bool {
        let typed = Array(typed), word = Array(word)
        guard typed.count >= 4, typed.count <= word.count + 1 else { return false }
        var start = 0
        while start < typed.count, start < word.count, typed[start] == word[start] { start += 1 }
        if start == typed.count { return true }
        // What is left has to agree with the start of the rest of the word.
        func agrees(_ a: Int, _ b: Int) -> Bool {
            a <= typed.count && b <= word.count && word[b...].starts(with: typed[a...])
        }
        return agrees(start + 1, start + 1) || agrees(start + 1, start) || agrees(start, start + 1)
            || (start + 1 < typed.count && start + 1 < word.count
                && typed[start] == word[start + 1] && typed[start + 1] == word[start] && agrees(start + 2, start + 2))
    }

    /// YouTube's order, nudged toward the songs you play. A first result named exactly as typed stays first.
    public static func reordered(_ results: [Track], for query: String, scores: [String: Double]) -> [Track] {
        let pinned = results.first.map { folded($0.title) == folded(query) } ?? false
        let head = pinned ? Array(results.prefix(1)) : []
        let rest = results.dropFirst(head.count).enumerated().map { position, track in
            (track: track, position: position,
             score: 1 / Double(10 + position) + personalWeight * min(scores[track.id] ?? 0, personalCap))
        }
        return head + rest.sorted { ($0.score, -$0.position) > ($1.score, -$1.position) }.map(\.track)
    }

    /// The song named as typed, one of yours before YouTube's. With none, YouTube's first.
    /// `mine` comes most played first.
    public static func topResult(for query: String, mine: [Track], online: [Track]) -> Track? {
        let typed = folded(query)
        func isNamedSo(_ track: Track) -> Bool { folded(MatchText.plainTitle(track.title)) == typed }
        return mine.first(where: isNamedSo) ?? online.first(where: isNamedSo) ?? online.first
    }

    /// Your own earlier searches that begin with the typed text, then YouTube's.
    public static func suggestions(
        for query: String, uses: [String: [Date]], online: [String], limit: Int = 4, now: Date = Date()
    ) -> [String] {
        let typed = folded(query)
        let own = uses
            .filter { folded($0.key).hasPrefix(typed) }
            .map { (text: $0.key, score: $0.value.reduce(0) { $0 + weight(of: $1, now: now) }) }
            .sorted { ($0.score, $1.text) > ($1.score, $0.text) }
            .prefix(limit / 2)
            .map(\.text)
        var seen = Set<String>()
        return Array((own + online).filter { seen.insert(folded($0)).inserted }.prefix(limit))
    }
}
