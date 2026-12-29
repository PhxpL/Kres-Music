import Foundation
import RushCore

extension AppState {
    static let dislikedStorageKey = "rush.dislikedTrackIds"

    var activeChannel: YouTubeChannel? {
        accountInfo?.activeChannel
    }

    func isPlaylistPinned(_ playlistId: String) -> Bool {
        pinnedPlaylistIds.contains(playlistId)
    }

    func togglePinPlaylist(_ playlist: PlaylistSummary) {
        if let idx = pinnedPlaylistIds.firstIndex(of: playlist.id) {
            pinnedPlaylistIds.remove(at: idx)
        } else {
            pinnedPlaylistIds.insert(playlist.id, at: 0)
        }
    }

    func rebuildPlaylistCaches() {
        rebuildSidebarPlaylistCache()
        rebuildSortedPlaylistsCache()
    }

    func rebuildSidebarPlaylistCache() {
        let byId = Dictionary(userPlaylists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pinnedSet = Set(pinnedPlaylistIds)
        let pinned = pinnedPlaylistIds.compactMap { byId[$0] }
        let rest = userPlaylists.filter { !pinnedSet.contains($0.id) }
        orderedSidebarPlaylists = pinned + rest
    }

    func rebuildSortedPlaylistsCache() {
        switch librarySortMode {
        case .defaultOrder:
            sortedUserPlaylists = userPlaylists
        case .titleAZ:
            sortedUserPlaylists = userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .titleZA:
            sortedUserPlaylists = userPlaylists.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }

    // MARK: - Collection & Artist Details

    func loadCollectionDetail(_ summary: PlaylistSummary) {
        if isLoadingPlaylist && loadingPlaylistId == summary.browseId { return }
        collectionTask?.cancel()
        activePlaylistDetail = nil
        loadingPlaylistId = summary.browseId
        isLoadingPlaylist = true
        collectionTask = Task {
            defer {
                if !Task.isCancelled {
                    isLoadingPlaylist = false
                    loadingPlaylistId = nil
                }
            }
            if let detail = try? await InnerTubeClient.shared.browsePlaylist(id: summary.browseId),
               !Task.isCancelled {
                activePlaylistDetail = detail
                isLoadingPlaylist = false
                loadingPlaylistId = nil
                let urls = detail.tracks.prefix(20).compactMap(\.mediumArtworkURL)
                async let artwork: Void = ImageCache.shared.prefetch(urls: urls, maxPixelSize: 128)
                _ = await InnerTubeClient.shared.loadRemainingPages(of: detail) { grown in
                    await MainActor.run {
                        if !Task.isCancelled { self.activePlaylistDetail = grown }
                    }
                }
                await artwork
            }
        }
    }

    func loadArtistDetail(_ summary: PlaylistSummary) {
        if isLoadingArtist && loadingArtistId == summary.browseId { return }
        artistTask?.cancel()
        activeArtistData = nil
        loadingArtistId = summary.browseId
        isLoadingArtist = true
        artistTask = Task {
            defer {
                if !Task.isCancelled {
                    isLoadingArtist = false
                    loadingArtistId = nil
                }
            }
            async let detailReq = InnerTubeClient.shared.browsePlaylist(id: summary.browseId)
            async let albumsReq = InnerTubeClient.shared.search(query: summary.title, filter: .albums)
            let detail = (try? await detailReq) ?? PlaylistDetail(
                id: summary.browseId,
                title: summary.title,
                subtitle: summary.subtitle,
                artworkURL: summary.artworkURL
            )
            let albums = (try? await albumsReq)?.albums ?? []
            guard !Task.isCancelled else { return }
            activeArtistData = ArtistPageData(summary: summary, detail: detail, albums: albums)
            let trackURLs = detail.tracks.prefix(16).compactMap(\.mediumArtworkURL)
            let albumURLs = albums.prefix(8).compactMap(\.highResArtworkURL)
            await ImageCache.shared.prefetch(urls: trackURLs, maxPixelSize: 128)
            await ImageCache.shared.prefetch(urls: albumURLs, maxPixelSize: 512)
        }
    }

    // MARK: - Browse & Library

    func loadHome(force: Bool = false) async {
        if !force && (!homeSections.isEmpty || isLoadingHome) { return }
        isLoadingHome = true
        defer {
            isLoadingHome = false
            hasLoadedHome = true
        }
        let feed = HomeFeed(favorites: await songsToStartMixes())
        guard let sections = try? await feed.start() else { return }
        homeFeed = feed
        homeMoreTask?.cancel()
        homeMoreTask = nil
        homeMoreState = .ready
        homeSections = sections
        await prefetchCovers(of: sections)
    }

    /// Adds the next rows to Home. Safe to call often; the view does so near the end of the page.
    func loadMoreHome() {
        guard let feed = homeFeed, homeMoreTask == nil, homeMoreState != .finished else { return }
        homeMoreState = .ready
        homeMoreTask = Task {
            do {
                let rows = try await feed.more()
                guard !Task.isCancelled else { return }
                homeMoreTask = nil
                homeSections += rows
                if rows.isEmpty { homeMoreState = .finished }
                await prefetchCovers(of: rows)
            } catch {
                guard !Task.isCancelled else { return }
                homeMoreTask = nil
                homeMoreState = .failed
            }
        }
    }

    /// Liked songs and the ones played most, in a new order each time. A Private Session uses neither.
    private func songsToStartMixes() async -> [Track] {
        guard !isPrivateSession else { return [] }
        let played = await RustCoreBridge.shared.computeReplayAsync(days: 30)?.topTracks ?? []
        let mostPlayed = played.filter { $0.key.count == 11 }.map {
            Track(id: $0.key, title: $0.label, artists: $0.subtitle.map { [ArtistRef(name: $0)] } ?? [])
        }
        return Array((mostPlayed + (likedPlaylist?.tracks.prefix(60) ?? [])).shuffled().prefix(30))
    }

    private func prefetchCovers(of sections: [HomeSection]) async {
        let urls = Array(sections.prefix(4).flatMap { $0.items.prefix(6).compactMap(\.artworkURL) }.prefix(16))
        await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 320, maxConcurrent: 2)
    }

    func loadExplore(force: Bool = false) async {
        if !force && (!exploreSections.isEmpty || isLoadingExplore) { return }
        isLoadingExplore = true
        defer {
            isLoadingExplore = false
            hasLoadedExplore = true
        }
        if let sections = try? await InnerTubeClient.shared.explore() {
            exploreSections = sections
            let urls = Array(sections.prefix(4).flatMap { $0.items.prefix(6).compactMap(\.artworkURL) }.prefix(16))
            await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 512)
        }
    }

    /// Loads playlists and the first page of Liked Music; `libraryPagingTask` fetches the rest.
    func loadUserLibrary() async {
        libraryPagingTask?.cancel()
        libraryPagingTask = nil
        libraryLoadID += 1
        let loadID = libraryLoadID
        isLoadingLibrary = true
        defer {
            if loadID == libraryLoadID { isLoadingLibrary = false }
        }

        let signedIn = await YouTubeAuthManager.shared.isSignedIn
        let account = await YouTubeAuthManager.shared.accountInfo()
        guard loadID == libraryLoadID else { return }
        isSignedIn = signedIn
        let owner = signedIn ? account.map { "\($0.id)/\($0.activeChannelId ?? "")" } : nil
        if owner == nil || owner != libraryOwner {
            userPlaylists = []
            likedPlaylist = nil
            likedTrackIds = []
            libraryOwner = owner
        }
        guard signedIn else { return }
        likeChangesSinceLoad = [:]

        async let playlistsRequest = InnerTubeClient.shared.userPlaylists()
        async let likedRequest = InnerTubeClient.shared.likedMusic()
        let playlists = try? await playlistsRequest
        let liked = try? await likedRequest
        guard loadID == libraryLoadID else { return }

        if let playlists { userPlaylists = playlists }
        if let liked {
            showLikedMusic(liked, loadID: loadID)
            libraryPagingTask = Task {
                _ = await InnerTubeClient.shared.loadRemainingPages(of: liked) { grown in
                    await self.showLikedMusic(grown, loadID: loadID)
                }
            }
        }
        let urls = userPlaylists.prefix(12).compactMap(\.highResArtworkURL)
        await ImageCache.shared.prefetch(urls: urls, maxPixelSize: 512)
    }

    private func showLikedMusic(_ detail: PlaylistDetail, loadID: Int) {
        guard loadID == libraryLoadID else { return }
        let isComplete = detail.continuation == nil
        if isComplete || detail.tracks.count >= (likedPlaylist?.tracks.count ?? 0) {
            likedPlaylist = detail
        }
        likedTrackIds = LikedSongs.merge(
            loaded: Set(detail.tracks.map(\.id)),
            isComplete: isComplete,
            previous: likedTrackIds,
            changedWhileLoading: likeChangesSinceLoad
        )
    }

    /// Refreshes whichever page is currently visible (triggered by Cmd+R or pull-to-refresh).
    func refreshCurrentPage() {
        switch selectedDestination {
        case .home: Task { await loadHome(force: true) }
        case .explore: Task { await loadExplore(force: true) }
        case .search:
            let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { performImmediateSearch() }
        case .library, .likedMusic: Task { await loadUserLibrary() }
        case .downloads, .localLibrary, .mediaServer, .replay: rustLibraryRefreshToken &+= 1
        case .party: Task { await refreshPartyNetwork() }
        case .playlist(let summary), .album(let summary): loadCollectionDetail(summary)
        case .artist(let summary): loadArtistDetail(summary)
        }
    }

    // MARK: - Likes & Dislikes

    func isTrackDisliked(_ trackId: String) -> Bool {
        dislikedTrackIds.contains(trackId)
    }

    func toggleDislike(track: Track) {
        let nowDisliked: Bool
        if dislikedTrackIds.contains(track.id) {
            dislikedTrackIds.remove(track.id)
            nowDisliked = false
        } else {
            dislikedTrackIds.insert(track.id)
            nowDisliked = true
        }
        UserDefaults.standard.set(Array(dislikedTrackIds).sorted(), forKey: Self.dislikedStorageKey)
        if nowDisliked, !track.isLocalFile, !track.isSubsonicTrack, isSignedIn {
            Task {
                try? await InnerTubeClient.shared.setLikeStatus(videoId: track.id, status: .dislike)
            }
        }
    }

    func isTrackLiked(_ trackId: String) -> Bool {
        likedTrackIds.contains(trackId)
    }

    func toggleLike(track: Track) {
        guard !track.isLocalFile, !track.isSubsonicTrack else { return }
        guard isSignedIn else {
            showLoginSheet = true
            return
        }
        let currentlyLiked = likedTrackIds.contains(track.id)
        if currentlyLiked { likedTrackIds.remove(track.id) } else { likedTrackIds.insert(track.id) }
        likeChangesSinceLoad[track.id] = !currentlyLiked
        NowPlayingBridge.shared.updateLiked(!currentlyLiked)
        pushRemoteState()
        Task {
            do {
                try await InnerTubeClient.shared.setLikeStatus(
                    videoId: track.id,
                    status: currentlyLiked ? .indifferent : .like
                )
            } catch {
                if currentlyLiked { likedTrackIds.insert(track.id) } else { likedTrackIds.remove(track.id) }
                likeChangesSinceLoad[track.id] = currentlyLiked
                NowPlayingBridge.shared.updateLiked(currentlyLiked)
                pushRemoteState()
            }
        }
    }

    // MARK: - Search

    func updateSearchQuery(_ query: String) {
        guard query != searchQuery else { return }
        searchQuery = query
        searchTask?.cancel()
        searchError = nil
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = SearchResults()
            areSearchResultsStale = false
            searchSuggestions = []
            myMatches = []
            isSearching = false
            return
        }
        myMatches = songIndex.matches(trimmed)
        searchSuggestions = SearchRanking.suggestions(for: trimmed, uses: searchUses, online: [])
        let cached = showCachedResults(for: trimmed)
        isSearching = !cached
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            async let online = InnerTubeClient.shared.searchSuggestions(query: trimmed)
            if !cached { await loadSearchResults(for: trimmed) }
            let fetched = (try? await online) ?? []
            guard !Task.isCancelled else { return }
            searchSuggestions = SearchRanking.suggestions(for: trimmed, uses: searchUses, online: fetched)
        }
    }

    func performImmediateSearch(_ query: String? = nil) {
        if let query, query != searchQuery { searchQuery = query }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        addRecentSearch(trimmed)
        searchTask?.cancel()
        searchSuggestions = []
        searchError = nil
        myMatches = songIndex.matches(trimmed)
        _ = showCachedResults(for: trimmed)
        isSearching = true
        searchTask = Task { await loadSearchResults(for: trimmed) }
    }

    private func searchKey(_ query: String) -> String {
        "\(searchFilter.rawValue)\n\(query.lowercased())"
    }

    private func showCachedResults(for query: String) -> Bool {
        guard let cached = searchCache[searchKey(query)] else {
            areSearchResultsStale = !searchResults.isEmpty
            return false
        }
        searchResults = cached
        areSearchResultsStale = false
        return true
    }

    private func loadSearchResults(for query: String) async {
        let key = searchKey(query)
        defer { if !Task.isCancelled { isSearching = false } }
        do {
            let found = try await InnerTubeClient.shared.search(query: query, filter: searchFilter)
            guard !Task.isCancelled else { return }
            let res = SearchResults(
                tracks: SearchRanking.reordered(found.tracks, for: query, scores: songIndex.scores),
                albums: found.albums, playlists: found.playlists, artists: found.artists
            )
            searchResults = res
            areSearchResultsStale = false
            searchError = nil
            searchCache[key] = res
            searchCacheOrder.removeAll { $0 == key }
            searchCacheOrder.append(key)
            if searchCacheOrder.count > 20 { searchCache[searchCacheOrder.removeFirst()] = nil }
            await ImageCache.shared.prefetch(urls: res.tracks.prefix(12).compactMap(\.mediumArtworkURL), maxPixelSize: 128)
            await ImageCache.shared.prefetch(urls: res.albums.prefix(6).compactMap(\.highResArtworkURL), maxPixelSize: 512)
        } catch {
            guard !Task.isCancelled else { return }
            searchResults = SearchResults()
            areSearchResultsStale = false
            searchError = error.localizedDescription
        }
    }

    func refreshSongIndex() async {
        let plays = await RustCoreBridge.shared.recentPlaysAsync()
        let downloads = await RustCoreBridge.shared.listDownloadsAsync()
        let liked = likedPlaylist?.tracks ?? []
        let downloaded = downloads.filter { $0.trackId.count == 11 }.map {
            Self.knownSong(id: $0.trackId, title: $0.title, artist: nil, artists: $0.artistsJson)
        }
        let played = plays.filter { $0.trackId.count == 11 }
        songIndex = SongIndex(
            songs: liked + downloaded + played.map {
                Self.knownSong(id: $0.trackId, title: $0.title, artist: $0.artist, artists: nil)
            },
            plays: played.map { ($0.trackId, Date(timeIntervalSince1970: TimeInterval($0.startedAt))) },
            liked: likedTrackIds
        )
        myMatches = songIndex.matches(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func knownSong(id: String, title: String, artist: String?, artists json: String?) -> Track {
        let names = json.flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) }
            ?? json.flatMap { try? JSONDecoder().decode([ArtistRef].self, from: Data($0.utf8)).map(\.name) }
            ?? artist.map { [$0] } ?? []
        return Track(
            id: id, title: title, artists: names.map { ArtistRef(name: $0) },
            artworkURL: URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
        )
    }

    func addRecentSearch(_ query: String) {
        guard !isPrivateSession else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > 12 { recentSearches = Array(recentSearches.prefix(12)) }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")

        let kept = searchUses.keys.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? trimmed
        searchUses[kept] = Array(((searchUses[kept] ?? []) + [Date()]).suffix(20))
        if searchUses.count > 100,
           let oldest = searchUses.min(by: { ($0.value.last ?? .distantPast) < ($1.value.last ?? .distantPast) }) {
            searchUses[oldest.key] = nil
        }
        UserDefaults.standard.set(searchUses, forKey: "rush.searchUses")
    }

    func removeRecentSearch(_ query: String) {
        recentSearches.removeAll { $0 == query }
        UserDefaults.standard.set(recentSearches, forKey: "rush.recentSearches")
        searchUses = searchUses.filter { $0.key.caseInsensitiveCompare(query) != .orderedSame }
        UserDefaults.standard.set(searchUses, forKey: "rush.searchUses")
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
        UserDefaults.standard.removeObject(forKey: "rush.recentSearches")
        searchUses = [:]
        UserDefaults.standard.removeObject(forKey: "rush.searchUses")
    }
}
