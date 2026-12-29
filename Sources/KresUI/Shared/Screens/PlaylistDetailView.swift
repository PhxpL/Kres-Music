import RushCore
import SwiftUI

struct PlaylistDetailView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let detail: PlaylistDetail?
    let isLoading: Bool
    var isAlbum: Bool = false

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    enum PlaylistTrackSort: String, CaseIterable, Identifiable {
        case defaultOrder = "Default"
        case title = "Title"
        case artist = "Artist"
        case duration = "Duration"
        var id: String { rawValue }
    }

    @State private var isFiltering = false
    @State private var filterText = ""
    @State private var sortMode: PlaylistTrackSort = .defaultOrder
    @State private var isCompactHeader = false
    @State private var cachedFilteredTracks: [Track] = []
    @State private var cachedHasActiveFilter = false
    @State private var cachedTotalSeconds: TimeInterval = 0
    @State private var cachedHeroArtworkURL: URL?
    @State private var cachedHeaderSubtitle: String?
    /// A song's place in the whole list, which it keeps while the list is filtered or sorted.
    @State private var songNumbers: [String: Int] = [:]
    @State private var didAddToQueue = false
    @FocusState private var filterFocused: Bool

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        RushPullToRefreshScrollView(
            // The first load has the spinner in the page, so no pill besides it.
            isRefreshing: detail != nil && (isLoading || appState.isLoadingLibrary),
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            if isLoading && detail == nil {
                ProgressView("Loading…")
                    .frame(maxWidth: .infinity, minHeight: 360)
            } else if let detail {
                let filteredTracks = cachedFilteredTracks
                let totalSeconds = cachedTotalSeconds

                VStack(alignment: .leading, spacing: 24) {
                    // Collection Hero Header (adapts cleanly for narrow windows < 640pt)
                    Group {
                        if isCompactHeader {
                            VStack(alignment: .leading, spacing: 14) {
                                HStack(alignment: .center, spacing: 16) {
                                    ArtworkImage(url: cachedHeroArtworkURL, cornerRadius: 12, targetSize: 112)
                                        .frame(width: 112, height: 112)
                                        .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                                        .shadow(color: .black.opacity(0.40), radius: 14, y: 6)

                                    collectionMetadataBlock(detail: detail, totalSeconds: totalSeconds, compact: true)
                                }
                                collectionActionBar(detail: detail, filteredTracks: filteredTracks)
                            }
                        } else {
                            HStack(alignment: .bottom, spacing: 26) {
                                ArtworkImage(url: cachedHeroArtworkURL, cornerRadius: 12, targetSize: 230)
                                    .frame(width: 230, height: 230)
                                    .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 12, style: .continuous), color: RushTheme.strongHairline)
                                    .shadow(color: .black.opacity(0.45), radius: 20, y: 10)

                                VStack(alignment: .leading, spacing: 8) {
                                    collectionMetadataBlock(detail: detail, totalSeconds: totalSeconds, compact: false)
                                    collectionActionBar(detail: detail, filteredTracks: filteredTracks)
                                        .padding(.top, 8)
                                }

                                Spacer()
                            }
                        }
                    }
                    .padding(.horizontal, RushTheme.pageGutter)
                    .padding(.top, 18)

                    if isFiltering {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 12))
                                .foregroundStyle(RushTheme.secondaryText)
                            TextField("Filter tracks…", text: $filterText)
                                .textFieldStyle(.plain)
                                .font(.kres(13))
                                .focused($filterFocused)
                                .task {
                                    // Defer until the newly inserted field is installed so focus sticks on macOS.
                                    await Task.yield()
                                    filterFocused = true
                                }
                            if !filterText.isEmpty {
                                Button {
                                    filterText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(RushTheme.secondaryText)
                                        .frame(minWidth: 24, minHeight: 24)
                                        .contentShape(Rectangle())
                                        .fingerSized()
                                }
                                .buttonStyle(.plain)
                                .iconHelp("Clear Search")
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                        .onTapGesture { filterFocused = true }
                        .rushElevatedCard(cornerRadius: 10)
                        .padding(.horizontal, RushTheme.pageGutter)
                    }

                    if filteredTracks.isEmpty && isFiltering && !filterText.isEmpty {
                        ContentUnavailableView.search(text: filterText)
                            .readableNotice()
                            .frame(maxWidth: .infinity, minHeight: 200)
                    }

                    LazyVStack(spacing: 0) {
                        ForEach(filteredTracks.indices, id: \.self) { idx in
                            let track = filteredTracks[idx]
                            TrackRowView(
                                track: track,
                                queue: filteredTracks,
                                index: idx,
                                displayNumber: songNumbers[track.id],
                                showArtwork: !isAlbum,
                                showAlbum: !isAlbum,
                                showZebra: true,
                                showHairline: idx < filteredTracks.count - 1
                            )
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .padding(.bottom, 36)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    // Liked Music is a page of its own, so it keeps its name with nothing to list.
                    if appState.selectedDestination == .likedMusic {
                        Text("Liked Music")
                            .font(RushTheme.pageTitle(28))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)
                            .padding(.horizontal, RushTheme.pageGutter)
                            .padding(.top, 16)
                    }
                    ContentUnavailableView {
                        Label(
                            appState.isSignedIn ? "Couldn't Load Playlist" : "Sign In for Your Library",
                            systemImage: appState.isSignedIn ? "exclamationmark.triangle" : "person.crop.circle"
                        )
                    } description: {
                        Text(appState.isSignedIn
                            ? (SystemDevice.isTouch ? "Check your connection, then pull down to try again." : "Check your connection, then press ⌘R to try again.")
                            : "Sign in to sync your library and brand channels.")
                    } actions: {
                        if !appState.isSignedIn {
                            Button("Sign In with Google") {
                                appState.showLoginSheet = true
                            }
                            .buttonStyle(.rushProminent)
                        }
                    }
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 360)
                }
            }
        }
        .background(Color.clear)
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width < 640
        } action: { compact in
            isCompactHeader = compact
        }
        .onAppear {
            recomputeDetailCaches()
        }
        .onChange(of: detail?.id) { _, _ in
            isFiltering = false
            filterText = ""
            sortMode = .defaultOrder
            recomputeDetailCaches()
        }
        .onChange(of: detail?.artworkURL) { _, _ in
            recomputeHeroArtwork()
        }
        .onChange(of: detail?.subtitle) { _, _ in
            cachedHeaderSubtitle = headerSubtitle(detail?.subtitle)
        }
        .onChange(of: isAlbum) { _, _ in
            cachedHeaderSubtitle = headerSubtitle(detail?.subtitle)
        }
        .onChange(of: detail?.tracks) { _, _ in
            recomputeDetailCaches()
        }
        .onChange(of: filterText) { _, _ in
            recomputeFilteredTracks()
        }
        .onChange(of: sortMode) { _, _ in
            recomputeFilteredTracks()
        }
    }

    /// The card that opened this page. Its cover stands in where the page comes without one.
    private var openedSummary: PlaylistSummary? {
        switch appState.selectedDestination {
        case .playlist(let summary), .album(let summary): summary
        default: nil
        }
    }

    /// The line under the title, less the word that already stands above it.
    private func headerSubtitle(_ subtitle: String?) -> String? {
        let label = isAlbum ? String(localized: "Album") : String(localized: "Playlist")
        let parts = (subtitle ?? "").components(separatedBy: " • ")
            .filter { $0.caseInsensitiveCompare(label) != .orderedSame }
        let line = parts.joined(separator: " • ")
        return line.isEmpty ? nil : line
    }

    private func recomputeHeroArtwork() {
        let summary = openedSummary
        let rawArtwork = detail?.artworkURL ?? summary?.artworkURL
        if let summary, rawArtwork == summary.artworkURL {
            cachedHeroArtworkURL = summary.highResArtworkURL
        } else {
            cachedHeroArtworkURL = ArtworkURLHelper.upgrade(rawArtwork, size: 1200)
        }
    }

    private func recomputeDetailCaches() {
        recomputeHeroArtwork()
        guard let detail else {
            cachedHeaderSubtitle = nil
            cachedFilteredTracks = []
            cachedHasActiveFilter = false
            cachedTotalSeconds = 0
            songNumbers = [:]
            return
        }
        cachedHeaderSubtitle = headerSubtitle(detail.subtitle)
        cachedTotalSeconds = detail.tracks.compactMap(\.durationSeconds).reduce(0, +)
        songNumbers = Dictionary(
            detail.tracks.enumerated().map { ($0.element.id, $0.offset + 1) },
            uniquingKeysWith: { first, _ in first }
        )
        recomputeFilteredTracks()
    }

    private func recomputeFilteredTracks() {
        guard let detail else {
            cachedFilteredTracks = []
            cachedHasActiveFilter = false
            return
        }
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        cachedHasActiveFilter = !trimmed.isEmpty
        cachedFilteredTracks = filteredTracks(in: detail.tracks, trimmedQuery: trimmed)
    }

    @ViewBuilder
    private func collectionMetadataBlock(detail: PlaylistDetail, totalSeconds: TimeInterval, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            Text(isAlbum ? "Album" : "Playlist")
                .font(.kres(12, weight: .semibold))
                .foregroundStyle(appState.accent)

            Text(detail.title)
                .font(RushTheme.pageTitle(compact ? 22 : 30))
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.white)
                .lineLimit(2)

            if let sub = cachedHeaderSubtitle {
                Text(sub)
                    .font(.kres(compact ? 13 : 14, weight: .medium))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
            }

            HStack(spacing: 6) {
                Text("\(detail.tracks.count) songs")
                if totalSeconds > 0 {
                    Text("•")
                    Text(formatCollectionDuration(totalSeconds))
                }
            }
            .font(.kres(12, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(RushTheme.secondaryText)

            if !compact, let desc = detail.descriptionText, !desc.isEmpty {
                Text(desc)
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func collectionActionBar(detail: PlaylistDetail, filteredTracks: [Track]) -> some View {
        let activeTracks = (isFiltering && cachedHasActiveFilter) ? filteredTracks : detail.tracks
        if SystemDevice.isTouch {
            // A name cut to one letter says less than its icon.
            ViewThatFits(in: .horizontal) {
                actionButtons(detail: detail, activeTracks: activeTracks, showsShuffleName: true)
                actionButtons(detail: detail, activeTracks: activeTracks, showsShuffleName: false)
                actionButtons(detail: detail, activeTracks: activeTracks, showsShuffleName: false, showsPlayName: false)
            }
        } else {
            actionButtons(detail: detail, activeTracks: activeTracks, showsShuffleName: true)
        }
    }

    private func actionButtons(detail: PlaylistDetail, activeTracks: [Track], showsShuffleName: Bool, showsPlayName: Bool = true) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if let first = activeTracks.first {
                        appState.engine.isShuffleEnabled = false
                        appState.engine.play(track: first, inQueue: activeTracks)
                    }
                } label: {
                    if showsPlayName {
                        Label("Play", systemImage: "play.fill")
                    } else {
                        Image(systemName: "play.fill")
                    }
                }
                .buttonStyle(.rushProminent)
                .accessibilityLabel("Play")
                .disabled(activeTracks.isEmpty)

                Button {
                    if let random = activeTracks.randomElement() {
                        appState.engine.isShuffleEnabled = true
                        appState.engine.play(track: random, inQueue: activeTracks)
                    }
                } label: {
                    if showsShuffleName {
                        Label("Shuffle", systemImage: "shuffle")
                    } else {
                        Image(systemName: "shuffle")
                    }
                }
                .buttonStyle(showsShuffleName ? RushButtonStyle.rush : .rushIcon)
                .accessibilityLabel("Shuffle")
                .disabled(activeTracks.isEmpty)

                Button {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        isFiltering.toggle()
                        if !isFiltering { filterText = "" }
                    }
                } label: {
                    Image(systemName: isFiltering ? "xmark" : "magnifyingglass")
                }
                .buttonStyle(.rushIcon)
                .help(isFiltering ? "Close" : "Filter tracks in this list")
                .accessibilityLabel("Filter tracks in this list")
                .accessibilityAddTraits(isFiltering ? .isSelected : [])

                Menu {
                    ForEach(PlaylistTrackSort.allCases) { mode in
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                sortMode = mode
                            }
                        } label: {
                            if sortMode == mode {
                                Label(LocalizedStringKey(mode.rawValue), systemImage: "checkmark")
                            } else {
                                Text(LocalizedStringKey(mode.rawValue))
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(sortMode == .defaultOrder ? .white : appState.accent)
                        .frame(width: SystemDevice.isTouch ? TouchDesign.fingerSize : 32, height: SystemDevice.isTouch ? TouchDesign.fingerSize : 32)
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: SystemDevice.isTouch ? TouchDesign.fingerSize : 32, height: SystemDevice.isTouch ? TouchDesign.fingerSize : 32)
                .background {
                    RustGlassInnerSurface(kind: .filled, shapeStyle: .circle, isHovered: false, isPressed: false)
                        .padding(SystemDevice.isTouch ? 4 : 0)
                }
                .iconHelp("Sort Tracks")

                Button {
                    for track in activeTracks {
                        appState.engine.addToQueue(track)
                    }
                    didAddToQueue = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        didAddToQueue = false
                    }
                } label: {
                    Image(systemName: didAddToQueue ? "checkmark" : "text.append")
                }
                .buttonStyle(.rushIcon)
                .disabled(activeTracks.isEmpty)
                .iconHelp("Add all to Queue")
            }
        }
    }

    private func filteredTracks(in tracks: [Track], trimmedQuery trimmed: String) -> [Track] {
        let base = trimmed.isEmpty ? tracks : tracks.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.artistDisplay.localizedCaseInsensitiveContains(trimmed)
                || ($0.album?.name.localizedCaseInsensitiveContains(trimmed) ?? false)
        }
        switch sortMode {
        case .defaultOrder:
            return base
        case .title:
            return base.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return base.sorted { $0.artistDisplay.localizedCaseInsensitiveCompare($1.artistDisplay) == .orderedAscending }
        case .duration:
            return base.sorted { ($0.durationSeconds ?? 0) < ($1.durationSeconds ?? 0) }
        }
    }

    private func formatCollectionDuration(_ totalSeconds: TimeInterval) -> String {
        let mins = Int(totalSeconds) / 60
        let hours = mins / 60
        let remMins = mins % 60
        if hours > 0 {
            return "\(hours) hr \(remMins) min"
        }
        return "\(mins) min"
    }
}
