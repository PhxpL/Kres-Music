import RushCore
import SwiftUI

struct SearchView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Namespace private var filterNamespace
    @FocusState private var searchFieldFocused: Bool

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var state = appState

        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Header, Glass Search Input & Filter Pills
                VStack(alignment: .leading, spacing: 14) {
                    Text("Search")
                        .font(RushTheme.pageTitle(28))
                        .foregroundStyle(.white)

                    GlassEffectContainer(spacing: 10) {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(RushTheme.secondaryText)

                                TextField("Songs, albums, artists, or playlists…", text: $state.searchQuery)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 15, weight: .regular))
                                    .focused($searchFieldFocused)
                                    .onChange(of: state.searchQuery) { _, newValue in
                                        appState.updateSearchQuery(newValue)
                                    }
                                    .onSubmit {
                                        appState.performImmediateSearch()
                                    }

                                if !state.searchQuery.isEmpty {
                                    Button {
                                        appState.updateSearchQuery("")
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundStyle(RushTheme.secondaryText)
                                    }
                                    .buttonStyle(RushPressStyle())
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .rushChromeGlass(
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                                interactive: true,
                                reduceTransparency: reduceTransparency
                            )

                            ScrollView(.horizontal, showsIndicators: false) {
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
                                            Text(filter.rawValue)
                                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                                .foregroundStyle(selected ? .black : .white)
                                                .padding(.horizontal, 13)
                                                .padding(.vertical, 7)
                                                .background {
                                                    if selected {
                                                        Capsule()
                                                            .fill(.white)
                                                            .glassEffectID("searchFilterPill", in: filterNamespace)
                                                    }
                                                }
                                        }
                                        .buttonStyle(RushPressStyle())
                                        .rushChromeGlass(
                                            in: Capsule(),
                                            interactive: !selected,
                                            reduceTransparency: reduceTransparency
                                        )
                                    }
                                }
                            }
                        }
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

                    if appState.isSearching && appState.searchResults.isEmpty {
                        ProgressView("Searching YouTube Music…")
                            .frame(maxWidth: .infinity, minHeight: 220)
                    } else if appState.searchResults.isEmpty && !appState.isSearching {
                        ContentUnavailableView(
                            "No Results",
                            systemImage: "magnifyingglass",
                            description: Text("Try a different song, artist, or album title.")
                        )
                        .frame(maxWidth: .infinity, minHeight: 220)
                    } else {
                        resultsSections
                    }
                }
            }
            .padding(.bottom, 36)
        }
        .background(RushTheme.baseBackground)
    }

    @ViewBuilder
    private var recentSearchesSection: some View {
        if appState.recentSearches.isEmpty {
            ContentUnavailableView(
                "Search YouTube Music",
                systemImage: "magnifyingglass",
                description: Text("Find songs, albums, artists, and playlists.")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Recent Searches")
                        .font(RushTheme.sectionTitle(18))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Clear") {
                        appState.clearRecentSearches()
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(RushTheme.secondaryText)
                    .buttonStyle(RushPressStyle())
                }
                .padding(.horizontal, RushTheme.pageGutter)

                VStack(spacing: 0) {
                    ForEach(Array(appState.recentSearches.enumerated()), id: \.element) { idx, query in
                        HStack(spacing: 12) {
                            Button {
                                appState.performImmediateSearch(query)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.system(size: 14))
                                        .foregroundStyle(RushTheme.secondaryText)
                                    Text(query)
                                        .font(.system(size: 14, weight: .medium))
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
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .frame(width: 24, height: 24)
                            }
                            .buttonStyle(RushPressStyle())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        if idx < appState.recentSearches.count - 1 {
                            RushHairline()
                                .padding(.leading, 40)
                        }
                    }
                }
                .rushElevatedCard(cornerRadius: 12)
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(appState.searchSuggestions.prefix(4).enumerated()), id: \.element) { idx, suggestion in
                HStack(spacing: 10) {
                    Button {
                        appState.performImmediateSearch(suggestion)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12))
                                .foregroundStyle(RushTheme.secondaryText)
                            Text(suggestion)
                                .font(.system(size: 13, weight: .medium))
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
                            .foregroundStyle(RushTheme.secondaryText)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(RushPressStyle())
                    .help("Fill search field")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)

                if idx < min(appState.searchSuggestions.count, 4) - 1 {
                    RushHairline()
                        .padding(.leading, 36)
                }
            }
        }
        .rushElevatedCard(cornerRadius: 12)
        .padding(.horizontal, RushTheme.pageGutter)
    }

    @ViewBuilder
    private var resultsSections: some View {
        if appState.searchFilter == .all, let topTrack = appState.searchResults.tracks.first {
            topResultCard(track: topTrack)
                .padding(.horizontal, RushTheme.pageGutter)
        }

        if !appState.searchResults.tracks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Songs")
                    .font(RushTheme.sectionTitle(20))
                    .foregroundStyle(.white)
                    .padding(.horizontal, RushTheme.pageGutter)

                LazyVStack(spacing: 0) {
                    ForEach(Array(appState.searchResults.tracks.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(
                            track: track,
                            queue: appState.searchResults.tracks,
                            index: nil,
                            showZebra: true,
                            showHairline: idx < appState.searchResults.tracks.count - 1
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
                .foregroundStyle(.white)

            HStack(spacing: 16) {
                ArtworkImage(url: track.highResArtworkURL, cornerRadius: 10, targetSize: 76)
                    .frame(width: 76, height: 76)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Song • \(track.artistDisplay)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer()

                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            appState.engine.play(track: track, inQueue: appState.searchResults.tracks)
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(RushTheme.playingAccent)

                        Button {
                            appState.engine.playNext(track)
                        } label: {
                            Label("Play Next", systemImage: "text.insert")
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
            .padding(14)
            .rushElevatedCard(cornerRadius: 14)
        }
    }
}

private struct SearchArtistCarousel: View {
    let artists: [PlaylistSummary]
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Artists")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: artists.count) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(Array(artists.enumerated()), id: \.element.id) { idx, artist in
                        Button {
                            appState.openPlaylist(artist)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImage(url: artist.highResArtworkURL, cornerRadius: 68, targetSize: 136)
                                    .frame(width: 136, height: 136)
                                    .clipShape(Circle())
                                    .background(RushTheme.elevatedSurface, in: Circle())
                                    .rushHairlineBorder(Circle())

                                Text(artist.title)
                                    .font(RushTheme.cardTitle)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .frame(width: 136)

                                Text(artist.subtitle ?? "Artist")
                                    .font(RushTheme.cardSubtitle)
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                                    .frame(width: 136)
                            }
                        }
                        .buttonStyle(RushInteractiveCardStyle())
                        .id(idx)
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }
}

private struct SearchSummaryCarousel: View {
    let title: String
    let items: [PlaylistSummary]
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: items.count) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        Button {
                            appState.openPlaylist(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ArtworkImage(url: item.highResArtworkURL, cornerRadius: 10, targetSize: 156)
                                    .frame(width: 156, height: 156)
                                    .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Text(item.title)
                                    .font(RushTheme.cardTitle)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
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
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }
}
