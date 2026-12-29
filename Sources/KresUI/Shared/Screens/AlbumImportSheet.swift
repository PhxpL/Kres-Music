import RushCore
import SwiftUI
import UniformTypeIdentifiers

/// Paste an Apple Music or Spotify album or playlist link, check the matches, and save them as a YouTube Music playlist.
struct AlbumImportSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass

    private enum Phase: Equatable {
        case link
        case matching(done: Int, total: Int)
        case review
        case creating
    }

    @State private var linkText = ""
    @State private var phase: Phase = .link
    @State private var draft: AlbumImportDraft?
    @State private var errorMessage: String?
    @State private var task: Task<Void, Never>?
    @State private var isSigningIn = false
    @State private var isImportingFile = false
    @State private var spotifyPlaylists: [SpotifyPlaylistItem] = []
    @State private var selectedSpotifySource = Self.likedSongsID
    @State private var isLoadingSpotifyPlaylists = false

    /// Where the songs being shown came from; the text may have changed since.
    @State private var sourceName = ImportLink.Service.appleMusic.rawValue

    private static let likedSongsID = "__liked_songs__"

    private static let importContentTypes: [UTType] = {
        var types: [UTType] = [.commaSeparatedText, .plainText, .xml]
        for ext in ["m3u", "m3u8", "pls", "xspf"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        return types
    }()

    private var link: ImportLink? { ImportLink(linkText) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import from Apple Music, Spotify, or File")
                .font(.kres(17, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(
                """
                Paste an album or playlist link, or import an Apple Music XML, Exportify CSV, \
                M3U/M3U8, PLS, or XSPF file. KresMusic finds each song on YouTube Music and saves them as a private playlist.
                """
            )
                .font(.kres(12))
                .foregroundStyle(RushTheme.secondaryText)

            HStack {
                TextField("https://music.apple.com/… or https://open.spotify.com/…", text: $linkText)
                    .textFieldStyle(.roundedBorder)
                    .disabled(phase != .link && phase != .review)
                    .onSubmit(find)
                    .onChange(of: linkText) { errorMessage = nil }
                Button("Find Songs", action: find)
                    .disabled(link == nil || (phase != .link && phase != .review))
            }

            HStack(spacing: 8) {
                Button {
                    isImportingFile = true
                } label: {
                    Label("Import CSV / M3U / XML…", systemImage: "doc.badge.plus")
                }
                .disabled(phase != .link && phase != .review)
                .help("Import Apple Music XML, Exportify CSV, M3U, M3U8, PLS, or XSPF playlist files")
                Text("Breaks Spotify’s 100-song limit and works for private playlists.")
                    .font(.kres(11))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                Spacer()
            }

            if appState.isSpotifyConnected {
                spotifyLibraryRow
            }

            if !linkText.isEmpty && link == nil {
                message(Text("That isn't an album or playlist link from Apple Music or Spotify."))
            }
            if let errorMessage {
                message(Text(errorMessage))
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer
        }
        .padding(20)
        .sheetSize(width: 520, height: 520)
        .buttonStyle(.rush)
        .background(RushTheme.elevatedSurface)
        .interactiveDismissDisabled(phase == .creating)
        // Presented from here so the link and the matched songs survive signing in.
        .sheet(isPresented: $isSigningIn) {
            YouTubeLoginSheet { accountInfo in
                appState.completeSignIn(accountInfo)
            }
            .environment(appState)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .fileImporter(
            isPresented: $isImportingFile,
            allowedContentTypes: Self.importContentTypes,
            allowsMultipleSelection: false,
            onCompletion: handleFileImport
        )
        .onDisappear {
            if phase != .creating { task?.cancel() }
        }
        .task(id: appState.isSpotifyConnected) {
            guard appState.isSpotifyConnected else {
                spotifyPlaylists = []
                return
            }
            await loadSpotifyPlaylists()
        }
    }

    private var spotifyLibraryRow: some View {
        HStack(spacing: 8) {
            Text("Your Spotify Library")
                .font(.kres(12, weight: .semibold))
                .foregroundStyle(RushTheme.primaryText)
                .fixedSize()

            Picker("Spotify Source", selection: $selectedSpotifySource) {
                Text("Liked Songs").tag(Self.likedSongsID)
                ForEach(spotifyPlaylists) { playlist in
                    Text("\(playlist.name) (\(playlist.trackCount))").tag(playlist.id)
                }
            }
            .labelsHidden()
            .disabled(phase != .link && phase != .review)

            if isLoadingSpotifyPlaylists {
                ProgressView()
                    .controlSize(.small)
            }

            Button("Load", action: loadSelectedSpotifySource)
                .disabled(phase != .link && phase != .review)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        }
    }

    private func message(_ text: Text) -> some View {
        text
            .font(.kres(12))
            .foregroundStyle(RushTheme.destructive)
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .link:
            ContentUnavailableView(
                "Paste a link or pick a file",
                systemImage: "music.note.list",
                description: Text(
                    """
                    Paste a public Apple Music or Spotify playlist link, \
                    or import an Apple Music XML / Exportify CSV / M3U / PLS / XSPF file above.
                    """
                )
            )
            .foregroundStyle(RushTheme.secondaryText)
        case .matching(let done, let total):
            if total == 0 {
                ProgressView("Reading from \(sourceName)…")
            } else {
                ProgressView("Finding songs… \(done) of \(total)", value: Double(done), total: Double(total))
                    .padding(.horizontal, 40)
            }
        case .review, .creating:
            if let draft {
                review(draft)
            }
        }
    }

    private func review(_ draft: AlbumImportDraft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(draft.album.title) — \(draft.album.artist)")
                .font(.kres(13, weight: .semibold))
                .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
            Text(summary(draft))
                .font(.kres(12))
                .foregroundStyle(RushTheme.secondaryText)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(draft.imports.indices, id: \.self) { index in
                        row(draft, at: index)
                        Divider()
                    }
                }
            }
        }
    }

    private func summary(_ draft: AlbumImportDraft) -> String {
        var parts = [String(localized: "\(draft.videoIds.count) of \(draft.imports.count) songs ready")]
        if draft.reviewCount > 0 { parts.append(String(localized: "\(draft.reviewCount) to check")) }
        if draft.notFoundCount > 0 { parts.append(String(localized: "\(draft.notFoundCount) not found")) }
        if draft.album.missingTrackCount > 0 {
            parts.append(String(localized: "\(draft.album.missingTrackCount) not listed by \(sourceName)"))
        }
        return parts.joined(separator: " • ")
    }

    private func row(_ draft: AlbumImportDraft, at index: Int) -> some View {
        let item = draft.imports[index]
        return HStack(spacing: 10) {
            switch item.match {
            case .matched:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("Matched")
            case .uncertain:
                let isPicked = draft.pickedID(at: index) != nil
                Image(systemName: isPicked ? "checkmark.circle.fill" : "questionmark.circle.fill")
                    .foregroundStyle(isPicked ? .green : .orange)
                    .accessibilityLabel(isPicked ? "Matched" : "Needs review")
            case .notFound:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(RushTheme.destructive)
                    .accessibilityLabel("Not found")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.source.title).font(.kres(13)).lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                Text(item.source.artist)
                    .font(.kres(11))
                    .foregroundStyle(RushTheme.secondaryText)
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
            }

            Spacer()

            if case .uncertain(let guesses) = item.match {
                Picker("Version for \(item.source.title)", selection: Binding(
                    get: { self.draft?.pickedID(at: index) },
                    set: { self.draft?.pick($0, at: index) }
                )) {
                    Text("Skip").tag(String?.none)
                    ForEach(guesses) { guess in
                        Text(label(guess)).tag(String?.some(guess.id))
                    }
                }
                .labelsHidden()
                .frame(width: 210)
            }
        }
        .padding(.vertical, 6)
        // Keeps the picker clear of the scroll bar.
        .padding(.trailing, 14)
    }

    private func label(_ track: Track) -> String {
        var text = "\(track.title) — \(track.artistDisplay)"
        // Two releases of a song often differ only by the album they are on.
        if let album = track.album?.name { text += " • \(album)" }
        if let duration = track.durationSeconds { text += " (\(formatTimeDuration(duration)))" }
        return text
    }

    private var footer: some View {
        // A phone has no room for the sign-in line beside the buttons.
        let isNarrow = SystemDevice.isTouch && sizeClass == .compact
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 10)) : AnyLayout(HStackLayout())
        return layout {
            if !appState.isSignedIn {
                HStack {
                    Text("Sign in to YouTube Music to save playlists.")
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                    Button("Sign In") { isSigningIn = true }
                        .controlSize(.small)
                }
            }
            if !isNarrow { Spacer() }
            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(phase == .creating)
                Button(phase == .creating ? "Creating…" : "Create Playlist", action: create)
                    .buttonStyle(.rushProminent)
                    .disabled(phase != .review || !appState.isSignedIn || draft?.videoIds.isEmpty != false)
            }
        }
    }

    private func loadSpotifyPlaylists() async {
        isLoadingSpotifyPlaylists = true
        defer { isLoadingSpotifyPlaylists = false }
        do {
            spotifyPlaylists = try await SpotifyAuthManager.shared.playlists()
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func loadSelectedSpotifySource() {
        guard phase == .link || phase == .review else { return }
        let selection = selectedSpotifySource
        let playlist = spotifyPlaylists.first { $0.id == selection }
        let title = selection == Self.likedSongsID
            ? String(localized: "Liked Songs")
            : (playlist?.name ?? String(localized: "Spotify Playlist"))

        task?.cancel()
        draft = nil
        errorMessage = nil
        sourceName = "Spotify"
        phase = .matching(done: 0, total: 0)
        task = Task {
            do {
                let tracks = if selection == Self.likedSongsID {
                    try await SpotifyAuthManager.shared.likedTracks()
                } else {
                    try await SpotifyAuthManager.shared.playlistTracks(id: selection)
                }
                guard !Task.isCancelled else { return }
                guard !tracks.isEmpty else {
                    throw SpotifyImportError.noSongs
                }
                await matchAlbum(ImportedAlbum(title: title, artist: "Spotify", tracks: tracks))
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                phase = .link
            }
        }
    }

    private func find() {
        guard let link, phase == .link || phase == .review else { return }
        task?.cancel()
        draft = nil
        errorMessage = nil
        phase = .matching(done: 0, total: 0)
        sourceName = link.service.rawValue
        task = Task {
            do {
                let album = try await link.album()
                await matchAlbum(album)
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
                phase = .link
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard phase == .link || phase == .review else { return }
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            task?.cancel()
            draft = nil
            errorMessage = nil
            sourceName = "File"
            phase = .matching(done: 0, total: 0)
            task = Task {
                do {
                    let parsed = try await Task.detached(priority: .userInitiated) {
                        let accessed = url.startAccessingSecurityScopedResource()
                        defer {
                            if accessed { url.stopAccessingSecurityScopedResource() }
                        }
                        return try PlaylistFileParser.parse(url: url)
                    }.value
                    guard !Task.isCancelled else { return }
                    sourceName = parsed.format.displayName
                    await matchAlbum(parsed.album)
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = error.localizedDescription
                    phase = .link
                }
            }
        }
    }

    private func matchAlbum(_ album: ImportedAlbum) async {
        do {
            phase = .matching(done: 0, total: album.tracks.count)
            let imports = try await AlbumMatcher().match(album) { done in
                await MainActor.run { phase = .matching(done: done, total: album.tracks.count) }
            }
            guard !Task.isCancelled else { return }
            draft = AlbumImportDraft(album: album, imports: imports)
            phase = .review
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            phase = .link
        }
    }

    private func create() {
        guard phase == .review, let draft else { return }
        errorMessage = nil
        phase = .creating
        // The sheet is gone by the time the library reloads, so hold the state itself.
        let appState = appState
        task = Task {
            do {
                let id = try await InnerTubeClient.shared.createPlaylist(
                    title: draft.album.title,
                    description: "\(draft.album.artist) — imported from \(sourceName)",
                    videoIds: draft.videoIds
                )
                // The playlist exists now, so nothing from here may offer to create it again.
                await InnerTubeClient.waitForSongs {
                    try await InnerTubeClient.shared.browsePlaylist(id: "VL\(id)")
                }
                dismiss()
                appState.openPlaylist(PlaylistSummary(
                    id: "VL\(id)", title: draft.album.title, subtitle: String(localized: "Playlist"),
                    artworkURL: nil, isAlbum: false, browseId: "VL\(id)"
                ))
                await appState.loadUserLibrary()
            } catch {
                errorMessage = error.localizedDescription
                phase = .review
            }
        }
    }
}
