import Foundation

public enum TrackMatch: Sendable, Hashable {
    /// Same title, artist and length: safe to add without asking.
    case matched(Track)
    /// Possibly the same song, best guess first. The person should pick.
    case uncertain([Track])
    case notFound
}

/// Decides which YouTube Music search result is the song from another service.
public enum TrackMatcher {
    private static let lengthTolerance: TimeInterval = 3

    private struct MatchRank: Comparable {
        let titleMismatch: Int
        let artistMismatch: Int
        let albumMismatch: Int
        let explicitMismatch: Int
        let durationGap: TimeInterval

        static func < (lhs: MatchRank, rhs: MatchRank) -> Bool {
            if lhs.titleMismatch != rhs.titleMismatch { return lhs.titleMismatch < rhs.titleMismatch }
            if lhs.artistMismatch != rhs.artistMismatch { return lhs.artistMismatch < rhs.artistMismatch }
            if lhs.albumMismatch != rhs.albumMismatch { return lhs.albumMismatch < rhs.albumMismatch }
            if lhs.explicitMismatch != rhs.explicitMismatch { return lhs.explicitMismatch < rhs.explicitMismatch }
            return lhs.durationGap < rhs.durationGap
        }
    }

    private struct Candidate {
        let track: Track
        let isConfident: Bool
        /// Smaller is better: title, artist, album, explicit flag, then length.
        let rank: MatchRank
    }

    public static func match(_ source: ImportedTrack, in results: [Track]) -> TrackMatch {
        let title = MatchText.titleKey(source.title)
        let baseTitle = MatchText.baseTitleKey(source.title)
        let artists = MatchText.artistKeys(source.artist)
        let album = MatchText.baseTitleKey(source.album)

        let candidates: [Candidate] = results.compactMap { track in
            let sameTitle = MatchText.titleKey(track.title) == title
            // "Song (Live)" is worth offering for "Song", never worth taking unasked.
            guard sameTitle || MatchText.baseTitleKey(track.title) == baseTitle else { return nil }

            let names = track.artists.map(\.name)
            let found = (names + [names.joined(separator: " & ")])
                .reduce(into: Set<String>()) { $0.formUnion(MatchText.artistKeys($1)) }
            let sameArtist = !artists.isDisjoint(with: found)

            var gap = TimeInterval.infinity
            if let wanted = source.durationSeconds, let length = track.durationSeconds {
                gap = abs(wanted - length)
            }
            let sameLength = gap <= lengthTolerance

            guard (sameTitle && sameArtist) || (sameLength && (sameTitle || sameArtist)) else { return nil }
            return Candidate(
                track: track,
                isConfident: sameTitle && sameArtist && sameLength,
                rank: MatchRank(
                    titleMismatch: sameTitle ? 0 : 1,
                    artistMismatch: sameArtist ? 0 : 1,
                    albumMismatch: track.album.map { MatchText.baseTitleKey($0.name) == album } == true ? 0 : 1,
                    explicitMismatch: track.isExplicit == source.isExplicit ? 0 : 1,
                    durationGap: gap
                )
            )
        }

        if let best = candidates.filter(\.isConfident).min(by: isBetter) {
            return .matched(best.track)
        }
        guard !candidates.isEmpty else { return .notFound }
        return .uncertain(candidates.sorted(by: isBetter).map(\.track))
    }

    private static func isBetter(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        lhs.rank < rhs.rank
    }
}

public struct TrackImport: Sendable, Hashable {
    public let source: ImportedTrack
    public let match: TrackMatch
}

/// Looks up every song of an imported album on YouTube Music with bounded concurrency.
public struct AlbumMatcher: Sendable {
    public typealias Search = @Sendable (String) async throws -> [Track]

    public typealias LocalSearch = @Sendable (_ query: String, _ language: String) async throws -> [Track]

    public static let maxConcurrentSearches = 4

    private let search: Search
    private let localSearch: LocalSearch

    public init(search: Search? = nil, localSearch: LocalSearch? = nil) {
        self.search = search ?? { try await InnerTubeClient.shared.searchSongs(query: $0) }
        self.localSearch = localSearch ?? { try await InnerTubeClient.shared.searchSongs(query: $0, language: $1) }
    }

    /// Throws if any search fails, so that a lost connection never reads as "not found".
    public func match(
        _ album: ImportedAlbum,
        onProgress: (@Sendable (Int) async -> Void)? = nil
    ) async throws -> [TrackImport] {
        let tracks = album.tracks
        guard !tracks.isEmpty else { return [] }
        if tracks.count == 1 {
            try Task.checkCancellation()
            let item = TrackImport(source: tracks[0], match: try await match(tracks[0]))
            await onProgress?(1)
            return [item]
        }

        let maxInFlight = min(Self.maxConcurrentSearches, tracks.count)
        var results: [TrackImport?] = Array(repeating: nil, count: tracks.count)
        var nextIndex = 0
        var completed = 0

        try await withThrowingTaskGroup(of: (Int, TrackImport).self) { group in
            func enqueueNext() {
                guard nextIndex < tracks.count else { return }
                let index = nextIndex
                let source = tracks[index]
                nextIndex += 1
                group.addTask {
                    try Task.checkCancellation()
                    let matchResult = try await self.match(source)
                    return (index, TrackImport(source: source, match: matchResult))
                }
            }

            for _ in 0..<maxInFlight {
                enqueueNext()
            }

            while let (index, item) = try await group.next() {
                try Task.checkCancellation()
                results[index] = item
                completed += 1
                await onProgress?(completed)
                enqueueNext()
            }
        }

        return results.compactMap { $0 }
    }

    private func match(_ source: ImportedTrack) async throws -> TrackMatch {
        let query = "\(MatchText.plainTitle(source.title)) \(source.artist)"
        var results = try await searching(query)
        let first = TrackMatcher.match(source, in: results)
        if case .matched = first { return first }

        // YouTube Music sometimes leaves the right recording out until the album is named.
        let known = Set(results.map(\.id))
        results += try await searching("\(query) \(MatchText.plainTitle(source.album))").filter { !known.contains($0.id) }
        let english = TrackMatcher.match(source, in: results)
        if case .matched = english { return english }

        // An English search romanises Japanese and Korean names, so they no longer compare.
        guard let language = MatchText.ownLanguage(of: "\(source.title) \(source.artist)") else { return english }
        let local = TrackMatcher.match(source, in: try await searching(query, language: language))
        switch (local, english) {
        case (.matched, _), (_, .notFound): return local
        case (.uncertain(let mine), .uncertain(let others)):
            let listed = Set(mine.map(\.id))
            return .uncertain(mine + others.filter { !listed.contains($0.id) })
        default: return english
        }
    }

    /// One dropped request must not throw away every song matched before it.
    private func searching(_ query: String, language: String? = nil) async throws -> [Track] {
        func once() async throws -> [Track] {
            if let language { return try await localSearch(query, language) }
            return try await search(query)
        }
        do {
            return try await once()
        } catch {
            try Task.checkCancellation()
            try await Task.sleep(for: .seconds(1))
            return try await once()
        }
    }
}

/// The matched album and what the person chose for the songs that need a look.
public struct AlbumImportDraft: Sendable, Hashable {
    public let album: ImportedAlbum
    public let imports: [TrackImport]
    private var picks: [Int: String] = [:]

    public init(album: ImportedAlbum, imports: [TrackImport]) {
        self.album = album
        self.imports = imports
    }

    public func pickedID(at index: Int) -> String? { picks[index] }

    /// Only one of the offered guesses can be picked; nil skips the song.
    public mutating func pick(_ videoId: String?, at index: Int) {
        guard imports.indices.contains(index),
              case .uncertain(let guesses) = imports[index].match else { return }
        picks[index] = guesses.contains { $0.id == videoId } ? videoId : nil
    }

    /// The songs to put in the playlist, in album order.
    public var videoIds: [String] {
        var seen = Set<String>()
        return imports.indices.compactMap { index in
            if case .matched(let track) = imports[index].match { return track.id }
            return picks[index]
        }.filter { seen.insert($0).inserted }
    }

    /// Uncertain songs still waiting for a choice.
    public var reviewCount: Int {
        imports.indices.filter { index in
            if case .uncertain = imports[index].match { return picks[index] == nil }
            return false
        }.count
    }

    public var notFoundCount: Int {
        imports.filter { $0.match == .notFound }.count
    }
}

/// Makes titles and names from two services comparable.
enum MatchText {
    /// Notes that describe a release, not a different recording.
    private static let note = #"(?:(?:\d{4}\s+)?(?:digital(?:ly)?\s+)?remaster(?:ed)?(?:\s+version)?(?:\s+\d{4})?"#
        + #"|(?:feat\.?|ft\.|featuring|with)\s[^)\]]*|bonus track|album version|explicit)"#

    static func plainTitle(_ title: String) -> String {
        remove([
            #"\s*[\(\[]\s*"# + note + #"\s*[\)\]]"#,
            #"\s+-\s+"# + note + "$",
            #"\s+(?:feat\.|ft\.|featuring)\s.*$"#
        ], from: title)
    }

    static func titleKey(_ title: String) -> String {
        key(plainTitle(title))
    }

    /// The search language for names written in Japanese, Chinese or Korean.
    static func ownLanguage(of text: String) -> String? {
        let scalars = text.unicodeScalars.map(\.value)
        if scalars.contains(where: { (0xAC00...0xD7AF).contains($0) }) { return "ko" }
        // Kana and Han characters.
        if scalars.contains(where: { (0x3040...0x30FF).contains($0) || (0x4E00...0x9FFF).contains($0) }) { return "ja" }
        return nil
    }

    /// The title without anything in brackets or after a dash.
    static func baseTitleKey(_ title: String) -> String {
        let base = remove([#"\s*[\(\[][^\)\]]*[\)\]]"#, #"\s+-\s+.*$"#], from: plainTitle(title))
        return key(base.trimmingCharacters(in: .whitespaces).isEmpty ? title : base)
    }

    /// The whole name and each of the people in it, so "A & B" also matches "A".
    static func artistKeys(_ name: String) -> Set<String> {
        let separator = #"\s*(?:,|&|\bfeat\.|\bft\.|\bfeaturing\b|\bwith\b|\s+x\s+)\s*"#
        let parts = name
            .replacingOccurrences(of: separator, with: "\n", options: [.regularExpression, .caseInsensitive])
            .components(separatedBy: "\n")
        return Set(([name] + parts).compactMap { part in
            var result = key(part)
            if result.hasPrefix("the ") { result.removeFirst(4) }
            return result.isEmpty ? nil : result
        })
    }

    /// Lowercase words without punctuation. Accents come off Latin letters only: in Thai,
    /// Japanese and other scripts the combining marks tell words apart.
    private static func key(_ text: String) -> String {
        var folded = String.UnicodeScalarView()
        var afterLatinLetter = false
        for scalar in text.decomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            if afterLatinLetter, (0x0300...0x036F).contains(scalar.value) { continue }
            afterLatinLetter = ("a"..."z").contains(scalar)
            folded.append(scalar)
        }
        let words = String(folded)
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: #"['’‘]"#, with: "", options: .regularExpression)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        // A title like "?" is all punctuation and must still only equal itself.
        return words.isEmpty ? text.trimmingCharacters(in: .whitespaces) : words
    }

    private static func remove(_ patterns: [String], from text: String) -> String {
        patterns.reduce(text) {
            $0.replacingOccurrences(of: $1, with: "", options: [.regularExpression, .caseInsensitive])
        }
    }
}
