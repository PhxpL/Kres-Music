import RushCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var textSize
    @Namespace private var sortNamespace

    /// An iPhone, or a small window on an iPad.
    private var isNarrow: Bool { SystemDevice.isTouch && sizeClass == .compact }

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: appState.isLoadingLibrary,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text("Library")
                            .font(RushTheme.pageTitle(28))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)

                        Spacer()

                        if isNarrow {
                            Button {
                                appState.showImportSheet = true
                            } label: {
                                Image(systemName: "square.and.arrow.down")
                            }
                            .buttonStyle(.rushIcon)
                            .iconHelp("Import from Apple Music or Spotify")
                        } else {
                            Button("Import from Apple Music or Spotify", systemImage: "square.and.arrow.down") {
                                appState.showImportSheet = true
                            }
                            .buttonStyle(.rush)
                            if appState.isSignedIn { sortPicker }
                        }
                    }
                    if isNarrow, appState.isSignedIn { sortPicker }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)

                // Quick Links
                (isNarrow ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))) {
                    libraryShortcutCard(
                        title: "Liked Music",
                        subtitle: likedMusicSubtitle,
                        systemImage: "heart.fill",
                        tint: RushTheme.playingAccent
                    ) {
                        appState.navigate(to: .likedMusic)
                    }

                    libraryShortcutCard(
                        title: "Up Next",
                        subtitle: appState.engine.queue.isEmpty ? "Queue is empty" : "\(appState.engine.queue.count) tracks queued",
                        systemImage: "list.bullet",
                        tint: .white
                    ) {
                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                            appState.sidePanel = .queue
                        }
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)

                if !appState.isSignedIn {
                    VStack(spacing: 12) {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 36))
                            .foregroundStyle(RushTheme.secondaryText)
                        Text("Sign In for Your Library")
                            .font(.kres(17, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Sign in to sync your library and brand channels.")
                            .font(.kres(13))
                            .foregroundStyle(RushTheme.secondaryText)
                            .multilineTextAlignment(.center)
                        Button("Sign In with Google") {
                            appState.showLoginSheet = true
                        }
                        .buttonStyle(.rushProminent)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(32)
                    .rushElevatedCard(cornerRadius: 20)
                    .padding(.horizontal, RushTheme.pageGutter)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Playlists")
                            .font(RushTheme.sectionTitle(20))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)
                            .padding(.horizontal, RushTheme.pageGutter)

                        if appState.sortedUserPlaylists.isEmpty {
                            Text("No playlists found on this channel yet.")
                                .font(.kres(13))
                                .foregroundStyle(RushTheme.secondaryText)
                                .padding(.horizontal, RushTheme.pageGutter)
                        } else {
                            LazyVGrid(
                                columns: [albumColumn],
                                spacing: 20
                            ) {
                                ForEach(appState.sortedUserPlaylists) { playlist in
                                    Button {
                                        appState.openPlaylist(playlist)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 8) {
                                            ArtworkImage(url: playlist.highResArtworkURL, cornerRadius: 10, targetSize: 170)
                                                .aspectRatio(1, contentMode: .fit)
                                                .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                            Text(playlist.title)
                                                .font(RushTheme.cardTitle)
                                                .foregroundStyle(.white)
                                                .lineLimit(textSize.isAccessibilitySize ? 3 : 1)

                                            Text(playlist.subtitle ?? (playlist.isAlbum ? "Album" : "Playlist"))
                                                .font(RushTheme.cardSubtitle)
                                                .foregroundStyle(RushTheme.secondaryText)
                                                .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(RushInteractiveCardStyle())
                                }
                            }
                            .padding(.horizontal, RushTheme.pageGutter)
                        }
                    }
                }
            }
            .padding(.bottom, 36)
        }
        .background(Color.clear)
    }

    /// Two covers in a row on an iPhone, and bigger ones on an iPad.
    private var albumColumn: GridItem {
        guard SystemDevice.isTouch else { return GridItem(.adaptive(minimum: 156, maximum: 192), spacing: 16) }
        return isNarrow
            ? GridItem(.adaptive(minimum: 130, maximum: 192), spacing: 16)
            : GridItem(.adaptive(minimum: 196, maximum: 240), spacing: 16)
    }

    private var sortPicker: some View {
        GlassEffectContainer(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(LibrarySortMode.allCases) { mode in
                    let selected = appState.librarySortMode == mode
                    Button {
                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                            appState.librarySortMode = mode
                        }
                    } label: {
                        Text(LocalizedStringKey(mode.rawValue))
                            .font(.kres(12, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? .white : .white.opacity(0.70))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background {
                                if selected {
                                    Capsule()
                                        .fill(Color.white.opacity(0.18))
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(RushTheme.strongHairline, lineWidth: RushTheme.hairlineWidth)
                                        )
                                        .matchedGeometryEffect(id: "librarySort", in: sortNamespace)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(RushPressStyle())
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(3)
            .rushChromeGlass(in: Capsule(), reduceTransparency: reduceTransparency)
        }
    }

    private var likedMusicSubtitle: LocalizedStringKey {
        if let liked = appState.likedPlaylist { return "\(liked.tracks.count) songs" }
        guard appState.isSignedIn else { return "Sign in to sync" }
        return appState.isLoadingLibrary ? "Loading…" : "Couldn't load"
    }

    private func libraryShortcutCard(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        return Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(tint == .white ? 0.12 : 0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: RushTheme.hairlineWidth)
                        )
                        .frame(width: 44, height: 44)
                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.kres(14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.kres(12))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(12)
            .rushElevatedCard(cornerRadius: 20)
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
    }
}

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
    @State private var cachedTotalSeconds: TimeInterval = 0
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
                                    ArtworkImage(url: ArtworkURLHelper.upgrade(detail.artworkURL ?? openedSummary?.artworkURL, size: 600), cornerRadius: 12, targetSize: 120)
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
                                ArtworkImage(url: ArtworkURLHelper.upgrade(detail.artworkURL ?? openedSummary?.artworkURL, size: 600), cornerRadius: 12, targetSize: 230)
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
                        ForEach(Array(filteredTracks.enumerated()), id: \.offset) { idx, track in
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
            recomputeTrackCaches()
        }
        .onChange(of: detail?.id) { _, _ in
            isFiltering = false
            filterText = ""
            sortMode = .defaultOrder
            recomputeTrackCaches()
        }
        .onChange(of: detail?.tracks) { _, _ in
            recomputeTrackCaches()
        }
        .onChange(of: filterText) { _, _ in
            recomputeTrackCaches()
        }
        .onChange(of: sortMode) { _, _ in
            recomputeTrackCaches()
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

    private func recomputeTrackCaches() {
        guard let detail else {
            cachedFilteredTracks = []
            cachedTotalSeconds = 0
            songNumbers = [:]
            return
        }
        cachedFilteredTracks = filteredTracks(in: detail.tracks)
        cachedTotalSeconds = detail.tracks.compactMap(\.durationSeconds).reduce(0, +)
        songNumbers = Dictionary(
            detail.tracks.enumerated().map { ($0.element.id, $0.offset + 1) },
            uniquingKeysWith: { first, _ in first }
        )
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

            if let sub = headerSubtitle(detail.subtitle) {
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
        let isFilterActive = isFiltering && !filterText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let activeTracks = isFilterActive ? filteredTracks : detail.tracks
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

    private func filteredTracks(in tracks: [Track]) -> [Track] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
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

struct ArtistDetailView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let data: ArtistPageData?
    let isLoading: Bool

    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showsFullAbout = false

    private var coverSide: CGFloat {
        SystemDevice.isTouch ? TouchDesign.coverSide(isWide: sizeClass == .regular) : 156
    }

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: data != nil && isLoading,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            if isLoading && data == nil {
                ProgressView("Loading…")
                    .frame(maxWidth: .infinity, minHeight: 360)
            } else if let data {
                let detail = data.detail
                let artwork = ArtworkURLHelper.upgrade(detail.artworkURL ?? data.summary.artworkURL, size: 600)

                VStack(alignment: .leading, spacing: 26) {
                    // Solid elevated artist header (ZERO gradients)
                    let isNarrow = SystemDevice.isTouch && sizeClass == .compact
                    let side: CGFloat = isNarrow ? 112 : 144
                    (isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 24))) {
                        ArtworkImage(url: artwork, cornerRadius: side / 2, targetSize: side)
                            .frame(width: side, height: side)
                            .clipShape(Circle())
                            .background(RushTheme.baseBackground, in: Circle())
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Artist")
                                .font(.kres(12, weight: .semibold))
                                .foregroundStyle(appState.accent)

                            Text(detail.title.isEmpty ? data.summary.title : detail.title)
                                .font(RushTheme.pageTitle(32))
                                .accessibilityAddTraits(.isHeader)
                                .foregroundStyle(.white)
                                .lineLimit(2)

                            if let sub = detail.subtitle ?? data.summary.subtitle, !sub.isEmpty,
                               // An artist opened by name carries only the word already shown above.
                               sub != "Artist", sub != String(localized: "Artist") {
                                Text(sub)
                                    .font(.kres(13, weight: .medium))
                                    .foregroundStyle(RushTheme.secondaryText)
                            }

                            if !detail.tracks.isEmpty {
                                GlassEffectContainer(spacing: 10) {
                                    HStack(spacing: 10) {
                                        Button {
                                            if let first = detail.tracks.first {
                                                appState.engine.isShuffleEnabled = false
                                                appState.engine.play(track: first, inQueue: detail.tracks)
                                            }
                                        } label: {
                                            Label("Play", systemImage: "play.fill")
                                        }
                                        .buttonStyle(.rushProminent)

                                        Button {
                                            if let random = detail.tracks.randomElement() {
                                                appState.engine.isShuffleEnabled = true
                                                appState.engine.play(track: random, inQueue: detail.tracks)
                                            }
                                        } label: {
                                            Label("Shuffle", systemImage: "shuffle")
                                        }
                                        .buttonStyle(.rush)
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }

                        if !isNarrow { Spacer() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
                    .rushElevatedCard(cornerRadius: 20)
                    .padding(.horizontal, RushTheme.pageGutter)
                    .padding(.top, 18)

                    if let desc = detail.descriptionText, !desc.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("About")
                                .font(RushTheme.sectionTitle(18))
                                .accessibilityAddTraits(.isHeader)
                                .foregroundStyle(.white)
                            Text(desc)
                                .font(.kres(13))
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(showsFullAbout ? nil : 4)
                        }
                        .padding(.horizontal, RushTheme.pageGutter)
                        .contentShape(Rectangle())
                        .onTapGesture { showsFullAbout.toggle() }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { showsFullAbout.toggle() }
                    }

                    if !detail.tracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Songs")
                                .font(RushTheme.sectionTitle(20))
                                .accessibilityAddTraits(.isHeader)
                                .foregroundStyle(.white)
                                .padding(.horizontal, RushTheme.pageGutter)

                            let topTracks = Array(detail.tracks.prefix(20))
                            let columns = stride(from: 0, to: topTracks.count, by: 4).map {
                                Array(topTracks[$0..<min($0 + 4, topTracks.count)])
                            }

                            PagedHorizontalShelf(itemCount: columns.count) {
                                LazyHStack(alignment: .top, spacing: 14) {
                                    ForEach(Array(columns.enumerated()), id: \.offset) { colIdx, colTracks in
                                        VStack(spacing: 2) {
                                            ForEach(colTracks) { track in
                                                CompactTrackRowView(track: track, queue: topTracks)
                                            }
                                        }
                                        .songColumnWidth()
                                        .id(colIdx)
                                    }
                                }
                                .scrollTargetLayout()
                                .padding(.horizontal, RushTheme.pageGutter)
                            }
                        }
                    }

                    if !data.albums.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Albums & Singles")
                                .font(RushTheme.sectionTitle(20))
                                .accessibilityAddTraits(.isHeader)
                                .foregroundStyle(.white)
                                .padding(.horizontal, RushTheme.pageGutter)

                            PagedHorizontalShelf(itemCount: data.albums.count) {
                                LazyHStack(alignment: .top, spacing: 14) {
                                    ForEach(data.albums.indices, id: \.self) { idx in
                                        let album = data.albums[idx]
                                        Button {
                                            appState.openPlaylist(album)
                                        } label: {
                                            VStack(alignment: .leading, spacing: 8) {
                                                ArtworkImage(url: album.highResArtworkURL, cornerRadius: 10, targetSize: coverSide)
                                                    .frame(width: coverSide, height: coverSide)
                                                    .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                                Text(album.title)
                                                    .font(RushTheme.cardTitle)
                                                    .foregroundStyle(.white)
                                                    .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                                                    .frame(width: coverSide, alignment: .leading)

                                                if let sub = album.subtitle, !sub.isEmpty {
                                                    Text(sub)
                                                        .font(RushTheme.cardSubtitle)
                                                        .foregroundStyle(RushTheme.secondaryText)
                                                        .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                                                        .frame(width: coverSide, alignment: .leading)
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
                .padding(.bottom, 36)
            } else {
                ContentUnavailableView(
                    "Artist Unavailable",
                    systemImage: "music.mic",
                    description: Text("Could not load artist details.")
                )
                .readableNotice()
                .frame(maxWidth: .infinity, minHeight: 360)
            }
        }
        .background(Color.clear)
        .onChange(of: data?.summary.browseId) { showsFullAbout = false }
    }
}
