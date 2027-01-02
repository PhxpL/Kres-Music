import RushCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Environment(\.dynamicTypeSize) private var textSize
    @Namespace private var sortNamespace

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
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)

                    Spacer()

                    Button("Import from Apple Music or Spotify", systemImage: "square.and.arrow.down") {
                        appState.showImportSheet = true
                    }
                    .buttonStyle(.rush)
                    if appState.isSignedIn { sortPicker }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)

                // Quick Links
                HStack(spacing: 14) {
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

    private var albumColumn: GridItem {
        GridItem(.adaptive(minimum: 156, maximum: 192), spacing: 16)
    }

    private var sortPicker: some View {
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
                        .padding(.horizontal, 12)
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
        .rushContentControlSurface(in: Capsule())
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
        let shape = RoundedRectangle(cornerRadius: RushTheme.heroCardRadius, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous)
                        .fill(tint.opacity(tint == .white ? 0.12 : 0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: RushTheme.hairlineWidth)
                        )
                        .frame(width: 44, height: 44)
                    Image(systemName: systemImage)
                        .font(.kres(.title3, weight: .semibold))
                        .foregroundStyle(tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.kres(.subhead, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.kres(.caption))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.kres(.caption, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(RushTheme.heroCardPadding)
            .rushElevatedCard(cornerRadius: RushTheme.heroCardRadius)
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .rushCardFocusRing(shape: shape)
    }
}

struct ArtistDetailView: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let data: ArtistPageData?
    let isLoading: Bool

    @Environment(AppState.self) private var appState
    @State private var showsFullAbout = false
    @State private var cachedArtworkURL: URL?
    @State private var cachedTopTracks: [Track] = []
    @State private var cachedTopColumns: [[Track]] = []

    private let coverSide: CGFloat = 156

    var body: some View {
        RushPullToRefreshScrollView(
            isRefreshing: data != nil && isLoading,
            onRefresh: { appState.refreshCurrentPage() }
        ) {
            if isLoading && data == nil {
                ArtistDetailSkeleton()
            } else if let data {
                let detail = data.detail

                VStack(alignment: .leading, spacing: 26) {
                    // Solid elevated artist header (ZERO gradients)
                    let side: CGFloat = 144
                    HStack(spacing: 24) {
                        ArtworkImage(url: cachedArtworkURL, cornerRadius: side / 2, targetSize: side)
                            .frame(width: side, height: side)
                            .clipShape(Circle())
                            .background(RushTheme.baseBackground, in: Circle())
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Artist")
                                .font(.kres(.caption, weight: .semibold))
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
                                    .font(.kres(.body, weight: .medium))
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

                        Spacer()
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

                            PagedHorizontalShelf(itemCount: cachedTopColumns.count) {
                                LazyHStack(alignment: .top, spacing: 14) {
                                    ForEach(cachedTopColumns.indices, id: \.self) { colIdx in
                                        VStack(spacing: 2) {
                                            ForEach(cachedTopColumns[colIdx]) { track in
                                                CompactTrackRowView(track: track, queue: cachedTopTracks)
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
        .onAppear { recomputeArtistCaches() }
        .onChange(of: data?.summary.browseId) {
            showsFullAbout = false
            recomputeArtistCaches()
        }
        .onChange(of: data?.detail.artworkURL) { recomputeArtistArtwork() }
        .onChange(of: data?.detail.tracks) { recomputeArtistTopTracks() }
    }

    private func recomputeArtistCaches() {
        recomputeArtistArtwork()
        recomputeArtistTopTracks()
    }

    private func recomputeArtistArtwork() {
        guard let data else {
            cachedArtworkURL = nil
            return
        }
        let rawArtwork = data.detail.artworkURL ?? data.summary.artworkURL
        if rawArtwork == data.summary.artworkURL {
            cachedArtworkURL = data.summary.highResArtworkURL
        } else {
            cachedArtworkURL = ArtworkURLHelper.upgrade(rawArtwork, size: 1200)
        }
    }

    private func recomputeArtistTopTracks() {
        guard let data else {
            cachedTopTracks = []
            cachedTopColumns = []
            return
        }
        let topTracks = Array(data.detail.tracks.prefix(20))
        cachedTopTracks = topTracks
        cachedTopColumns = stride(from: 0, to: topTracks.count, by: 4).map {
            Array(topTracks[$0..<min($0 + 4, topTracks.count)])
        }
    }
}
