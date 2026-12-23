import RushCore
import SwiftUI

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

    private var glassIntensity: Double {
        0.72 + (min(max(appState.glassTintLevel, 0.0), 1.0) * 0.56)
    }

    private var activeThemeAccent: Color {
        appState.accent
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
                        .foregroundStyle(.white)

                    VStack(alignment: .leading, spacing: 12) {
                        let searchShape = RoundedRectangle(cornerRadius: 13, style: .continuous)
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white.opacity(0.76))

                            TextField(
                                "Songs, albums, artists, or playlists…",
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
                                                .foregroundStyle(selected ? .white : .white.opacity(0.84))
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, SystemDevice.isTouch ? 9 : 7)
                                                .background {
                                                    if selected {
                                                        Capsule()
                                                            .fill(
                                                                hasSongColor
                                                                    ? appState.accent.opacity(0.85)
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
                                        }
                                        .buttonStyle(RushPressStyle())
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
        .background(Color.clear)
        // A phone's keyboard would cover the recent searches, so only a Mac starts in the field.
        .task { if !SystemDevice.isTouch { searchFieldFocused = true } }
        .onChange(of: appState.searchFocusRequest) {
            if !SystemDevice.isTouch { searchFieldFocused = true }
        }
    }

    @ViewBuilder
    private func searchGlassSurface(cornerRadius: CGFloat, emphasized: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let primaryAlpha = (emphasized ? 0.20 : 0.13) * glassIntensity
        let secondaryAlpha = (emphasized ? 0.13 : 0.08) * glassIntensity
        let glassTint: Color = hasSongColor
            ? appState.accent.opacity(min(0.32, primaryAlpha))
            : Color.white.opacity(emphasized ? 0.11 : 0.07)

        if reduceTransparency {
            shape
                .fill(
                    hasSongColor
                        ? appState.accent.opacity(emphasized ? 0.22 : 0.15)
                        : Color.white.opacity(emphasized ? 0.13 : 0.08)
                )
                .overlay {
                    shape.strokeBorder(
                        hasSongColor
                            ? appState.accent.opacity(emphasized ? 0.40 : 0.26)
                            : Color.white.opacity(0.20),
                        lineWidth: 0.75
                    )
                }
        } else {
            ZStack {
                if hasSongColor {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                appState.accent.opacity(min(0.24, primaryAlpha * 0.85)),
                                appState.palette.secondaryAccent.opacity(min(0.16, secondaryAlpha * 0.85))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                } else {
                    shape.fill(Color.white.opacity(emphasized ? 0.08 : 0.05))
                }
            }
            .rustGlassMaterial(
                .blob,
                in: shape,
                tint: glassTint,
                interactive: false,
                reduceTransparency: false,
                castsShadow: emphasized
            )
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            (hasSongColor ? appState.accent : Color.white).opacity(emphasized ? 0.34 : 0.20),
                            Color.white.opacity(emphasized ? 0.16 : 0.10),
                            (hasSongColor ? appState.palette.secondaryAccent : Color.white).opacity(emphasized ? 0.22 : 0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
            }
        }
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
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .buttonStyle(RushPressStyle())
                }
                .padding(.horizontal, RushTheme.pageGutter)

                VStack(spacing: 0) {
                    ForEach(Array(appState.recentSearches.enumerated()), id: \.element) { idx, query in
                        recentSearchRow(query, showHairline: idx < appState.recentSearches.count - 1)
                    }
                }
                .background {
                    searchGlassSurface(cornerRadius: 14)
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

    private var suggestionsSection: some View {
        let visibleSuggestions = Array(appState.searchSuggestions.prefix(4))
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(visibleSuggestions.enumerated()), id: \.element) { idx, suggestion in
                suggestionRow(suggestion, showHairline: idx < visibleSuggestions.count - 1)
            }
        }
        .background {
            searchGlassSurface(cornerRadius: 14)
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
                searchGlassSurface(cornerRadius: 16, emphasized: true)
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
            RustGlassInnerButton(
                kind: .prominent(activeThemeAccent),
                shape: .rounded(11),
                help: "Play Top Result"
            ) {
                appState.engine.play(track: track, inQueue: appState.searchResults.tracks)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }

            RustGlassInnerButton(
                kind: .filled,
                shape: .rounded(11),
                help: "Play Next"
            ) {
                appState.engine.playNext(track)
            } label: {
                Label("Play Next", systemImage: "text.insert")
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
        }
        .fixedSize()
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
                                    .lineLimit(1)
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
                .padding(.horizontal, RushTheme.pageGutter)
            }
        }
    }
}

private struct SearchSummaryCarousel: View {
    let title: LocalizedStringKey
    let items: [PlaylistSummary]
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(RushTheme.sectionTitle(20))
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
