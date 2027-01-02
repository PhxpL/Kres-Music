import Foundation

public struct MoodCategory: Sendable, Hashable {
    public let title: String
    public let browseId: String
    public let params: String?

    public init(title: String, browseId: String, params: String?) {
        self.title = title
        self.browseId = browseId
        self.params = params
    }
}

/// Rows for a Home page without an end.
///
/// YouTube Music's own Home stops after a few pages. From there the rows alternate between mixes
/// that start from songs the listener likes and playlists from different moods and genres. Songs
/// already shown start the later mixes, so there is always a next row, and nothing appears twice.
public actor HomeFeed {
    public struct Source: Sendable {
        /// Home from its start, or the page behind a token.
        public let page: @Sendable (_ token: String?) async throws -> (sections: [HomeSection], next: String?)
        public let moods: @Sendable () async throws -> [MoodCategory]
        public let moodRows: @Sendable (MoodCategory) async throws -> [HomeSection]
        public let mix: @Sendable (Track) async throws -> [Track]

        public init(
            page: @escaping @Sendable (_ token: String?) async throws -> (sections: [HomeSection], next: String?),
            moods: @escaping @Sendable () async throws -> [MoodCategory],
            moodRows: @escaping @Sendable (MoodCategory) async throws -> [HomeSection],
            mix: @escaping @Sendable (Track) async throws -> [Track]
        ) {
            self.page = page
            self.moods = moods
            self.moodRows = moodRows
            self.mix = mix
        }

        public static let youTubeMusic = Source(
            page: { try await InnerTubeClient.shared.homePage(token: $0) },
            moods: { try await InnerTubeClient.shared.moods() },
            moodRows: { try await InnerTubeClient.shared.moodSections($0) },
            mix: { try await InnerTubeClient.shared.nextQueue(videoId: $0.id, playlistId: "RDAMVM\($0.id)").tracks }
        )
    }

    /// A row with fewer new items than this is not worth showing.
    private static let shortestRow = 4
    private static let longestRow = 24
    private static let mixesPerRound = 2
    private static let moodsPerRound = 2
    /// Rounds without a single new row before giving up.
    private static let patience = 5

    private let source: Source
    private let order: @Sendable ([MoodCategory]) -> [MoodCategory]
    private let loadFavorites: (@Sendable () async -> [Track])?

    private var nextPage: String?
    private var shownItems = Set<String>()
    private var favorites: [Track]
    private var hasLoadedFavorites: Bool
    private var favoritesTask: Task<[Track], Never>?
    private var favoritesTaskID: UInt64 = 0
    /// Songs already on the page, the newest last.
    private var shownSongs: [Track] = []
    private var usedSeeds = Set<String>()
    private var usedArtists = Set<String>()
    /// Nil until they are needed.
    private var unopenedMoods: [MoodCategory]?
    private var waitingRows: [HomeSection] = []

    public init(
        source: Source = .youTubeMusic,
        favorites: [Track] = [],
        order: @escaping @Sendable ([MoodCategory]) -> [MoodCategory] = { $0.shuffled() }
    ) {
        self.source = source
        self.loadFavorites = nil
        self.favorites = favorites
        self.hasLoadedFavorites = true
        self.order = order
    }

    public init(
        source: Source = .youTubeMusic,
        lazyFavorites: @escaping @Sendable () async -> [Track],
        order: @escaping @Sendable ([MoodCategory]) -> [MoodCategory] = { $0.shuffled() }
    ) {
        self.source = source
        self.loadFavorites = lazyFavorites
        self.favorites = []
        self.hasLoadedFavorites = false
        self.order = order
    }

    public func start() async throws -> [HomeSection] {
        let page = try await source.page(nil)
        nextPage = page.next
        page.sections.forEach(remember)
        return page.sections
    }

    /// The next rows. Empty only when neither YouTube nor any mix has something new.
    public func more() async throws -> [HomeSection] {
        while let token = nextPage {
            let page = try await source.page(token)
            nextPage = page.next == token ? nil : page.next
            let rows = page.sections.compactMap(newRow)
            if !rows.isEmpty { return rows }
        }
        for _ in 0..<Self.patience {
            let rows = try await inventRows()
            if !rows.isEmpty { return rows }
        }
        return []
    }

    // MARK: - Rows beyond YouTube's Home

    private func ensureFavoritesLoaded() async {
        guard !hasLoadedFavorites, let loadFavorites else { return }
        if let existingTask = favoritesTask {
            let loaded = await existingTask.value
            guard !Task.isCancelled else { return }
            if !hasLoadedFavorites {
                favorites = loaded.filter { !usedSeeds.contains($0.id) }
                hasLoadedFavorites = true
            }
            return
        }
        favoritesTaskID &+= 1
        let taskID = favoritesTaskID
        let task = Task { await loadFavorites() }
        favoritesTask = task
        let loaded = await task.value
        if favoritesTaskID == taskID {
            favoritesTask = nil
        }
        guard !Task.isCancelled else { return }
        if !hasLoadedFavorites {
            favorites = loaded.filter { !usedSeeds.contains($0.id) }
            hasLoadedFavorites = true
        }
    }

    private func inventRows() async throws -> [HomeSection] {
        if unopenedMoods == nil { unopenedMoods = order(try await source.moods()) }
        await ensureFavoritesLoaded()
        try Task.checkCancellation()
        let seeds = takeSeeds(Self.mixesPerRound)
        let moods = takeMoods(Self.moodsPerRound)

        let fetched = await withTaskGroup(of: (Int, Result<[HomeSection], Error>).self) { [source] group in
            for (index, seed) in seeds.enumerated() {
                group.addTask {
                    // Mixes and moods take turns on the page.
                    (index * 2, await Result.catching {
                        let songs = try await source.mix(seed).filter { $0.id != seed.id }
                        let title = String(localized: "More like \(seed.title)")
                        return [HomeSection(title: title, items: songs.map(HomeItem.track))]
                    })
                }
            }
            for (index, mood) in moods.enumerated() {
                group.addTask {
                    (index * 2 + 1, await Result.catching {
                        try await source.moodRows(mood).map { row in
                            HomeSection(title: "\(mood.title) · \(row.title)", items: row.items)
                        }
                    })
                }
            }
            var results: [(Int, Result<[HomeSection], Error>)] = []
            for await result in group { results.append(result) }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }

        // One failed request is no reason to stop, but when all fail the listener should know.
        if !fetched.isEmpty, fetched.allSatisfy({ (try? $0.get()) == nil }), let first = fetched.first {
            unopenedMoods?.append(contentsOf: moods)
            seeds.forEach { usedSeeds.remove($0.id) }
            _ = try first.get()
        }

        var rows: [HomeSection] = []
        for sections in fetched.compactMap({ try? $0.get() }) {
            if let first = sections.first, let row = newRow(first) { rows.append(row) }
            // The rest of a mood waits, so that neighbouring rows differ.
            waitingRows += sections.dropFirst()
        }
        if moods.isEmpty {
            for _ in 0..<Self.moodsPerRound where !waitingRows.isEmpty {
                if let row = newRow(waitingRows.removeFirst()) { rows.append(row) }
            }
        }
        return rows
    }

    private func takeMoods(_ count: Int) -> [MoodCategory] {
        let taken = Array(unopenedMoods?.prefix(count) ?? [])
        unopenedMoods?.removeFirst(taken.count)
        return taken
    }

    /// Favourites first, then songs from the page, preferring artists that had no mix yet.
    private func takeSeeds(_ count: Int) -> [Track] {
        var seeds: [Track] = []
        while seeds.count < count {
            let candidates = [favorites, shownSongs].lazy.flatMap(\.self).filter { !self.usedSeeds.contains($0.id) }
            let newArtist = candidates.first { !self.usedArtists.contains($0.artistDisplay) }
            guard let seed = newArtist ?? candidates.first else { break }
            usedSeeds.insert(seed.id)
            usedArtists.insert(seed.artistDisplay)
            seeds.append(seed)
        }
        favorites.removeAll { usedSeeds.contains($0.id) }
        return seeds
    }

    // MARK: - No repeats

    private func newRow(_ section: HomeSection) -> HomeSection? {
        var inRow = Set<String>()
        let items = section.items
            .filter { !shownItems.contains($0.id) && inRow.insert($0.id).inserted }
            .prefix(Self.longestRow)
        guard items.count >= Self.shortestRow else { return nil }
        let row = HomeSection(id: section.id, title: section.title, items: Array(items))
        remember(row)
        return row
    }

    private func remember(_ section: HomeSection) {
        for item in section.items where shownItems.insert(item.id).inserted {
            if case .track(let track) = item { shownSongs.append(track) }
        }
        shownSongs.removeAll { usedSeeds.contains($0.id) }
    }
}

private extension Result where Failure == Error {
    static func catching(_ work: () async throws -> Success) async -> Result {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
}
