import RushCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Namespace private var sortNamespace
    @State private var isImporting = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: appState.isLoadingLibrary,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center) {
                    Text("Library")
                        .font(RushTheme.pageTitle(28))
                        .foregroundStyle(.white)

                    Spacer()

                    Button("Import from Apple Music", systemImage: "square.and.arrow.down") {
                        isImporting = true
                    }
                    .buttonStyle(.glass)

                    if appState.isSignedIn {
                        GlassEffectContainer(spacing: 4) {
                            HStack(spacing: 2) {
                                ForEach(LibrarySortMode.allCases) { mode in
                                    let selected = appState.librarySortMode == mode
                                    Button {
                                        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                            appState.librarySortMode = mode
                                        }
                                    } label: {
                                        Text(mode.rawValue)
                                            .font(.system(size: 12, weight: selected ? .semibold : .medium))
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
                                    }
                                    .buttonStyle(RushPressStyle())
                                }
                            }
                            .padding(3)
                            .rushChromeGlass(in: Capsule(), reduceTransparency: reduceTransparency)
                        }
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)
                .sheet(isPresented: $isImporting) {
                    AlbumImportSheet()
                        .environment(appState)
                }

                // Quick Links
                HStack(spacing: 14) {
                    libraryShortcutCard(
                        title: "Liked Music",
                        subtitle: appState.likedPlaylist.map { "\($0.tracks.count) songs" } ?? (appState.isSignedIn ? (appState.isLoadingLibrary ? "Loading…" : "Couldn't load") : "Sign in to sync"),
                        systemImage: "heart.fill",
                        tint: RushTheme.playingAccent
                    ) {
                        appState.navigate(to: .likedMusic)
                    }

                    libraryShortcutCard(
                        title: "Up Next Queue",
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
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Connect your Google account to view Liked Music and personal playlists.")
                            .font(.system(size: 13))
                            .foregroundStyle(RushTheme.secondaryText)
                        Button("Sign In with Google") {
                            appState.showLoginSheet = true
                        }
                        .buttonStyle(.glassProminent)
                        .tint(RushTheme.playingAccent)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(32)
                    .rushElevatedCard(cornerRadius: 16)
                    .padding(.horizontal, RushTheme.pageGutter)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Playlists")
                            .font(RushTheme.sectionTitle(20))
                            .foregroundStyle(.white)
                            .padding(.horizontal, RushTheme.pageGutter)

                        if appState.sortedUserPlaylists.isEmpty {
                            Text("No playlists found on this channel yet.")
                                .font(.system(size: 13))
                                .foregroundStyle(RushTheme.secondaryText)
                                .padding(.horizontal, RushTheme.pageGutter)
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 156, maximum: 192), spacing: 16)],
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
                                                .lineLimit(1)

                                            Text(playlist.subtitle ?? (playlist.isAlbum ? "Album" : "Playlist"))
                                                .font(RushTheme.cardSubtitle)
                                                .foregroundStyle(RushTheme.secondaryText)
                                                .lineLimit(1)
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

    private func libraryShortcutCard(
        title: String,
        subtitle: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let hasSongColor = appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled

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
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(12)
            .rustGlassMaterial(
                .regular,
                in: cardShape,
                tint: hasSongColor ? appState.palette.subtleGlassTint : nil,
                interactive: true,
                reduceTransparency: reduceTransparency,
                castsShadow: false
            )
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
    }
}

struct PlaylistDetailView: View {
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

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: isLoading || appState.isLoadingLibrary,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            if isLoading && detail == nil {
                ProgressView(isAlbum ? "Loading album…" : "Loading playlist…")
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
                                    ArtworkImage(url: ArtworkURLHelper.upgrade(detail.artworkURL, size: 600), cornerRadius: 12, targetSize: 120)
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
                                ArtworkImage(url: ArtworkURLHelper.upgrade(detail.artworkURL, size: 600), cornerRadius: 12, targetSize: 230)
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
                                .font(.system(size: 13))
                            if !filterText.isEmpty {
                                Button {
                                    filterText = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(RushTheme.secondaryText)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .rushElevatedCard(cornerRadius: 10)
                        .padding(.horizontal, RushTheme.pageGutter)
                    }

                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredTracks.enumerated()), id: \.offset) { idx, track in
                            TrackRowView(
                                track: track,
                                queue: filteredTracks,
                                index: idx,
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
                ContentUnavailableView(
                    appState.isSignedIn ? "Couldn't Load Playlist" : "Sign In for Your Library",
                    systemImage: appState.isSignedIn ? "exclamationmark.triangle" : "person.crop.circle",
                    description: Text(appState.isSignedIn
                        ? "Check your connection, then press ⌘R to try again."
                        : "Connect your Google account in Settings to view Liked Music and personal playlists.")
                )
                .frame(maxWidth: .infinity, minHeight: 360)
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

    private func recomputeTrackCaches() {
        guard let detail else {
            cachedFilteredTracks = []
            cachedTotalSeconds = 0
            return
        }
        cachedFilteredTracks = filteredTracks(in: detail.tracks)
        cachedTotalSeconds = detail.tracks.compactMap(\.durationSeconds).reduce(0, +)
    }

    @ViewBuilder
    private func collectionMetadataBlock(detail: PlaylistDetail, totalSeconds: TimeInterval, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 8) {
            Text(isAlbum ? "Album" : "Playlist")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(RushTheme.playingAccent)

            Text(detail.title)
                .font(RushTheme.pageTitle(compact ? 22 : 30))
                .foregroundStyle(.white)
                .lineLimit(2)

            if let sub = detail.subtitle, !sub.isEmpty {
                Text(sub)
                    .font(.system(size: compact ? 13 : 14, weight: .medium))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Text("\(detail.tracks.count) songs")
                if totalSeconds > 0 {
                    Text("•")
                    Text(formatCollectionDuration(totalSeconds))
                }
            }
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(RushTheme.secondaryText)

            if !compact, let desc = detail.descriptionText, !desc.isEmpty {
                Text(desc)
                    .font(.system(size: 12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func collectionActionBar(detail: PlaylistDetail, filteredTracks: [Track]) -> some View {
        let activeTracks = filteredTracks.isEmpty ? detail.tracks : filteredTracks
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if let first = activeTracks.first {
                        appState.engine.isShuffleEnabled = false
                        appState.engine.play(track: first, inQueue: activeTracks)
                    }
                } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(RushTheme.playingAccent)
                .disabled(activeTracks.isEmpty)

                Button {
                    if let random = activeTracks.randomElement() {
                        appState.engine.isShuffleEnabled = true
                        appState.engine.play(track: random, inQueue: activeTracks)
                    }
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glass)
                .disabled(activeTracks.isEmpty)

                Button {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        isFiltering.toggle()
                        if !isFiltering { filterText = "" }
                    }
                } label: {
                    Image(systemName: isFiltering ? "xmark" : "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
                .help("Filter tracks in this list")

                Menu {
                    ForEach(PlaylistTrackSort.allCases) { mode in
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                sortMode = mode
                            }
                        } label: {
                            if sortMode == mode {
                                Label(mode.rawValue, systemImage: "checkmark")
                            } else {
                                Text(mode.rawValue)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(sortMode == .defaultOrder ? .white : appState.palette.accent)
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 32, height: 32)
                .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
                .help("Sort tracks (\(sortMode.rawValue))")

                Button {
                    for track in detail.tracks {
                        appState.engine.addToQueue(track)
                    }
                } label: {
                    Image(systemName: "text.append")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
                .disabled(detail.tracks.isEmpty)
                .help("Add all to Queue")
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
    let data: ArtistPageData?
    let isLoading: Bool

    @Environment(AppState.self) private var appState

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: isLoading,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            if isLoading && data == nil {
                ProgressView("Loading artist…")
                    .frame(maxWidth: .infinity, minHeight: 360)
            } else if let data {
                let detail = data.detail
                let artwork = ArtworkURLHelper.upgrade(detail.artworkURL ?? data.summary.artworkURL, size: 600)

                VStack(alignment: .leading, spacing: 26) {
                    // Solid elevated artist header (ZERO gradients)
                    HStack(alignment: .center, spacing: 24) {
                        ArtworkImage(url: artwork, cornerRadius: 72, targetSize: 144)
                            .frame(width: 144, height: 144)
                            .clipShape(Circle())
                            .background(RushTheme.baseBackground, in: Circle())
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Artist")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(RushTheme.playingAccent)

                            Text(detail.title.isEmpty ? data.summary.title : detail.title)
                                .font(RushTheme.pageTitle(32))
                                .foregroundStyle(.white)
                                .lineLimit(2)

                            if let sub = detail.subtitle ?? data.summary.subtitle, !sub.isEmpty {
                                Text(sub)
                                    .font(.system(size: 13, weight: .medium))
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
                                                .font(.system(size: 13, weight: .semibold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                        }
                                        .buttonStyle(.glassProminent)
                                        .tint(RushTheme.playingAccent)

                                        Button {
                                            if let random = detail.tracks.randomElement() {
                                                appState.engine.isShuffleEnabled = true
                                                appState.engine.play(track: random, inQueue: detail.tracks)
                                            }
                                        } label: {
                                            Label("Shuffle", systemImage: "shuffle")
                                                .font(.system(size: 13, weight: .semibold))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                        }
                                        .buttonStyle(.glass)
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }

                        Spacer()
                    }
                    .padding(22)
                    .rushElevatedCard(cornerRadius: 16)
                    .padding(.horizontal, RushTheme.pageGutter)
                    .padding(.top, 18)

                    if let desc = detail.descriptionText, !desc.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("About")
                                .font(RushTheme.sectionTitle(18))
                                .foregroundStyle(.white)
                            Text(desc)
                                .font(.system(size: 13))
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(4)
                        }
                        .padding(.horizontal, RushTheme.pageGutter)
                    }

                    if !detail.tracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Top Songs")
                                .font(RushTheme.sectionTitle(20))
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
                                        .frame(width: 344)
                                        .id(colIdx)
                                    }
                                }
                                .padding(.horizontal, RushTheme.pageGutter)
                            }
                        }
                    }

                    if !data.albums.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Albums & Singles")
                                .font(RushTheme.sectionTitle(20))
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
                                                ArtworkImage(url: album.highResArtworkURL, cornerRadius: 10, targetSize: 156)
                                                    .frame(width: 156, height: 156)
                                                    .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                                Text(album.title)
                                                    .font(RushTheme.cardTitle)
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)
                                                    .frame(width: 156, alignment: .leading)

                                                if let sub = album.subtitle, !sub.isEmpty {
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
                .padding(.bottom, 36)
            } else {
                ContentUnavailableView(
                    "Artist Unavailable",
                    systemImage: "music.mic",
                    description: Text("Could not load artist details.")
                )
                .frame(maxWidth: .infinity, minHeight: 360)
            }
        }
        .background(Color.clear)
    }
}
