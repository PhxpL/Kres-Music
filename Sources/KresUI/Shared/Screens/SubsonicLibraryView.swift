import RushCore
import SwiftUI

/// In-memory session cache for Subsonic albums/playlists keyed strictly by server identity
/// (never stores passwords, salts, or tokens, and never touches disk).
@MainActor
private enum SubsonicLibraryCache {
    struct Key: Equatable {
        let id: String
        let baseURL: String
        let username: String
        let recentAlbumsCount: Int
    }

    struct Entry {
        let key: Key
        let albums: [SubsonicAlbum]
        let playlists: [SubsonicPlaylist]
        let fetchedAt: Date
    }

    private static let ttl: TimeInterval = 300
    private static var entry: Entry?
    static var lastRefreshToken: Int?

    static func cached(for key: Key, now: Date = Date()) -> Entry? {
        guard let current = entry else { return nil }
        if current.key != key || now.timeIntervalSince(current.fetchedAt) >= ttl {
            entry = nil
            return nil
        }
        return current
    }

    static func store(key: Key, albums: [SubsonicAlbum], playlists: [SubsonicPlaylist], refreshToken: Int) {
        entry = Entry(key: key, albums: albums, playlists: playlists, fetchedAt: Date())
        lastRefreshToken = refreshToken
    }

    static func clear() {
        entry = nil
        lastRefreshToken = nil
    }
}

/// Browse and play albums, playlists, and search results from a Subsonic / Navidrome server (Beta).
struct SubsonicLibraryView: View {
    private struct ReloadKey: Equatable {
        let cacheKey: SubsonicLibraryCache.Key?
        let refreshToken: Int
    }

    @Environment(AppState.self) private var appState
    @State private var albums: [SubsonicAlbum] = []
    @State private var playlists: [SubsonicPlaylist] = []
    @State private var searchQuery = ""
    @State private var lastSearchedQuery = ""
    @State private var searchTracks: [Track] = []
    @State private var selectedTracks: [Track] = []
    @State private var selectedTitle: String?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var loadedKey: SubsonicLibraryCache.Key?

    private var currentCacheKey: SubsonicLibraryCache.Key? {
        guard let config = appState.subsonicConfig else { return nil }
        return SubsonicLibraryCache.Key(
            id: config.id,
            baseURL: config.baseURL,
            username: config.username,
            recentAlbumsCount: appState.customization.subsonicRecentAlbumsCount
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if let config = appState.subsonicConfig {
                    searchBar(config: config)

                    if let errorMessage {
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(RushTheme.destructive)
                            Text(errorMessage)
                                .font(.kres(13))
                                .foregroundStyle(.white.opacity(0.86))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("Retry") {
                                Task { await reload(force: true) }
                            }
                            .buttonStyle(.rushProminent)
                            .controlSize(.small)
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedQuery.isEmpty {
                        if !searchTracks.isEmpty {
                            trackListSection(title: "Search Results", tracks: searchTracks)
                        } else if isLoading {
                            ProgressView("Searching \(config.name)…")
                                .frame(maxWidth: .infinity, minHeight: 200)
                        } else if errorMessage == nil {
                            if lastSearchedQuery == trimmedQuery {
                                ContentUnavailableView(
                                    "No Matching Songs",
                                    systemImage: "magnifyingglass",
                                    description: Text("Try a different search term on \(config.name).")
                                )
                                .readableNotice()
                                .frame(maxWidth: .infinity, minHeight: 200)
                            } else {
                                ContentUnavailableView(
                                    "Search \(config.name)",
                                    systemImage: "magnifyingglass",
                                    description: Text("Press Return to search songs on \(config.name).")
                                )
                                .readableNotice()
                                .frame(maxWidth: .infinity, minHeight: 200)
                            }
                        }
                    } else if let selectedTitle, !selectedTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Button {
                                    self.selectedTitle = nil
                                    self.selectedTracks = []
                                } label: {
                                    Label("Back", systemImage: "chevron.left")
                                }
                                .buttonStyle(.rush)
                                .controlSize(.small)

                                Text(selectedTitle)
                                    .font(.kres(18, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Button {
                                    if let first = selectedTracks.first {
                                        appState.engine.play(track: first, inQueue: selectedTracks)
                                    }
                                } label: {
                                    Label("Play All", systemImage: "play.fill")
                                }
                                .buttonStyle(.rushProminent)
                                .controlSize(.small)
                            }
                            trackListSection(title: nil, tracks: selectedTracks)
                        }
                    } else {
                        if isLoading && albums.isEmpty && playlists.isEmpty {
                            ProgressView("Loading from \(config.name)…")
                                .frame(maxWidth: .infinity, minHeight: 200)
                        } else if playlists.isEmpty && albums.isEmpty {
                            if errorMessage == nil {
                                ContentUnavailableView(
                                    "Your Library Is Empty",
                                    systemImage: "music.note.list",
                                    description: Text("Add playlists or albums on \(config.name), then refresh.")
                                )
                                .readableNotice()
                                .frame(maxWidth: .infinity, minHeight: 240)
                            }
                        } else {
                            if !playlists.isEmpty {
                                playlistsSection(config: config)
                            }
                            if !albums.isEmpty {
                                albumsSection(config: config)
                            }
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "No Media Server Connected",
                        systemImage: "server.rack",
                        description: Text("Add your Navidrome or Subsonic server in Settings › Connections.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 260)
                }
            }
            .padding([.horizontal, .bottom], RushTheme.pageGutter)
            .padding(.top, 16)
        }
        .shrinksPlayerBar()
        .task(id: ReloadKey(cacheKey: currentCacheKey, refreshToken: appState.rustLibraryRefreshToken)) {
            let tokenChanged = SubsonicLibraryCache.lastRefreshToken.map { $0 != appState.rustLibraryRefreshToken } ?? false
            await reload(force: tokenChanged)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(appState.subsonicConfig?.name ?? "Media Server")
                        .font(RushTheme.pageTitle(28))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)
                    Text("Beta")
                        .font(.kres(11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.14), in: Capsule())
                }
                Text("Subsonic & Navidrome library")
                    .font(.kres(13))
                    .foregroundStyle(RushTheme.secondaryText)
            }
            Spacer()
            if appState.subsonicConfig != nil {
                Button {
                    Task { await reload(force: true) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.rush)
                .disabled(isLoading)
            }
        }
    }

    private func searchBar(config: SubsonicServerConfig) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.65))
            TextField("Search songs on \(config.name)…", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.kres(14))
                .foregroundStyle(.white)
                .onChange(of: searchQuery) { _, newValue in
                    if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        searchTracks = []
                        lastSearchedQuery = ""
                    }
                }
                .onSubmit {
                    Task { await runSearch(config: config) }
                }
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                    searchTracks = []
                    lastSearchedQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.62))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func playlistsSection(config: SubsonicServerConfig) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Playlists")
                .font(.kres(16, weight: .bold))
                .foregroundStyle(.white)
            OpaqueContentCard {
                ForEach(Array(playlists.enumerated()), id: \.element.id) { idx, playlist in
                    Button {
                        Task { await openPlaylist(playlist, config: config) }
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: playlist.coverArtURL, cornerRadius: 8, targetSize: 40)
                                .frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                    .font(.kres(13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("\(playlist.songCount) songs")
                                    .font(.kres(11.5))
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.42))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if idx + 1 < playlists.count {
                        Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 66)
                    }
                }
            }
        }
    }

    private func albumsSection(config: SubsonicServerConfig) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent Albums")
                .font(.kres(16, weight: .bold))
                .foregroundStyle(.white)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 14)], spacing: 14) {
                ForEach(albums) { album in
                    Button {
                        Task { await openAlbum(album, config: config) }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ArtworkImage(url: album.coverArtURL, cornerRadius: 12, targetSize: 160)
                                .aspectRatio(1, contentMode: .fit)
                            Text(album.name)
                                .font(.kres(13, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(album.artist)
                                .font(.kres(11.5))
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func trackListSection(title: String?, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.kres(16, weight: .bold))
                    .foregroundStyle(.white)
            }
            OpaqueContentCard {
                ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                    Button {
                        appState.engine.play(track: track, inQueue: tracks)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 38)
                                .frame(width: 38, height: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(track.title)
                                        .font(.kres(13.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if track.isExplicit {
                                        ExplicitBadge(style: .compact)
                                    }
                                }
                                Text(track.artistDisplay)
                                    .font(.kres(11.5))
                                    .foregroundStyle(.white.opacity(0.62))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let duration = track.durationSeconds {
                                Text(formatTimeDuration(duration))
                                    .font(.kres(11.5))
                                    .monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.56))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if idx + 1 < tracks.count {
                        Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 64)
                    }
                }
            }
        }
    }

    private func clearDisplayedState() {
        albums = []
        playlists = []
        searchTracks = []
        lastSearchedQuery = ""
        selectedTracks = []
        selectedTitle = nil
        errorMessage = nil
        loadedKey = nil
    }

    private func reload(force: Bool = false) async {
        guard let config = appState.subsonicConfig, let key = currentCacheKey else {
            SubsonicLibraryCache.clear()
            clearDisplayedState()
            return
        }
        if loadedKey != nil, loadedKey != key {
            SubsonicLibraryCache.clear()
            clearDisplayedState()
        }
        let refreshToken = appState.rustLibraryRefreshToken
        if !force, let hit = SubsonicLibraryCache.cached(for: key) {
            albums = hit.albums
            playlists = hit.playlists
            errorMessage = nil
            loadedKey = key
            SubsonicLibraryCache.lastRefreshToken = refreshToken
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let albumsTask = SubsonicClient.recentAlbums(config: config, size: key.recentAlbumsCount)
            async let playlistsTask = SubsonicClient.playlists(config: config)
            let (loadedAlbums, loadedPlaylists) = try await (albumsTask, playlistsTask)
            guard !Task.isCancelled, currentCacheKey == key else { return }
            albums = loadedAlbums
            playlists = loadedPlaylists
            loadedKey = key
            SubsonicLibraryCache.store(key: key, albums: loadedAlbums, playlists: loadedPlaylists, refreshToken: refreshToken)
        } catch {
            guard !Task.isCancelled, currentCacheKey == key else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func openAlbum(_ album: SubsonicAlbum, config: SubsonicServerConfig) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            selectedTracks = try await SubsonicClient.albumTracks(config: config, albumId: album.id)
            selectedTitle = album.name
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func openPlaylist(_ playlist: SubsonicPlaylist, config: SubsonicServerConfig) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            selectedTracks = try await SubsonicClient.playlistTracks(config: config, playlistId: playlist.id)
            selectedTitle = playlist.name
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runSearch(config: SubsonicServerConfig) async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchTracks = []
            lastSearchedQuery = ""
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            searchTracks = try await SubsonicClient.search(config: config, query: trimmed)
            lastSearchedQuery = trimmed
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Settings › Connections card for configuring a Subsonic / Navidrome server.
struct SubsonicSettingsGroup: View {
    @Environment(AppState.self) private var appState
    @State private var name = ""
    @State private var baseURL = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isTesting = false
    @State private var statusMessage: String?
    @State private var isError = false

    var body: some View {
        @Bindable var custom = appState.customization

        SettingsGroup("Subsonic / Navidrome (Beta)") {
            if let existing = appState.subsonicConfig {
                SettingsRow(
                    LocalizedStringKey(existing.name),
                    subtitle: "\(existing.username) @ \(existing.baseURL)",
                    icon: "server.rack"
                ) {
                    HStack(spacing: 8) {
                        Button("Test") {
                            Task { await test(config: existing) }
                        }
                        .disabled(isTesting)

                        Button("Disconnect", role: .destructive) {
                            SubsonicLibraryCache.clear()
                            appState.clearSubsonicConfig()
                            statusMessage = nil
                        }
                    }
                }
                SettingsRow("Streaming Bitrate", icon: "waveform") {
                    Picker("Streaming Bitrate", selection: $custom.subsonicMaxBitrate) {
                        Text("Original (Lossless)").tag(0)
                        Text("320 kbps").tag(320)
                        Text("192 kbps").tag(192)
                        Text("128 kbps").tag(128)
                    }
                    .controlSize(.regular)
                    .tint(.white)
                }
                SettingsRow("Recent Albums to Load", icon: "square.grid.2x2") {
                    Picker("Recent Albums to Load", selection: $custom.subsonicRecentAlbumsCount) {
                        Text("12").tag(12)
                        Text("24").tag(24)
                        Text("48").tag(48)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.regular)
                }
                SettingsToggle("Include in Quick Search", icon: "magnifyingglass", isOn: $custom.quickSearchIncludeSubsonic)
            } else {
                VStack(spacing: 10) {
                    FieldRow {
                        SettingsField("Server Name (e.g. Navidrome)", text: $name)
                        SettingsField("Server URL (https://…)", text: $baseURL)
                    }
                    FieldRow {
                        SettingsField("Username", text: $username)
                        SettingsField("Password", text: $password, isSecret: true)
                        Button("Connect") {
                            Task { await connect() }
                        }
                        .buttonStyle(.rushProminent)
                        .disabled(isTesting || !draftConfig.isValid)
                    }
                }
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.kres(12, weight: .medium))
                    .foregroundStyle(isError ? RushTheme.destructive : .green)
            }
        }
    }

    private var draftConfig: SubsonicServerConfig {
        SubsonicServerConfig(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Media Server" : name,
            baseURL: baseURL,
            username: username,
            password: password
        )
    }

    private func connect() async {
        let config = draftConfig
        guard config.isValid else { return }
        isTesting = true
        statusMessage = nil
        isError = false
        defer { isTesting = false }
        do {
            let version = try await SubsonicClient.ping(config: config)
            SubsonicLibraryCache.clear()
            appState.saveSubsonicConfig(config)
            password = ""
            statusMessage = "Connected (\(version))"
        } catch {
            isError = true
            statusMessage = error.localizedDescription
        }
    }

    private func test(config: SubsonicServerConfig) async {
        isTesting = true
        statusMessage = nil
        isError = false
        defer { isTesting = false }
        do {
            let version = try await SubsonicClient.ping(config: config)
            statusMessage = "Server reachable (\(version))"
        } catch {
            isError = true
            statusMessage = error.localizedDescription
        }
    }
}
