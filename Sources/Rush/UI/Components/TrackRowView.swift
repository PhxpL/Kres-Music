import RushCore
import SwiftUI

struct TrackRowView: View {
    let track: Track
    let queue: [Track]
    let index: Int?
    var showArtwork: Bool = true
    var showAlbum: Bool = true
    var showZebra: Bool = false
    var showHairline: Bool = true

    @State private var isHovering = false
    @Environment(AppState.self) private var appState

    private var isCurrent: Bool {
        appState.engine.currentTrack?.id == track.id
    }

    private var isLiked: Bool {
        appState.isTrackLiked(track.id)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                appState.engine.play(track: track, inQueue: queue)
            } label: {
                HStack(spacing: 12) {
                    if let index {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: isCurrent ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(isCurrent ? RushTheme.playingAccent : RushTheme.secondaryText)
                            .frame(width: 26, alignment: .trailing)
                    }

                    if showArtwork {
                        ZStack {
                            ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 7, targetSize: 44)
                                .frame(width: 44, height: 44)
                                .rushHairlineBorder(RoundedRectangle(cornerRadius: 7, style: .continuous))

                            if isCurrent || isHovering {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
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
                            .foregroundStyle(isCurrent ? RushTheme.playingAccent : .white)
                            .frame(width: 18)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(track.title)
                                .font(isCurrent ? RushTheme.rowTitleActive : RushTheme.rowTitle)
                                .foregroundStyle(isCurrent ? RushTheme.playingAccent : RushTheme.primaryText)
                                .lineLimit(1)

                            if track.isExplicit {
                                Text("E")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                            }
                        }

                        HStack(spacing: 4) {
                            if let primaryArtist = track.artists.first, let artistId = primaryArtist.id, !artistId.isEmpty {
                                Button {
                                    appState.openArtist(id: artistId, name: track.artistDisplay)
                                } label: {
                                    Text(track.artistDisplay)
                                        .font(RushTheme.rowSubtitle)
                                        .foregroundStyle(RushTheme.secondaryText)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text(track.artistDisplay)
                                    .font(RushTheme.rowSubtitle)
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 12)

                    if showAlbum, let album = track.album, !album.name.isEmpty {
                        if let albumId = album.id, !albumId.isEmpty {
                            Button {
                                appState.openPlaylist(PlaylistSummary(id: albumId, title: album.name, subtitle: track.artistDisplay, artworkURL: track.artworkURL, isAlbum: true, browseId: albumId))
                            } label: {
                                Text(album.name)
                                    .font(RushTheme.rowSubtitle)
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: 190, alignment: .trailing)
                        } else {
                            Text(album.name)
                                .font(RushTheme.rowSubtitle)
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(1)
                                .frame(maxWidth: 190, alignment: .trailing)
                        }
                    }

                    if isHovering || isLiked {
                        Button {
                            appState.toggleLike(track: track)
                        } label: {
                            Image(systemName: isLiked ? "heart.fill" : "heart")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(isLiked ? RushTheme.playingAccent : RushTheme.secondaryText)
                                .frame(width: 26, height: 26)
                        }
                        .buttonStyle(RushPressStyle())
                        .help(isLiked ? "Unlike Song" : "Like Song")
                    } else {
                        Spacer().frame(width: 26)
                    }

                    Text(formatTimeDuration(track.durationSeconds))
                        .font(.system(size: 12, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(RushTheme.secondaryText)
                        .frame(width: 46, alignment: .trailing)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(rowBackground)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle(pressedScale: 0.985, pressedOpacity: 0.94))
            .onHover { hovering in
                withAnimation(RushMotion.hover) {
                    isHovering = hovering
                }
            }
            .contextMenu {
                TrackContextMenu(track: track, queue: queue)
            }

            if showHairline {
                RushHairline()
                    .padding(.leading, showArtwork ? 68 : (index != nil ? 48 : 12))
            }
        }
    }

    private var rowBackground: Color {
        if isCurrent {
            return RushTheme.elevatedHover
        }
        if isHovering {
            return RushTheme.elevatedSurface
        }
        if showZebra, let index, index % 2 == 1 {
            return RushTheme.zebraStripe
        }
        return .clear
    }
}

/// Compact 48pt-art track row used in BitChord-1.8 4-up Quick Picks & Artist Top Songs columns.
struct CompactTrackRowView: View {
    let track: Track
    let queue: [Track]

    @State private var isHovering = false
    @Environment(AppState.self) private var appState

    private var isCurrent: Bool {
        appState.engine.currentTrack?.id == track.id
    }

    var body: some View {
        Button {
            appState.engine.play(track: track, inQueue: queue)
        } label: {
            HStack(spacing: 11) {
                ZStack {
                    ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 7, targetSize: 48)
                        .frame(width: 48, height: 48)
                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 7, style: .continuous))

                    if isCurrent || isHovering {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.black.opacity(0.55))
                            .frame(width: 48, height: 48)
                        Image(systemName: (isCurrent && appState.engine.isPlaying) ? "speaker.wave.2.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 13, weight: isCurrent ? .semibold : .medium))
                        .foregroundStyle(isCurrent ? RushTheme.playingAccent : RushTheme.primaryText)
                        .lineLimit(1)

                    Text(track.artistDisplay)
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if isHovering {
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
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovering || isCurrent ? RushTheme.elevatedSurface : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.97))
        .onHover { hovering in
            withAnimation(RushMotion.hover) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: queue)
        }
    }
}

struct TrackContextMenu: View {
    let track: Track
    let queue: [Track]
    @Environment(AppState.self) private var appState

    var body: some View {
        Button("Play Now", systemImage: "play.fill") {
            appState.engine.play(track: track, inQueue: queue)
        }
        Button("Play Next", systemImage: "text.insert") {
            appState.engine.playNext(track)
        }
        Button("Add to Queue", systemImage: "text.append") {
            appState.engine.addToQueue(track)
        }
        if let artist = track.artists.first, let artistId = artist.id, !artistId.isEmpty {
            Divider()
            Button("Go to Artist", systemImage: "music.mic") {
                appState.openArtist(id: artistId, name: artist.name)
            }
        }
        if let album = track.album, let albumId = album.id, !albumId.isEmpty {
            Button("Go to Album", systemImage: "square.stack") {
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
            Button(liked ? "Remove from Liked Songs" : "Like Song", systemImage: liked ? "heart.slash" : "heart") {
                appState.toggleLike(track: track)
            }
        }
    }
}
