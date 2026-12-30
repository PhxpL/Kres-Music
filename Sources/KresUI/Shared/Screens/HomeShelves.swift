import RushCore
import SwiftUI

private struct MoodGradientCardModel: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let mood: HomeMood
    let topColor: Color
    let bottomColor: Color

    static let presets: [MoodGradientCardModel] = [
        MoodGradientCardModel(
            id: "energy",
            title: "Energy",
            subtitle: "Upbeat & driven",
            icon: "bolt.fill",
            mood: .energize,
            topColor: Color(red: 0.72, green: 0.22, blue: 0.28),
            bottomColor: Color(red: 0.32, green: 0.09, blue: 0.14)
        ),
        MoodGradientCardModel(
            id: "chill",
            title: "Chill",
            subtitle: "Slow down & unwind",
            icon: "wind",
            mood: .relax,
            topColor: Color(red: 0.14, green: 0.34, blue: 0.44),
            bottomColor: Color(red: 0.07, green: 0.15, blue: 0.23)
        ),
        MoodGradientCardModel(
            id: "focus",
            title: "Focus",
            subtitle: "Deep work flow",
            icon: "sparkles",
            mood: .focus,
            topColor: Color(red: 0.24, green: 0.22, blue: 0.56),
            bottomColor: Color(red: 0.10, green: 0.09, blue: 0.26)
        ),
        MoodGradientCardModel(
            id: "late-night",
            title: "Late Night",
            subtitle: "Soft & atmospheric",
            icon: "moon.stars.fill",
            mood: .sleep,
            topColor: Color(red: 0.22, green: 0.14, blue: 0.34),
            bottomColor: Color(red: 0.08, green: 0.06, blue: 0.14)
        ),
        MoodGradientCardModel(
            id: "workout",
            title: "Workout",
            subtitle: "High tempo push",
            icon: "flame.fill",
            mood: .workout,
            topColor: Color(red: 0.64, green: 0.16, blue: 0.22),
            bottomColor: Color(red: 0.22, green: 0.07, blue: 0.12)
        ),
        MoodGradientCardModel(
            id: "feel-good",
            title: "Feel Good",
            subtitle: "Bright & uplifting",
            icon: "sun.max.fill",
            mood: .feelGood,
            topColor: Color(red: 0.12, green: 0.40, blue: 0.34),
            bottomColor: Color(red: 0.06, green: 0.17, blue: 0.16)
        ),
    ]
}

// MARK: - Top Picks Portrait Hero Shelf

struct TopPicksHeroShelf: View {
    let section: HomeSection

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top Picks for You")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: section.items.count, alwaysShowArrows: true) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(section.items.indices, id: \.self) { itemIndex in
                        TopPicksPortraitCard(item: section.items[itemIndex], sectionItems: section.items)
                            .id(itemIndex)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, RushTheme.pageGutter)
            }
            .frame(height: TopPicksPortraitCard.height)
        }
    }
}

private struct TopPicksPortraitCard: View {
    static let width: CGFloat = 210
    static let height: CGFloat = 295
    private static let radius: CGFloat = 20

    let item: HomeItem
    let sectionItems: [HomeItem]

    @State private var isHovering = false
    @State private var liveLoopFile: URL?
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var canAnimatePreview: Bool {
        AppFocusObserver.shared.isAppActive
            && appState.movingCoversEnabled
            && !appState.isBatterySaverActive
            && !appState.isDataSaverActive
            && !reduceMotion
    }
    private var isPreviewActive: Bool { isHovering && canAnimatePreview }

    private var previewTrack: Track? {
        if case .track(let track) = item { return track }
        return nil
    }

    private var eyebrow: String {
        switch item {
        case .track: return "TOP PICK"
        case .playlist(let summary): return summary.isAlbum ? "ALBUM" : "MADE FOR YOU"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        Button {
            activateItem()
        } label: {
            ZStack(alignment: .bottomLeading) {
                ZStack {
                    ArtworkImage(url: item.artworkURL, cornerRadius: 0, targetSize: Self.height)
                        .frame(width: Self.width, height: Self.height)
                        .scaleEffect(isPreviewActive && liveLoopFile == nil ? 1.03 : 1.0)
                        .animation(
                            isPreviewActive && liveLoopFile == nil
                                ? .easeInOut(duration: 4.0).repeatForever(autoreverses: true)
                                : .easeOut(duration: 0.25),
                            value: isPreviewActive
                        )

                    if let file = liveLoopFile, isPreviewActive {
                        LoopingVideo(
                            file: file,
                            isPlaying: isPreviewActive,
                            pausesWhenCovered: true,
                            onProgress: { _ in }
                        )
                        .frame(width: Self.width, height: Self.height)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                    }
                }
                .frame(width: Self.width, height: Self.height)
                .clipped()
                .clipShape(shape)

                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.34),
                        .init(color: .black.opacity(0.45), location: 0.62),
                        .init(color: .black.opacity(0.88), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .clipShape(shape)

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(eyebrow)
                            .font(.kres(10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Color.white.opacity(0.82))
                            .lineLimit(1)

                        Text(item.title)
                            .font(.kres(16, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text(item.subtitle)
                            .font(.kres(12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(
                            isHovering ? appState.accentFill : Color.white.opacity(0.22),
                            in: Circle()
                        )
                        .rushChromeGlass(
                            in: Circle(),
                            tint: isHovering ? appState.accent.opacity(0.35) : nil,
                            reduceTransparency: reduceTransparency
                        )
                        .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                }
                .padding(14)
            }
            .frame(width: Self.width, height: Self.height)
            .clipShape(shape)
            .background {
                shape
                    .fill(RushTheme.elevatedSurface)
                    .shadow(
                        color: .black.opacity(isHovering ? 0.45 : 0.26),
                        radius: isHovering ? 14 : 8,
                        y: isHovering ? 6 : 3
                    )
            }
            .rushHairlineBorder(shape, color: isHovering ? RushTheme.strongHairline : RushTheme.hairline)
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(shape)
        }
        .buttonStyle(RushInteractiveCardStyle())
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .task(id: isPreviewActive ? previewTrack?.id : nil) {
            guard isPreviewActive, let track = previewTrack else { return }
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, isPreviewActive else { return }
            let title = track.title
            let artist = track.artists.first?.name ?? ""
            let file = await MovingCoverStore.shared.file(
                for: track,
                preferTall: true,
                fallbackResolver: {
                    guard let asset = await RustCoreBridge.shared.resolveCanvas(title: title, artist: artist) else {
                        return nil
                    }
                    return URL(string: asset.videoUrl)
                }
            )
            guard !Task.isCancelled, isPreviewActive else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                liveLoopFile = file
            }
        }
        .onChange(of: isPreviewActive) { _, active in
            if !active {
                liveLoopFile = nil
            }
        }
        .contextMenu {
            switch item {
            case .track(let track):
                TrackContextMenu(track: track, queue: sectionItems.trackQueue(fallback: track))
            case .playlist(let summary):
                Button("Open", systemImage: "arrow.up.right.square") {
                    appState.openPlaylist(summary)
                }
            }
        }
    }

    private func activateItem() {
        switch item {
        case .track(let track):
            appState.engine.play(track: track, inQueue: sectionItems.trackQueue(fallback: track))
        case .playlist(let summary):
            appState.openPlaylist(summary)
        }
    }
}

// MARK: - Recents Compact 4-Column Grid

struct HomeRecentsGridSection: View {
    let tracks: [Track]
    @State private var columnCount: Int = 4

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
        VStack(alignment: .leading, spacing: 12) {
            Text("Recents")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(tracks) { track in
                    RecentGridTrackRow(track: track, queue: tracks)
                }
            }
            .padding(.horizontal, RushTheme.pageGutter)
            .onGeometryChange(for: Int.self) { proxy in
                let width = proxy.size.width - RushTheme.pageGutter * 2
                if width >= 900 { return 4 }
                if width >= 660 { return 3 }
                if width >= 430 { return 2 }
                return 1
            } action: { count in
                if columnCount != count {
                    columnCount = count
                }
            }
        }
    }
}

private struct RecentGridTrackRow: View {
    let track: Track
    let queue: [Track]

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var isCurrent: Bool { appState.engine.currentTrack?.id == track.id }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                appState.engine.play(track: track, inQueue: queue)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 44)
                            .frame(width: 44, height: 44)
                            .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        if isCurrent || isHovering {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.55))
                                .frame(width: 44, height: 44)
                            Image(systemName: (isCurrent && appState.engine.isPlaying) ? "speaker.wave.2.fill" : "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isCurrent ? appState.accent : .white)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.kres(13, weight: isCurrent ? .semibold : .medium))
                            .foregroundStyle(isCurrent ? appState.accent : RushTheme.primaryText)
                            .lineLimit(1)

                        Text(track.artistDisplay)
                            .font(.kres(12))
                            .foregroundStyle(RushTheme.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                TrackContextMenu(track: track, queue: queue)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(RushTheme.secondaryText.opacity(isHovering ? 1.0 : 0.7))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More actions for \(track.title)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(height: 56)
        .background(
            isHovering || isCurrent ? RushTheme.surfaceCard : Color.clear,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: queue)
        }
    }
}

// MARK: - Find Your Mood Editorial Gradient Cards

struct FindYourMoodShelf: View {
    let selectedMood: HomeMood?
    let onSelect: (HomeMood) -> Void

    @State private var hoveredID: String?
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let cards = MoodGradientCardModel.presets
        VStack(alignment: .leading, spacing: 12) {
            Text("Find Your Mood")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemCount: cards.count) {
                LazyHStack(spacing: 12) {
                    ForEach(cards.indices, id: \.self) { cardIndex in
                        let card = cards[cardIndex]
                        moodCard(card)
                            .id(cardIndex)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, RushTheme.pageGutter)
            }
            .frame(height: 92)
        }
    }

    private func moodCard(_ card: MoodGradientCardModel) -> some View {
        let isSelected = selectedMood == card.mood
        let isHovering = hoveredID == card.id
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        return Button {
            onSelect(card.mood)
        } label: {
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: [card.topColor, card.bottomColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Image(systemName: card.icon)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.16))
                    .padding(12)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Spacer(minLength: 0)
                    Text(card.title)
                        .font(.kres(16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(card.subtitle)
                        .font(.kres(11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(14)
            }
            .frame(width: 176, height: 92)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    isSelected ? appState.accent : (isHovering ? RushTheme.strongHairline : RushTheme.hairline),
                    lineWidth: isSelected ? 1.5 : RushTheme.hairlineWidth
                )
            }
            .scaleEffect(!reduceMotion && isHovering ? 1.03 : 1.0)
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(shape)
        }
        .buttonStyle(RushInteractiveCardStyle())
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                hoveredID = hovering ? card.id : (hoveredID == card.id ? nil : hoveredID)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
