import RushCore
import SwiftUI

struct TrackRowView: View {
    let track: Track
    let queue: [Track]
    let index: Int?
    var displayNumber: Int?
    var showArtwork: Bool = true
    var showAlbum: Bool = true
    var showZebra: Bool = false
    var showHairline: Bool = true

    @State private var isHovering = false
    @FocusState private var isLikeFocused: Bool
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var isCurrent: Bool {
        appState.engine.currentTrack?.id == track.id
    }

    private var isLiked: Bool {
        appState.isTrackLiked(track.id)
    }

    /// On an iPhone the song's name gets the room of its number, album and length.
    private var isNarrow: Bool { SystemDevice.isTouch && sizeClass == .compact }

    /// In a narrow row the name is too close to where a finger taps to play, so it is plain text there.
    /// "Go to Artist" stays in the row's menu.
    static func opensArtist(_ artist: ArtistRef?, isNarrow: Bool) -> Bool {
        !isNarrow && !(artist?.id ?? "").isEmpty
    }

    /// Beside a cover the number only counts the rows. Without one it is the song's place on the album.
    private var showsNumber: Bool { !(isNarrow && showArtwork) }

    private var pillRoom: CGFloat { SystemDevice.isTouch ? PlayerPill.rowRoom(isSmall: appState.isPlayerBarSmall) : 0 }

    @Environment(\.dynamicTypeSize) private var textSize
    private var nameLines: Int { textSize.isAccessibilitySize ? 3 : 1 }

    /// Gray is hard to read on the song color behind the playing row.
    private var subtitleColor: Color { isCurrent ? .white.opacity(0.75) : RushTheme.secondaryText }

    var body: some View {
        VStack(spacing: 0) {
            RushSwipeActionRow(
                leading: RushSwipeActionConfig(
                    title: "Play Next",
                    systemImage: "text.insert",
                    tint: appState.accent
                ) {
                    appState.playNext(track)
                },
                trailing: RushSwipeActionConfig(
                    title: isLiked ? "Unlike" : "Like",
                    systemImage: isLiked ? "heart.slash.fill" : "heart.fill",
                    tint: RushTheme.playingAccent
                ) {
                    appState.toggleLike(track: track)
                },
                reduceMotion: reduceMotion
            ) {
            Button {
                appState.engine.play(track: track, inQueue: queue)
            } label: {
                HStack(spacing: 12) {
                    if let index, showsNumber {
                        Text("\(displayNumber ?? (index + 1))")
                            .font(.kres(12, weight: isCurrent ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isCurrent ? .white : RushTheme.secondaryText)
                            .frame(width: 26, alignment: .trailing)
                    }

                    if showArtwork {
                        ZStack {
                            ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 44)
                                .frame(width: 44, height: 44)
                                .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .scaleEffect(isHovering && !reduceMotion ? 1.04 : 1.0)
                                .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)

                            if isCurrent || isHovering {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.black.opacity(0.55))
                                    .frame(width: 44, height: 44)
                                Image(systemName: (isCurrent && appState.engine.isPlaying) ? "speaker.wave.2.fill" : "play.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                        }
                    } else if isCurrent || isHovering {
                        Image(systemName: (isCurrent && appState.engine.isPlaying) ? "speaker.wave.2.fill" : "play.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 18)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(track.title)
                                .font(isCurrent ? RushTheme.rowTitleActive : RushTheme.rowTitle)
                                .foregroundStyle(RushTheme.primaryText)
                                .lineLimit(nameLines)

                            if track.isExplicit {
                                Text("E")
                                    .font(.kres(10, weight: .bold))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .frame(width: 16, height: 16)
                                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .accessibilityLabel("Explicit")
                            }
                        }

                        HStack(spacing: 4) {
                            if Self.opensArtist(track.artists.first, isNarrow: isNarrow), let artistId = track.artists.first?.id {
                                Button {
                                    appState.openArtist(id: artistId, name: track.artistDisplay)
                                } label: {
                                    Text(track.artistDisplay)
                                        .font(RushTheme.rowSubtitle)
                                        .foregroundStyle(subtitleColor)
                                        .lineLimit(nameLines)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text(track.artistDisplay)
                                    .font(RushTheme.rowSubtitle)
                                    .foregroundStyle(subtitleColor)
                                    .lineLimit(nameLines)
                            }
                            if isNarrow, let length = songLength(track.durationSeconds) {
                                Text(verbatim: "· \(length)")
                                    .font(RushTheme.rowSubtitle)
                                    .monospacedDigit()
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                                    .layoutPriority(1)
                            }
                        }
                    }
                    .frame(minWidth: 110, alignment: .leading)
                    .layoutPriority(1)

                    Spacer(minLength: isNarrow ? 0 : 12)

                    if showAlbum, !isNarrow, let album = track.album, !album.name.isEmpty {
                        if let albumId = album.id, !albumId.isEmpty {
                            Button {
                                appState.openPlaylist(
                                    PlaylistSummary(
                                        id: albumId,
                                        title: album.name,
                                        subtitle: track.artistDisplay,
                                        artworkURL: track.artworkURL,
                                        isAlbum: true,
                                        browseId: albumId
                                    )
                                )
                            } label: {
                                Text(album.name)
                                    .font(RushTheme.rowSubtitle)
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: 190, alignment: .trailing)
                            .layoutPriority(0)
                        } else {
                            Text(album.name)
                                .font(RushTheme.rowSubtitle)
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(1)
                                .frame(maxWidth: 190, alignment: .trailing)
                                .layoutPriority(0)
                        }
                    }

                    if SystemDevice.isTouch {
                        if isLiked {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(RushTheme.playingAccent)
                                .accessibilityLabel("Liked Music")
                        }
                    } else {
                        Button {
                            appState.toggleLike(track: track)
                        } label: {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(isLiked ? RushTheme.playingAccent : RushTheme.secondaryText)
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(RushPressStyle())
                        .focused($isLikeFocused)
                        .opacity((isHovering || isLiked || isLikeFocused) ? 1 : 0)
                        .iconHelp(isLiked ? "Unlike" : "Like")
                    }

                    if !isNarrow {
                        Text(songLength(track.durationSeconds) ?? "")
                            .font(.kres(12, weight: .regular))
                            .monospacedDigit()
                            .foregroundStyle(RushTheme.secondaryText)
                            .frame(minWidth: 46, alignment: .trailing)
                    }

                    // The room of the button that lies over the row.
                    if SystemDevice.isTouch { Color.clear.frame(width: isNarrow ? 24 : 32, height: 1) }
                }
                .padding(.horizontal, 12)
                .padding(.trailing, pillRoom)
                .padding(.vertical, 7)
                .background {
                    TrackRowSelection(
                        isCurrent: isCurrent,
                        isHovering: isHovering,
                        showZebra: showZebra && (index.map { $0 % 2 == 1 } ?? false),
                        cornerRadius: 10
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.985, pressedOpacity: 0.94))
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            // An artist with a button of their own is left out of the row's label.
            .accessibilityValue(Self.opensArtist(track.artists.first, isNarrow: isNarrow) ? track.artistDisplay : "")
            .accessibilityAction(named: isLiked ? "Unlike" : "Like") {
                appState.toggleLike(track: track)
            }
            .onHover { hovering in
                withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                    isHovering = hovering
                }
            }
            .contextMenu {
                TrackContextMenu(track: track, queue: queue)
            }
            .overlay(alignment: .trailing) {
                if SystemDevice.isTouch { TrackMenuButton(track: track, queue: queue).padding(.trailing, pillRoom) }
            }
            }

            if showHairline {
                RushHairline()
                    .padding(.leading, showArtwork ? 68 : (index != nil && showsNumber ? 48 : 12))
            }
        }
    }
}

/// Compact 48pt-art track row used in the 4-up Quick Picks and Artist Top Songs columns.
struct CompactTrackRowView: View {
    /// Before it grows with the text size setting. The name has a second line at the accessibility sizes.
    static func height(for textSize: DynamicTypeSize) -> CGFloat { textSize.isAccessibilitySize ? 78 : 60 }

    @ScaledMetric(relativeTo: .body) private var textPercent: CGFloat = 100
    private var height: CGFloat { Self.height(for: textSize) * max(1, textPercent / 100) }
    private var pillRoom: CGFloat { SystemDevice.isTouch ? PlayerPill.rowRoom(isSmall: appState.isPlayerBarSmall) : 0 }
    @Environment(\.dynamicTypeSize) private var textSize

    let track: Track
    let queue: [Track]

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var isCurrent: Bool {
        appState.engine.currentTrack?.id == track.id
    }

    var body: some View {
        Button {
            appState.engine.play(track: track, inQueue: queue)
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 48)
                        .frame(width: 48, height: 48)
                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .scaleEffect(isHovering && !reduceMotion ? 1.04 : 1.0)
                        .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)

                    if isCurrent || isHovering {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.55))
                            .frame(width: 48, height: 48)
                        Image(systemName: (isCurrent && appState.engine.isPlaying) ? "speaker.wave.2.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    let rowFont: Font = SystemDevice.isTouch
                        ? (isCurrent ? RushTheme.rowTitleActive : RushTheme.rowTitle)
                        : .kres(13, weight: isCurrent ? .semibold : .medium)
                    Text(track.title)
                        .font(rowFont)
                        .foregroundStyle(RushTheme.primaryText)
                        // The row grows with the text and has room for a second line.
                        .lineLimit(textSize.isAccessibilitySize ? 2 : 1)

                    Text(track.artistDisplay)
                        .font(RushTheme.rowSubtitle)
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if SystemDevice.isTouch {
                    // The room of the button that lies over the row.
                    Color.clear.frame(width: 32, height: 1)
                } else if isHovering {
                    Menu {
                        TrackContextMenu(track: track, queue: queue)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(RushTheme.secondaryText)
                            .frame(width: 26, height: 26)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 26)
                    .accessibilityLabel("More Options")
                }
            }
            .padding(.horizontal, 8)
            .padding(.trailing, pillRoom)
            .frame(height: height)
            .background {
                TrackRowSelection(
                    isCurrent: isCurrent,
                    isHovering: isHovering,
                    showZebra: false,
                    cornerRadius: 10
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.97))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: queue)
        }
        .overlay(alignment: .trailing) {
            if SystemDevice.isTouch { TrackMenuButton(track: track, queue: queue).padding(.trailing, pillRoom) }
        }
    }
}

/// What a right-click does on a Mac, as a button. It lies over the row and not in it, where a tap would play the song.
struct TrackMenuButton: View {
    let track: Track
    let queue: [Track]

    var body: some View {
        Menu {
            TrackContextMenu(track: track, queue: queue)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: TouchDesign.fingerSize, height: TouchDesign.fingerSize)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More Options")
        .accessibilityValue(track.title)
    }
}

/// What marks the playing row and the row under the pointer. Rows are content, so it is solid:
/// glass is for the controls, and here it would be drawn again for every row that scrolls by.
private struct TrackRowSelection: View {
    let isCurrent: Bool
    let isHovering: Bool
    let showZebra: Bool
    let cornerRadius: CGFloat

    @Environment(AppState.self) private var appState

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        if isCurrent || isHovering {
            let color = appState.followsSongColor ? appState.accent : .white
            shape
                .fill(color.opacity(appState.followsSongColor ? (isCurrent ? 0.24 : 0.16) : (isCurrent ? 0.14 : 0.09)))
                .overlay {
                    shape.strokeBorder(color.opacity(isCurrent ? 0.42 : 0.24), lineWidth: 0.75)
                }
        } else if showZebra {
            shape.fill(RushTheme.zebraStripe)
        } else {
            Color.clear
        }
    }
}

struct TrackContextMenu: View {
    let track: Track
    let queue: [Track]
    @Environment(AppState.self) private var appState

    static func queueMatches(_ lhs: [Track], _ rhs: [Track]) -> Bool {
        lhs.elementsEqual(rhs) { $0.id == $1.id }
    }

    var body: some View {
        Button("Play Now", systemImage: "play.fill") {
            let engine = appState.engine
            // Jump within the live queue instead of rebuilding (and reshuffling) it.
            if Self.queueMatches(queue, engine.queue),
               let index = engine.queue.firstIndex(where: { $0.id == track.id }) {
                engine.playQueueItem(at: index)
            } else {
                engine.play(track: track, inQueue: queue)
            }
        }
        Button("Play Next", systemImage: "text.insert") {
            appState.playNext(track)
        }
        Button("Add to Queue", systemImage: "text.append") {
            appState.addToQueue(track)
        }
        if let artist = track.artists.first, let artistId = artist.id, !artistId.isEmpty {
            Divider()
            Button("Go to Artist", systemImage: "music.mic") {
                appState.isNowPlayingExpanded = false
                appState.openArtist(id: artistId, name: artist.name)
            }
        }
        if let album = track.album, let albumId = album.id, !albumId.isEmpty {
            Button("Go to Album", systemImage: "square.stack") {
                appState.isNowPlayingExpanded = false
                appState.openPlaylist(
                    PlaylistSummary(
                        id: albumId,
                        title: album.name,
                        subtitle: track.artistDisplay,
                        artworkURL: track.artworkURL,
                        isAlbum: true,
                        browseId: albumId
                    )
                )
            }
        }
        if appState.isSignedIn {
            Divider()
            let liked = appState.isTrackLiked(track.id)
            Button(liked ? "Unlike" : "Like", systemImage: liked ? "heart.slash" : "heart") {
                appState.toggleLike(track: track)
            }
        }
        let disliked = appState.isTrackDisliked(track.id)
        Button(disliked ? "Remove Dislike" : "Dislike", systemImage: disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown") {
            appState.toggleDislike(track: track)
        }
        if track.isSubsonicTrack {
            Button("Download for Offline", systemImage: "arrow.down.circle") {
                let trackId = track.id
                Task {
                    guard let config = SubsonicStore.load() else { return }
                    let prefix = "\(SubsonicFiles.idPrefix)\(config.id):"
                    guard trackId.hasPrefix(prefix) else { return }
                    let songId = String(trackId.dropFirst(prefix.count))
                    guard !songId.isEmpty else { return }
                    _ = try? await SubsonicOfflineCache.shared.download(
                        config: config,
                        songId: songId,
                        trackId: trackId
                    )
                }
            }
        }
        Divider()
        Button("Song Info…", systemImage: "info.circle") {
            appState.openTrackInfo(track)
        }
        Button("Copy Title", systemImage: "doc.on.doc") {
            appState.copyTitle(of: track)
        }
    }
}
