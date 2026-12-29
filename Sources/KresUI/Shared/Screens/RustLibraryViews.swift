import KresCoreBindings
import RushCore
import SwiftUI

/// Shared opaque grouped card surface for the **content layer** (per Apple Liquid Glass HIG:
/// never put Liquid Glass on content cards).
struct OpaqueContentCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.5)
        )
    }
}

/// Virtualized opaque grouped card using `LazyVStack` so long Download / Local Library lists
/// only materialize visible rows instead of thousands of SwiftUI views eagerly on MainActor.
private struct LazyOpaqueContentCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            content()
        }
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.5)
        )
    }
}

/// Non-secret in-memory snapshots keyed by `AppState.rustLibraryRefreshToken` so revisiting
/// Downloads, Local Library, or Replay doesn't re-query Rust SQLite on every appear.
@MainActor
private enum RustLibraryViewCache {
    static var downloads: [FfiDownloadRecord]?
    static var downloadsToken: Int?
    static var localTracks: [FfiLocalTrack]?
    static var localTracksToken: Int?
    static var history: [HeardSong]?
    static var historyToken: Int?
}

// MARK: - Downloads View

struct DownloadsView: View {
    @Environment(AppState.self) private var appState
    @State private var rustCore = RustCoreBridge.shared
    @State private var downloads: [FfiDownloadRecord] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Downloads")
                            .font(RushTheme.pageTitle(28))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)
                        Text("Songs you can play without internet")
                            .font(.kres(13))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    Spacer()
                    Button {
                        let token = appState.rustLibraryRefreshToken
                        Task {
                            let loaded = await rustCore.listDownloadsAsync()
                            downloads = loaded
                            RustLibraryViewCache.downloads = loaded
                            RustLibraryViewCache.downloadsToken = token
                        }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.rush)
                }

                if downloads.isEmpty {
                    ContentUnavailableView(
                        "No Offline Downloads",
                        systemImage: "arrow.down.circle",
                        description: Text("Downloaded songs appear here.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    LazyOpaqueContentCard {
                        ForEach(Array(downloads.enumerated()), id: \.element.trackId) { idx, item in
                            downloadRow(item, showDivider: idx + 1 < downloads.count)
                        }
                    }
                }
            }
            .padding([.horizontal, .bottom], RushTheme.pageGutter)
            .padding(.top, 16)
        }
        .shrinksPlayerBar()
        .task(id: appState.rustLibraryRefreshToken) {
            let token = appState.rustLibraryRefreshToken
            if RustLibraryViewCache.downloadsToken == token, let cached = RustLibraryViewCache.downloads {
                downloads = cached
                return
            }
            let loaded = await rustCore.listDownloadsAsync()
            guard !Task.isCancelled else { return }
            downloads = loaded
            RustLibraryViewCache.downloads = loaded
            RustLibraryViewCache.downloadsToken = token
        }
    }

    private func downloadRow(_ item: FfiDownloadRecord, showDivider: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(appState.accent)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle(for: item))
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                }

                Spacer()

                Button(role: .destructive) {
                    let targetId = item.trackId
                    let token = appState.rustLibraryRefreshToken
                    Task {
                        await rustCore.deleteDownloadAsync(trackId: targetId)
                        let loaded = await rustCore.listDownloadsAsync()
                        downloads = loaded
                        RustLibraryViewCache.downloads = loaded
                        RustLibraryViewCache.downloadsToken = token
                    }
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.rushIcon)
                .controlSize(.small)
                .iconHelp("Remove Download")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if showDivider {
                Divider()
                    .opacity(0.14)
                    .padding(.leading, 54)
            }
        }
    }

    private func subtitle(for item: FfiDownloadRecord) -> String {
        let mb = Double(item.sizeBytes) / (1024.0 * 1024.0)
        let codec = item.codec?.uppercased() ?? "AUDIO"
        let bitrate = item.bitrateKbps.map { " · \($0) kbps" } ?? ""
        return "\(codec)\(bitrate) · \(String(format: "%.1f MB", mb))"
    }
}

// MARK: - Local Library View

struct LocalLibraryView: View {
    @Environment(AppState.self) private var appState
    @State private var rustCore = RustCoreBridge.shared
    @State private var tracks: [FfiLocalTrack] = []
    @State private var statusMessage: String = ""
    @State private var isScanning: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Local Library")
                            .font(RushTheme.pageTitle(28))
                            .accessibilityAddTraits(.isHeader)
                            .foregroundStyle(.white)
                        Text("Songs on this Mac: FLAC, ALAC, M4A, MP3, Opus and WAV")
                            .font(.kres(13))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    Spacer()
                    Button { pickAndScanFolder() } label: {
                        if isScanning {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Scanning…")
                            }
                        } else {
                            Label("Add Folder…", systemImage: "folder.badge.plus")
                        }
                    }
                    .buttonStyle(.rushProminent)
                    .disabled(isScanning)
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage).font(.kres(12)).foregroundStyle(RushTheme.secondaryText)
                }

                let visibleTracks = filteredTracks
                let playableQueue = visibleTracks.map(Self.playableTrack)
                if tracks.isEmpty {
                    ContentUnavailableView(
                        "No Music Added Yet",
                        systemImage: "folder",
                        description: Text("Add a folder to see its music here.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else if visibleTracks.isEmpty {
                    ContentUnavailableView(
                        "All Local Files Filtered",
                        systemImage: "line.3.horizontal.decrease.circle",
                        description: Text("Turn off \"Filter Non-Music Local Audio\" in Settings to show short clips and recordings.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    LazyOpaqueContentCard {
                        ForEach(Array(visibleTracks.enumerated()), id: \.element.id) { idx, track in
                            LocalTrackRow(
                                track: track,
                                playableTrack: playableQueue[idx],
                                queue: playableQueue,
                                showDivider: idx + 1 < visibleTracks.count
                            )
                        }
                    }
                }
            }
            .padding([.horizontal, .bottom], RushTheme.pageGutter)
            .padding(.top, 16)
        }
        .shrinksPlayerBar()
        .task(id: appState.rustLibraryRefreshToken) {
            let token = appState.rustLibraryRefreshToken
            if RustLibraryViewCache.localTracksToken == token, let cached = RustLibraryViewCache.localTracks {
                tracks = cached
                return
            }
            let loaded = await rustCore.listLocalTracksAsync()
            guard !Task.isCancelled else { return }
            tracks = loaded
            RustLibraryViewCache.localTracks = loaded
            RustLibraryViewCache.localTracksToken = token
        }
    }

    private var filteredTracks: [FfiLocalTrack] {
        Self.filterTracks(tracks, filterNonMusic: appState.filterNonMusicLocalAudio)
    }

    static func filterTracks(_ tracks: [FfiLocalTrack], filterNonMusic: Bool) -> [FfiLocalTrack] {
        guard filterNonMusic else { return tracks }
        return tracks.filter { track in
            if let ms = track.durationMs, ms > 0, ms < 30_000 {
                return false
            }
            let lower = track.title.lowercased()
            if lower.contains("voice memo") || lower.contains("new recording") || lower.hasPrefix("recording ") {
                return false
            }
            return true
        }
    }

    static func playableTrack(_ file: FfiLocalTrack) -> Track {
        Track(
            id: file.id,
            title: file.title,
            artists: file.artist.map { [ArtistRef(name: $0)] } ?? [],
            album: file.album.map { AlbumRef(name: $0) },
            durationSeconds: file.durationMs.map { TimeInterval($0) / 1000 }
        )
    }

    private func pickAndScanFolder() {
        guard let url = FilePanel.openFolder(prompt: String(localized: "Add Folder…")) else { return }

        isScanning = true
        statusMessage = String(localized: "Scanning \(url.lastPathComponent)…")
        let folderPath = url.path
        let folderName = url.lastPathComponent
        let token = appState.rustLibraryRefreshToken
        Task {
            defer { isScanning = false }
            do {
                let count = try await rustCore.scanLocalFolderAsync(folderPath)
                let loaded = await rustCore.listLocalTracksAsync()
                tracks = loaded
                RustLibraryViewCache.localTracks = loaded
                RustLibraryViewCache.localTracksToken = token
                statusMessage = String(localized: "Audio files found in \(folderName): \(count)")
            } catch {
                statusMessage = String(localized: "Scan failed: \(error.localizedDescription)")
            }
        }
    }
}

private struct LocalTrackRow: View {
    let track: FfiLocalTrack
    let playableTrack: Track
    let queue: [Track]
    let showDivider: Bool

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var isHovering = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var isCurrent: Bool { appState.engine.currentTrack?.id == track.id }
    private var isActivePlaying: Bool { isCurrent && appState.engine.isPlaying }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                appState.engine.play(track: playableTrack, inQueue: queue)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isCurrent ? (isActivePlaying ? "speaker.wave.2.fill" : "play.fill") : "waveform")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isCurrent ? .white : appState.accent)
                        .frame(width: 28, height: 28)
                        .background(
                            isCurrent ? appState.accent.opacity(0.28) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.kres(13, weight: isCurrent ? .bold : .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(track.artist ?? String(localized: "Unknown Artist"))
                            .font(.kres(11))
                            .foregroundStyle(isCurrent ? .white.opacity(0.78) : RushTheme.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    if let codec = track.codec?.uppercased() {
                        Text(codec)
                            .font(.kres(10, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.76))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }

                    if SystemDevice.isTouch {
                        Color.clear.frame(width: 28, height: 1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(rowBackground)
                .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.985, pressedOpacity: 0.94))
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            .onHover { hovering in withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) { isHovering = hovering } }
            .contextMenu { TrackContextMenu(track: playableTrack, queue: queue) }
            .overlay(alignment: .trailing) {
                if SystemDevice.isTouch { TrackMenuButton(track: playableTrack, queue: queue).padding(.trailing, 8) }
            }

            if showDivider { Divider().opacity(0.14).padding(.leading, 54) }
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if isCurrent || isHovering {
            let color = appState.followsSongColor ? appState.accent : .white
            let fillOpacity = appState.followsSongColor ? (isCurrent ? 0.22 : 0.14) : (isCurrent ? 0.12 : 0.08)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(color.opacity(fillOpacity))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(color.opacity(isCurrent ? 0.36 : 0.20), lineWidth: 0.75)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
        }
    }
}

// MARK: - Replay View

struct ReplayView: View {
    @Environment(AppState.self) private var appState
    @State private var rustCore = RustCoreBridge.shared
    @State private var windowDays: UInt32 = 30
    @State private var summary: FfiReplaySummary?
    @State private var isSharing = false
    @State private var page = ReplayPage.overview
    @State private var history: [HeardSong] = []
    @Environment(\.dynamicTypeSize) private var textSize

    private var hasPages: Bool { AppFeature.support.isAvailable() }

    private var pagePicker: some View {
        Picker("Replay", selection: $page) {
            ForEach(ReplayPage.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var shareTitle: String {
        switch windowDays {
        case 7: String(localized: "My week in music")
        case 30: String(localized: "My month in music")
        default: String(localized: "My music")
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Replay").font(RushTheme.pageTitle(28)).accessibilityAddTraits(.isHeader).foregroundStyle(.white)
            Text(SystemDevice.isTouch ? "Your listening history. It stays on this device." : "Your listening history. It stays on this Mac.")
                .font(.kres(13)).foregroundStyle(RushTheme.secondaryText)
        }
    }

    private var rangePicker: some View {
        Picker("Range", selection: $windowDays) {
            Text("7 days").tag(UInt32(7))
            Text("30 days").tag(UInt32(30))
            Text("All time").tag(UInt32(0))
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
    }

    private var shareButton: some View {
        Button("Share…", systemImage: "square.and.arrow.up") { isSharing = true }
            .buttonStyle(.rush)
            .fixedSize()
            .disabled((summary?.totalPlays ?? 0) == 0)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // The picker gets a row of its own where its words are long or the window is small.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        heading
                        Spacer()
                        rangePicker
                        shareButton
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        if SystemDevice.isTouch {
                            SideOrBelow(minimumText: textSize.isAccessibilitySize ? 400 : 130) {
                                heading
                                shareButton
                            }
                        } else {
                            HStack(alignment: .firstTextBaseline) {
                                heading
                                Spacer()
                                shareButton
                            }
                        }
                        rangePicker
                    }
                }

                if hasPages { pagePicker }

                if summary == nil {
                    ProgressView("Loading…")
                        .frame(maxWidth: .infinity, minHeight: 280)
                } else if page == .habits {
                    HabitsPage(habits: ListeningHabits(history, dayCount: windowDays == 0 ? nil : Int(windowDays), now: Date()))
                } else if page == .timeMachine {
                    TimeMachinePage(machine: TimeMachine(history, now: Date()))
                } else if page == .artistCards {
                    ArtistCardsPage(cards: ArtistCard.collection(from: history))
                } else if let summary, summary.totalPlays > 0 {
                    (textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))) {
                        statCard(title: "Plays", value: "\(summary.totalPlays)")
                        statCard(title: "Minutes listened", value: "\(summary.totalMinutes)")
                        statCard(title: "Artists", value: "\(summary.topArtists.count)")
                    }
                    // As high as the highest, where a name takes two lines.
                    .fixedSize(horizontal: false, vertical: true)

                    if !summary.topTracks.isEmpty {
                        Text("Top Songs")
                            .font(.kres(14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .accessibilityAddTraits(.isHeader)
                        OpaqueContentCard {
                            ForEach(Array(summary.topTracks.enumerated()), id: \.element.key) { idx, entry in
                                if let track = replayTrack(entry) {
                                    replayButton(rank: idx + 1, entry: entry) {
                                        appState.engine.play(track: track, inQueue: summary.topTracks.compactMap(replayTrack))
                                    }
                                } else {
                                    replayRow(rank: idx + 1, entry: entry)
                                }
                                if idx + 1 < summary.topTracks.count {
                                    Divider().opacity(0.14).padding(.leading, 44)
                                }
                            }
                        }
                    }

                    if !summary.topArtists.isEmpty {
                        Text("Top Artists")
                            .font(.kres(14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .accessibilityAddTraits(.isHeader)
                        OpaqueContentCard {
                            ForEach(Array(summary.topArtists.enumerated()), id: \.element.key) { idx, entry in
                                // The history keeps an artist's name only, so it is looked up by name.
                                replayButton(rank: idx + 1, entry: entry) {
                                    appState.openArtist(id: nil, name: entry.label)
                                }
                                if idx + 1 < summary.topArtists.count {
                                    Divider().opacity(0.14).padding(.leading, 44)
                                }
                            }
                        }
                    }
                } else {
                    NoReplayYet()
                }
            }
            .padding([.horizontal, .bottom], RushTheme.pageGutter)
            // Every page title at the same height.
            .padding(.top, 16)
        }
        .shrinksPlayerBar()
        .task(id: "\(windowDays)-\(appState.rustLibraryRefreshToken)") {
            let token = appState.rustLibraryRefreshToken
            if hasPages {
                if RustLibraryViewCache.historyToken == token, let cached = RustLibraryViewCache.history {
                    history = cached
                } else {
                    // Everything there is: the time machine goes back for years.
                    let loaded = await rustCore.recentPlaysAsync(days: 36_500).map(HeardSong.init)
                    guard !Task.isCancelled else { return }
                    history = loaded
                    RustLibraryViewCache.history = loaded
                    RustLibraryViewCache.historyToken = token
                }
            }
            let nextSummary = await rustCore.computeReplayAsync(days: windowDays, limit: 20)
            guard !Task.isCancelled else { return }
            summary = nextSummary
        }
        .sheet(isPresented: $isSharing) {
            if let summary {
                ReplayShareSheet(title: shareTitle, summary: summary, palette: appState.palette)
            }
        }
    }

    private func statCard(title: LocalizedStringKey, value: String) -> some View {
        OpaqueContentCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.kres(11, weight: .medium))
                    .foregroundStyle(RushTheme.secondaryText)
                Text(value)
                    .font(.kres(24, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Nil for a song that is not from YouTube, which has no video id to play.
    private func replayTrack(_ entry: FfiReplayEntry) -> Track? {
        guard entry.key.count == 11 else { return nil }
        return Track(
            id: entry.key,
            title: entry.label,
            artists: entry.subtitle.map { [ArtistRef(name: $0)] } ?? [],
            // The history keeps names only, so the cover comes from the song's id.
            artworkURL: URL(string: "https://i.ytimg.com/vi/\(entry.key)/mqdefault.jpg")
        )
    }

    private func replayButton(rank: Int, entry: FfiReplayEntry, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            replayRow(rank: rank, entry: entry)
                .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.99))
    }

    private func replayRow(rank: Int, entry: FfiReplayEntry) -> some View {
        HStack(spacing: 12) {
            Text("\(rank)")
                .font(.kres(12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(RushTheme.secondaryText)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.label)
                    .font(.kres(13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let sub = entry.subtitle, !sub.isEmpty {
                    Text(sub)
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }
            }

            Spacer()

            Text("\(entry.playCount)× · \(entry.totalMs / 60_000) min")
                .font(.kres(11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(RushTheme.secondaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
