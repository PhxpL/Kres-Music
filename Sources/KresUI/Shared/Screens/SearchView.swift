import RushCore
import SwiftUI

/// Tracks the last snapshot used to build `AppState.songIndex` so revisiting Search
/// does not re-query Rust SQLite or rebuild the index when nothing changed.
@MainActor
private enum SearchIndexSync {
    struct Key: Equatable {
        let token: Int
        let likedCount: Int
        let signedIn: Bool
        let owner: String
    }

    static var lastKey: Key?
}

struct SearchView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @FocusState private var searchFieldFocused: Bool

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    private var hasSongColor: Bool {
        appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled
    }

    private var songIndexSyncKey: SearchIndexSync.Key {
        let owner = appState.accountInfo.map { "\($0.id)/\($0.activeChannelId ?? "")" } ?? ""
        return SearchIndexSync.Key(
            token: appState.rustLibraryRefreshToken,
            likedCount: appState.likedTrackIds.count,
            signedIn: appState.isSignedIn,
            owner: owner
        )
    }

    var body: some View {
        @Bindable var state = appState

        RushPullToRefreshScrollView(
            // With nothing to show yet, the page has its own spinner.
            isRefreshing: appState.isSearching && !appState.searchResults.isEmpty,
            onRefresh: {
                if !state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    appState.performImmediateSearch()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 22) {
                // Header, Idle-Now-Playing-Matched Liquid Glass Search Input & Filter Pills
                VStack(alignment: .leading, spacing: 14) {
                    Text("Search")
                        .font(RushTheme.pageTitle(28))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)

                    VStack(alignment: .leading, spacing: 12) {
                        let searchShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))

                            TextField(
                                "Songs, albums, artists, or music links…",
                                text: Binding(
                                    get: { appState.searchQuery },
                                    set: { appState.updateSearchQuery($0) }
                                )
                            )
                                .textFieldStyle(.plain)
                                .font(.kres(15, weight: .regular))
                                .foregroundStyle(.white)
                                .focused($searchFieldFocused)
                                .submitLabel(.search)
                                .onSubmit {
                                    appState.performImmediateSearch()
                                }

                            if !state.searchQuery.isEmpty {
                                Button {
                                    appState.updateSearchQuery("")
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white.opacity(0.76))
                                        .frame(minWidth: 24, minHeight: 24)
                                        .contentShape(Rectangle())
                                        .fingerSized()
                                }
                                .buttonStyle(RushPressStyle())
                                .iconHelp("Clear Search")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        // The whole box takes the tap, not only the line of text.
                        .contentShape(searchShape)
                        .onTapGesture { searchFieldFocused = true }
                        .rustGlassMaterial(
                            hasSongColor ? .regular : .clear,
                            in: searchShape,
                            tint: hasSongColor ? appState.palette.subtleGlassTint : nil,
                            interactive: false,
                            reduceTransparency: reduceTransparency,
                            castsShadow: false
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            GlassEffectContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    ForEach(SearchFilter.allCases) { filter in
                                        let selected = state.searchFilter == filter
                                        Button {
                                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                                state.searchFilter = filter
                                            }
                                            if !state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                                appState.performImmediateSearch()
                                            }
                                        } label: {
                                            Text(LocalizedStringKey(filter.rawValue))
                                                .font(.kres(12, weight: selected ? .semibold : .medium))
                                                .foregroundStyle(selected ? appState.onAccent : .white.opacity(0.84))
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, SystemDevice.isTouch ? 9 : 7)
                                                .background {
                                                    if selected {
                                                        Capsule()
                                                            .fill(
                                                                hasSongColor
                                                                    ? appState.accentFill
                                                                    : Color.white.opacity(0.22)
                                                            )
                                                            .overlay {
                                                                Capsule()
                                                                    .strokeBorder(Color.white.opacity(0.38), lineWidth: 0.7)
                                                            }
                                                    }
                                                }
                                                .rustGlassMaterial(
                                                    hasSongColor ? .regular : .clear,
                                                    in: Capsule(),
                                                    tint: selected
                                                        ? (hasSongColor ? appState.accent.opacity(0.28) : Color.white.opacity(0.10))
                                                        : (hasSongColor ? appState.palette.subtleGlassTint : nil),
                                                    interactive: false,
                                                    reduceTransparency: reduceTransparency,
                                                    castsShadow: false
                                                )
                                                .contentShape(Capsule())
                                        }
                                        .buttonStyle(RushPressStyle())
                                        .accessibilityAddTraits(selected ? .isSelected : [])
                                    }
                                }
                                .padding(.vertical, SystemDevice.isTouch ? 5 : 2)
                            }
                        }
                        // A chip that runs past the gutter shows up to the edge of the page.
                        .scrollClipDisabled()
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)

                let trimmedQuery = state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)

                if trimmedQuery.isEmpty {
                    recentSearchesSection
                } else {
                    if !appState.searchSuggestions.isEmpty {
                        suggestionsSection
                    }

                    if !appState.myMatches.isEmpty, appState.searchFilter == .all || appState.searchFilter == .songs {
                        mySongsSection
                    }

                    if let banner = appState.resolvedLinkBanner, !appState.searchResults.isEmpty {
                        Label(banner, systemImage: "link")
                            .font(.kres(12, weight: .medium))
                            .foregroundStyle(appState.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(appState.accent.opacity(0.14), in: Capsule())
                            .padding(.horizontal, RushTheme.pageGutter)
                    }

                    if appState.isSearching && appState.searchResults.isEmpty {
                        ProgressView("Searching YouTube Music…")
                            .frame(maxWidth: .infinity, minHeight: 220)
                    } else if let searchError = appState.searchError, appState.searchResults.isEmpty {
                        ContentUnavailableView {
                            Label("Couldn't Search", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(searchError)
                        } actions: {
                            Button("Try Again") {
                                appState.performImmediateSearch()
                            }
                            .buttonStyle(.rush)
                        }
                        .readableNotice()
                        .frame(maxWidth: .infinity, minHeight: 220)
                    } else if appState.searchResults.isEmpty && !appState.isSearching && appState.myMatches.isEmpty {
                        ContentUnavailableView(
                            "No Results",
                            systemImage: "magnifyingglass",
                            description: Text("Try a different song, artist, or album title.")
                        )
                        .readableNotice()
                        .frame(maxWidth: .infinity, minHeight: 220)
                    } else {
                        resultsSections
                            .opacity(appState.areSearchResultsStale ? 0.5 : 1)
                    }
                }
            }
            .padding(.bottom, 36)
        }
        .background(Color.clear)
        // A phone's keyboard would cover the recent searches, so only a Mac starts in the field.
        .task { if !SystemDevice.isTouch { searchFieldFocused = true } }
        .task(id: songIndexSyncKey) {
            let key = songIndexSyncKey
            guard SearchIndexSync.lastKey != key else { return }
            await appState.refreshSongIndex()
            guard !Task.isCancelled else { return }
            SearchIndexSync.lastKey = key
        }
        .onChange(of: appState.searchFocusRequest) {
            if !SystemDevice.isTouch { searchFieldFocused = true }
        }
    }

    /// Rows are content, so they get a light fill and no glass. The song's color shows through it,
    /// as on the cards in Settings.
    private func searchSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return shape
            .fill(reduceTransparency ? RushTheme.elevatedSurface : RushTheme.insetFill)
            .overlay { shape.strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth) }
    }

    @ViewBuilder
    private var recentSearchesSection: some View {
        if appState.recentSearches.isEmpty {
            ContentUnavailableView(
                "Search YouTube Music",
                systemImage: "magnifyingglass",
                description: Text("Find songs, albums, artists, and playlists, or type a line you remember from the lyrics.")
            )
            .readableNotice()
            .frame(maxWidth: .infinity, minHeight: 280)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Recent Searches")
                        .font(RushTheme.sectionTitle(18))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Clear") {
                        appState.clearRecentSearches()
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }
                .padding(.horizontal, RushTheme.pageGutter)

                Text("Forgot the title? Type a line you remember from the lyrics.")
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .padding(.horizontal, RushTheme.pageGutter)

                VStack(spacing: 0) {
                    ForEach(Array(appState.recentSearches.enumerated()), id: \.element) { idx, query in
                        recentSearchRow(query, showHairline: idx < appState.recentSearches.count - 1)
                    }
                }
                .background {
                    searchSurface(cornerRadius: 12)
                }
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }

    private func recentSearchRow(_ query: String, showHairline: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    appState.performImmediateSearch(query)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(query)
                            .font(.kres(14, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.99))

                Button {
                    appState.removeRecentSearch(query)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                        .fingerSized()
                }
                .buttonStyle(RushPressStyle())
                .iconHelp("Remove")
                .accessibilityValue(query)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if showHairline {
                RushHairline()
                    .padding(.leading, 40)
            }
        }
    }

    private var mySongsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("In Your Music")
                .font(RushTheme.sectionTitle(20))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            LazyVStack(spacing: 0) {
                ForEach(Array(appState.myMatches.enumerated()), id: \.element.id) { idx, track in
                    TrackRowView(
                        track: track,
                        queue: appState.myMatches,
                        index: nil,
                        showZebra: true,
                        showHairline: idx < appState.myMatches.count - 1
                    )
                }
            }
            .padding(.horizontal, 12)
        }
    }

    /// YouTube's songs, without the ones already listed as yours.
    private var onlineTracks: [Track] {
        let mine = Set(appState.searchFilter == .all || appState.searchFilter == .songs ? appState.myMatches.map(\.id) : [])
        return appState.searchResults.tracks.filter { !mine.contains($0.id) }
    }

    private var suggestionsSection: some View {
        let visibleSuggestions = Array(appState.searchSuggestions.prefix(4))
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(visibleSuggestions.enumerated()), id: \.element) { idx, suggestion in
                suggestionRow(suggestion, showHairline: idx < visibleSuggestions.count - 1)
            }
        }
        .background {
            searchSurface(cornerRadius: 12)
        }
        .padding(.horizontal, RushTheme.pageGutter)
    }

    private func suggestionRow(_ suggestion: String, showHairline: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    appState.performImmediateSearch(suggestion)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.65))
                        Text(suggestion)
                            .font(.kres(13, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RushPressStyle(pressedScale: 0.99))

                Button {
                    appState.updateSearchQuery(suggestion)
                } label: {
                    Image(systemName: "arrow.up.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                        .fingerSized()
                }
                .buttonStyle(RushPressStyle())
                .iconHelp("Fill search field")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            if showHairline {
                RushHairline()
                    .padding(.leading, 36)
            }
        }
    }

    @ViewBuilder
    private var resultsSections: some View {
        if appState.searchFilter == .all,
           let topTrack = SearchRanking.topResult(
               for: appState.searchQuery, mine: appState.myMatches, online: appState.searchResults.tracks
           ) {
            topResultCard(track: topTrack)
                .padding(.horizontal, RushTheme.pageGutter)
        }

        let online = onlineTracks
        if !online.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Songs")
                    .font(RushTheme.sectionTitle(20))
                    .accessibilityAddTraits(.isHeader)
                    .foregroundStyle(.white)
                    .padding(.horizontal, RushTheme.pageGutter)

                LazyVStack(spacing: 0) {
                    ForEach(Array(online.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(
                            track: track,
                            queue: online,
                            index: nil,
                            showZebra: true,
                            showHairline: idx < online.count - 1
                        )
                    }
                }
                .padding(.horizontal, 12)
            }
        }

        if !appState.searchResults.artists.isEmpty {
            SearchArtistCarousel(artists: appState.searchResults.artists)
        }

        if !appState.searchResults.albums.isEmpty {
            SearchSummaryCarousel(title: "Albums", items: appState.searchResults.albums)
        }

        if !appState.searchResults.playlists.isEmpty {
            SearchSummaryCarousel(title: "Playlists", items: appState.searchResults.playlists)
        }
    }

    private func topResultCard(track: Track) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top Result")
                .font(RushTheme.sectionTitle(20))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    topResultSong(track)
                    topResultButtons(track)
                }
                // A phone has no room for the buttons beside the title.
                VStack(alignment: .leading, spacing: 12) {
                    topResultSong(track)
                    topResultButtons(track)
                }
            }
            .padding(14)
            .background {
                searchSurface(cornerRadius: 20)
            }
        }
    }

    private func topResultSong(_ track: Track) -> some View {
        HStack(spacing: 16) {
            ArtworkImage(url: track.mediumArtworkURL ?? track.highResArtworkURL, cornerRadius: 10, targetSize: 76)
                .frame(width: 76, height: 76)
                .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.kres(18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("Song • \(track.artistDisplay)")
                    .font(.kres(13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }
            // A long title is cut short before the buttons move.
            .frame(idealWidth: 60, maxWidth: .infinity, alignment: .leading)
        }
    }

    private func topResultButtons(_ track: Track) -> some View {
        HStack(spacing: 8) {
            Button("Play", systemImage: "play.fill") {
                // Your own songs can be on top too, and those are not in YouTube's list.
                let online = appState.searchResults.tracks
                let isListed = online.contains { $0.id == track.id }
                appState.engine.play(track: track, inQueue: isListed ? online : [track] + online)
            }
            .buttonStyle(.rushProminent)
            .iconHelp("Play Top Result")

            Button("Play Next", systemImage: "text.insert") {
                appState.playNext(track)
            }
            .buttonStyle(.rush)
        }
        .fixedSize()
    }
}

private struct SearchArtistCarousel: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let artists: [PlaylistSummary]
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Artists")
                .font(RushTheme.sectionTitle(20))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: artists.count) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(artists.indices, id: \.self) { idx in
                        let artist = artists[idx]
                        Button {
                            appState.openPlaylist(artist)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImage(url: artist.highResArtworkURL, cornerRadius: 68, targetSize: 136)
                                    .frame(width: 136, height: 136)
                                    .clipShape(Circle())
                                    .background(Color.white.opacity(0.06), in: Circle())
                                    .rushHairlineBorder(Circle())

                                Text(artist.title)
                                    .font(RushTheme.cardTitle)
                                    .foregroundStyle(.white)
                                    .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 136)

                                Text(artist.subtitle ?? String(localized: "Artist"))
                                    .font(RushTheme.cardSubtitle)
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 136)
                            }
                        }
                        .buttonStyle(RushInteractiveCardStyle())
                        .id(idx)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }
}

private struct SearchSummaryCarousel: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let title: LocalizedStringKey
    let items: [PlaylistSummary]
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(RushTheme.sectionTitle(20))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: items.count) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(items.indices, id: \.self) { idx in
                        let item = items[idx]
                        Button {
                            appState.openPlaylist(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ArtworkImage(url: item.highResArtworkURL, cornerRadius: 10, targetSize: 156)
                                    .frame(width: 156, height: 156)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Text(item.title)
                                    .font(RushTheme.cardTitle)
                                    .foregroundStyle(.white)
                                    .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                                    .frame(width: 156, alignment: .leading)

                                if let sub = item.subtitle, !sub.isEmpty {
                                    Text(sub)
                                        .font(RushTheme.cardSubtitle)
                                        .foregroundStyle(RushTheme.secondaryText)
                                        .lineLimit(1)
                                        .frame(width: 156, alignment: .leading)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RushInteractiveCardStyle())
                        .id(idx)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }
}
