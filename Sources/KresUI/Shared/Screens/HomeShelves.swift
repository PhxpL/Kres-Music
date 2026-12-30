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

struct TopPicksPortraitCard: View {
    static let width: CGFloat = 210
    static let height: CGFloat = 280
    private static let radius: CGFloat = 16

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
        let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: columnCount)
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
    private static let cardWidth: CGFloat = 210
    private static let cardHeight: CGFloat = 124
    private static let cardRadius: CGFloat = 16

    let selectedMood: HomeMood?
    let onSelect: (HomeMood) -> Void

    @State private var hoveredID: String?
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var shouldAnimate: Bool {
        AppFocusObserver.shared.isAppActive && !reduceMotion && !appState.isBatterySaverActive
    }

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
                LazyHStack(spacing: 16) {
                    ForEach(cards.indices, id: \.self) { cardIndex in
                        let card = cards[cardIndex]
                        moodCard(card)
                            .id(cardIndex)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, RushTheme.pageGutter)
            }
            .frame(height: Self.cardHeight)
        }
    }

    private func moodCard(_ card: MoodGradientCardModel) -> some View {
        let isSelected = selectedMood == card.mood
        let isHovering = hoveredID == card.id
        let shape = RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous)

        return Button {
            onSelect(card.mood)
        } label: {
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: [card.topColor, card.bottomColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                MoodMotionGraphic(
                    card: card,
                    isHovering: isHovering,
                    isAnimating: shouldAnimate
                )
                .frame(width: Self.cardWidth, height: Self.cardHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.35),
                        .init(color: .black.opacity(0.28), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 3) {
                    KresBrandLogo(size: 13, variant: .white)
                        .opacity(0.68)
                    Spacer(minLength: 0)
                    Text(card.title)
                        .font(.kres(18, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(card.subtitle)
                        .font(.kres(12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.80))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(16)
            }
            .frame(width: Self.cardWidth, height: Self.cardHeight)
            .clipped()
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    isSelected ? appState.accent : (isHovering ? RushTheme.strongHairline : RushTheme.hairline),
                    lineWidth: isSelected ? 1.5 : RushTheme.hairlineWidth
                )
            }
            .shadow(
                color: .black.opacity(isHovering ? 0.38 : 0.2),
                radius: isHovering ? 12 : 6,
                y: isHovering ? 5 : 2
            )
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

private struct MoodMotionGraphic: View {
    let card: MoodGradientCardModel
    let isHovering: Bool
    let isAnimating: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimating)) { context in
            let elapsed = isAnimating ? context.date.timeIntervalSinceReferenceDate : 0
            let phase = motionState(for: card.mood, time: elapsed)

            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(isHovering ? 0.26 : 0.16),
                                Color.white.opacity(0.0),
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: 72
                        )
                    )
                    .frame(width: 140, height: 140)
                    .offset(x: 24 + phase.glowX, y: -32 + phase.glowY)
                    .scaleEffect(phase.glowScale)

                Image(systemName: card.icon)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(isHovering ? 0.28 : 0.19))
                    .offset(x: phase.iconX, y: phase.iconY)
                    .scaleEffect(phase.iconScale)
                    .rotationEffect(.degrees(phase.rotation))
                    .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
    }

    private struct MotionState {
        var iconX: CGFloat = 0
        var iconY: CGFloat = 0
        var iconScale: CGFloat = 1
        var rotation: Double = 0
        var glowX: CGFloat = 0
        var glowY: CGFloat = 0
        var glowScale: CGFloat = 1
    }

    private func motionState(for mood: HomeMood, time t: TimeInterval) -> MotionState {
        switch mood {
        case .energize:
            let pulse = (sin(t * 3.4) + 1) * 0.5
            return MotionState(
                iconX: sin(t * 6.8) * 1.4,
                iconY: cos(t * 3.4) * -3.5,
                iconScale: 1.0 + pulse * 0.10,
                rotation: sin(t * 2.4) * 5.0,
                glowX: sin(t * 1.7) * 8,
                glowY: cos(t * 1.3) * 6,
                glowScale: 0.94 + pulse * 0.18
            )
        case .relax:
            return MotionState(
                iconX: sin(t * 1.1) * 8.0,
                iconY: cos(t * 0.8) * 3.0,
                iconScale: 0.97 + (sin(t * 1.0) + 1) * 0.03,
                rotation: sin(t * 0.7) * 4.0,
                glowX: cos(t * 0.7) * 14,
                glowY: sin(t * 0.5) * 6,
                glowScale: 1.0 + sin(t * 0.9) * 0.10
            )
        case .focus:
            return MotionState(
                iconX: sin(t * 0.9) * 3.5,
                iconY: cos(t * 1.2) * 5.0,
                iconScale: 0.95 + (sin(t * 1.6) + 1) * 0.06,
                rotation: sin(t * 0.8) * 9.0,
                glowX: sin(t * 0.6) * 10,
                glowY: cos(t * 0.8) * 8,
                glowScale: 0.92 + (cos(t * 1.3) + 1) * 0.10
            )
        case .sleep:
            return MotionState(
                iconX: sin(t * 0.6) * 3.0,
                iconY: cos(t * 0.5) * 4.0,
                iconScale: 0.98 + (sin(t * 0.7) + 1) * 0.025,
                rotation: sin(t * 0.65) * 6.5,
                glowX: cos(t * 0.45) * 8,
                glowY: sin(t * 0.45) * 8,
                glowScale: 0.9 + (sin(t * 0.7) + 1) * 0.12
            )
        case .workout:
            let beat = pow(max(0, sin(t * 4.2)), 2)
            return MotionState(
                iconX: 0,
                iconY: -beat * 5.0,
                iconScale: 0.96 + beat * 0.14,
                rotation: sin(t * 2.1) * 4.0,
                glowX: sin(t * 1.5) * 6,
                glowY: -beat * 6,
                glowScale: 0.92 + beat * 0.22
            )
        case .feelGood:
            return MotionState(
                iconX: sin(t * 0.8) * 2.5,
                iconY: cos(t * 0.8) * 2.5,
                iconScale: 0.96 + (sin(t * 1.5) + 1) * 0.04,
                rotation: (t * 20.0).truncatingRemainder(dividingBy: 360.0),
                glowX: cos(t * 0.7) * 9,
                glowY: sin(t * 0.7) * 9,
                glowScale: 0.95 + (sin(t * 1.2) + 1) * 0.10
            )
        default:
            return MotionState()
        }
    }
}

// MARK: - Station Editorial Cards Shelf

struct StationCardsShelf: View {
    let tracks: [Track]

    var body: some View {
        PagedHorizontalShelf(itemCount: tracks.count, alwaysShowArrows: true) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(tracks.indices, id: \.self) { index in
                    StationCard(track: tracks[index], queue: tracks)
                        .id(index)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, RushTheme.pageGutter)
        }
        .frame(height: StationCard.height)
    }
}

private struct StationCard: View {
    static let width: CGFloat = 268
    static let height: CGFloat = 152
    private static let radius: CGFloat = 16

    let track: Track
    let queue: [Track]

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var isCurrent: Bool { appState.engine.currentTrack?.id == track.id }
    private var isPlayingCurrent: Bool { isCurrent && appState.engine.isPlaying }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        Button {
            appState.engine.play(track: track, inQueue: queue)
        } label: {
            ZStack {
                ArtworkImage(url: track.cardArtworkURL ?? track.mediumArtworkURL, cornerRadius: 0, targetSize: Self.width)
                    .frame(width: Self.width, height: Self.height)
                    .scaleEffect(isHovering && !reduceMotion ? 1.03 : 1.0)
                    .animation(.easeOut(duration: 0.25), value: isHovering)

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.18), location: 0.0),
                        .init(color: .black.opacity(0.12), location: 0.35),
                        .init(color: .black.opacity(0.60), location: 0.68),
                        .init(color: .black.opacity(0.90), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer()
                        StationBadgePill(isLivePlaying: isPlayingCurrent && AppFocusObserver.shared.isAppActive && !reduceMotion)
                    }

                    Spacer(minLength: 8)

                    HStack(alignment: .bottom, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title)
                                .font(.kres(17, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            Text(track.artistDisplay)
                                .font(.kres(12, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.82))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 0)

                        Image(systemName: isPlayingCurrent ? "speaker.wave.2.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(
                                (isHovering || isCurrent) ? appState.accentFill : Color.white.opacity(0.22),
                                in: Circle()
                            )
                            .rushChromeGlass(
                                in: Circle(),
                                tint: (isHovering || isCurrent) ? appState.accent.opacity(0.35) : nil,
                                reduceTransparency: reduceTransparency
                            )
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                    }
                }
                .padding(14)
            }
            .frame(width: Self.width, height: Self.height)
            .clipped()
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    isCurrent ? appState.accent : (isHovering ? RushTheme.strongHairline : RushTheme.hairline),
                    lineWidth: isCurrent ? 1.5 : RushTheme.hairlineWidth
                )
            }
            .shadow(
                color: .black.opacity(isHovering ? 0.42 : 0.24),
                radius: isHovering ? 12 : 6,
                y: isHovering ? 5 : 2
            )
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(shape)
        }
        .buttonStyle(RushInteractiveCardStyle())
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

private struct StationBadgePill: View {
    let isLivePlaying: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color(red: 1.0, green: 0.25, blue: 0.22))
                .frame(width: 7, height: 7)
                .modifier(StationPulseModifier(active: isLivePlaying))

            Text("Station")
                .font(.kres(11, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.68), in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        )
    }
}

private struct StationPulseModifier: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let pulse = 0.55 + 0.45 * (sin(t * 3.8) + 1) * 0.5
                content
                    .opacity(pulse)
                    .scaleEffect(0.88 + pulse * 0.22)
            }
        } else {
            content
        }
    }
}
