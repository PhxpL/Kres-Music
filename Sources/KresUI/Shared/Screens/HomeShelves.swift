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
            topColor: RushTheme.MoodPalette.energy.top,
            bottomColor: RushTheme.MoodPalette.energy.bottom
        ),
        MoodGradientCardModel(
            id: "chill",
            title: "Chill",
            subtitle: "Slow down & unwind",
            icon: "wind",
            mood: .relax,
            topColor: RushTheme.MoodPalette.chill.top,
            bottomColor: RushTheme.MoodPalette.chill.bottom
        ),
        MoodGradientCardModel(
            id: "focus",
            title: "Focus",
            subtitle: "Deep work flow",
            icon: "sparkles",
            mood: .focus,
            topColor: RushTheme.MoodPalette.focus.top,
            bottomColor: RushTheme.MoodPalette.focus.bottom
        ),
        MoodGradientCardModel(
            id: "late-night",
            title: "Late Night",
            subtitle: "Soft & atmospheric",
            icon: "moon.stars.fill",
            mood: .sleep,
            topColor: RushTheme.MoodPalette.lateNight.top,
            bottomColor: RushTheme.MoodPalette.lateNight.bottom
        ),
        MoodGradientCardModel(
            id: "workout",
            title: "Workout",
            subtitle: "High tempo push",
            icon: "flame.fill",
            mood: .workout,
            topColor: RushTheme.MoodPalette.workout.top,
            bottomColor: RushTheme.MoodPalette.workout.bottom
        ),
        MoodGradientCardModel(
            id: "feel-good",
            title: "Feel Good",
            subtitle: "Bright & uplifting",
            icon: "sun.max.fill",
            mood: .feelGood,
            topColor: RushTheme.MoodPalette.feelGood.top,
            bottomColor: RushTheme.MoodPalette.feelGood.bottom
        ),
    ]
}

// MARK: - Top Picks Portrait Hero Shelf

struct TopPicksHeroShelf: View {
    let section: HomeSection
    @Environment(\.uiDensity) private var density

    var body: some View {
        let entries = ShelfIdentifiableItem.makeUnique(from: section.items, id: \.id)
        VStack(alignment: .leading, spacing: 12) {
            Text("Top Picks for You")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemIDs: entries.map(\.id), alwaysShowArrows: true) {
                HStack(alignment: .top, spacing: density.cardGap) {
                    ForEach(entries) { entry in
                        TopPicksPortraitCard(item: entry.value, sectionItems: section.items)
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
    private static let radius: CGFloat = RushTheme.heroCardRadius

    let item: HomeItem
    let sectionItems: [HomeItem]

    @State private var isHovering = false
    @State private var liveLoopFile: URL?
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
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

                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.34),
                        .init(color: .black.opacity(0.45), location: 0.62),
                        .init(color: .black.opacity(0.88), location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(eyebrow)
                            .font(RushTheme.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(Color.white.opacity(0.82))
                            .lineLimit(1)

                        Text(item.title)
                            .font(.kres(17, weight: .bold))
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
                        .font(.kres(.body, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(
                            isHovering ? appState.accentFill : Color.black.opacity(0.46),
                            in: Circle()
                        )
                        .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                        .accessibilityHidden(true)
                }
                .padding(RushTheme.heroCardPadding)
            }
            .frame(width: Self.width, height: Self.height)
            .containerShape(shape)
            .clipShape(shape)
            .background {
                shape
                    .fill(RushTheme.elevatedSurface)
                    .shadow(
                        color: isHovering ? .black.opacity(0.42) : .clear,
                        radius: isHovering ? 12 : 0,
                        y: isHovering ? 5 : 0
                    )
            }
            .rushHairlineBorder(shape, color: isHovering ? RushTheme.strongHairline : RushTheme.hairline)
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(shape)
        }
        .buttonStyle(RushInteractiveCardStyle())
        .rushCardFocusRing(shape: shape)
        .accessibilityAction(named: "Play") {
            activateItem()
        }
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
    private static let rowSpacing: CGFloat = 6

    let tracks: [Track]
    @Environment(\.uiDensity) private var density
    @State private var columnCount: Int = 4

    private var rowHeight: CGFloat {
        38 + density.rowVerticalPadding * 2
    }

    var body: some View {
        let cols = max(1, columnCount)
        let rowCount = (tracks.count + cols - 1) / cols
        let gridHeight = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * Self.rowSpacing

        VStack(alignment: .leading, spacing: 12) {
            Text("Recents")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            // Eager fixed-height rows instead of a LazyVGrid nested inside LazyVStack,
            // so the outer ScrollView never re-measures grid height while scrolling vertically.
            VStack(alignment: .leading, spacing: Self.rowSpacing) {
                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(spacing: density.cardGap) {
                        ForEach(0..<cols, id: \.self) { col in
                            let index = row * cols + col
                            if index < tracks.count {
                                RecentGridTrackRow(track: tracks[index], queue: tracks, rowHeight: rowHeight)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Color.clear
                                    .frame(maxWidth: .infinity, maxHeight: rowHeight)
                            }
                        }
                    }
                    .frame(height: rowHeight)
                }
            }
            .frame(height: gridHeight)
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
    let rowHeight: CGFloat

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let rowState = appState.trackRowState(for: track.id)
        let isCurrent = rowState.isCurrent
        let isPlaying = rowState.isPlaying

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
                            Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.fill")
                                .font(.kres(.caption, weight: .semibold))
                                .foregroundStyle(isCurrent ? appState.accent : .white)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.kres(.body, weight: isCurrent ? .semibold : .medium))
                            .foregroundStyle(isCurrent ? appState.accent : RushTheme.primaryText)
                            .lineLimit(1)

                        Text(track.artistDisplay)
                            .font(.kres(.caption))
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
                    .font(.kres(.caption, weight: .semibold))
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
        .frame(height: rowHeight)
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
    private static let cardRadius: CGFloat = RushTheme.heroCardRadius

    let selectedMood: HomeMood?
    let onSelect: (HomeMood) -> Void

    @State private var hoveredID: String?
    @Environment(AppState.self) private var appState
    @Environment(\.uiDensity) private var density
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var shouldAnimate: Bool {
        AppFocusObserver.shared.isAppActive && !reduceMotion && !appState.isBatterySaverActive
    }

    var body: some View {
        let entries = ShelfIdentifiableItem.makeUnique(from: MoodGradientCardModel.presets, id: \.id)
        VStack(alignment: .leading, spacing: 12) {
            Text("Find Your Mood")
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, RushTheme.pageGutter)

            PagedHorizontalShelf(itemIDs: entries.map(\.id)) {
                HStack(spacing: density.cardGap) {
                    ForEach(entries) { entry in
                        moodCard(entry.value)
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
                color: isHovering ? .black.opacity(0.36) : .clear,
                radius: isHovering ? 10 : 0,
                y: isHovering ? 4 : 0
            )
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(shape)
        }
        .buttonStyle(RushInteractiveCardStyle())
        .rushCardFocusRing(shape: shape)
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                hoveredID = hovering ? card.id : (hoveredID == card.id ? nil : hoveredID)
            }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// GPU-composited ambient motion for mood cards — uses CoreAnimation repeating transforms
/// instead of per-card `TimelineView` loops so scrolling at 120/144 Hz stays hitch-free.
private struct MoodMotionGraphic: View {
    let card: MoodGradientCardModel
    let isHovering: Bool
    let isAnimating: Bool

    @State private var phase = false

    private var config: (dx: CGFloat, dy: CGFloat, scale: CGFloat, angle: Double, duration: Double) {
        switch card.mood {
        case .energize: return (1.5, -3.5, 1.07, 4.5, 1.8)
        case .relax: return (6.0, 2.5, 1.04, 3.5, 3.4)
        case .focus: return (3.0, -4.0, 1.06, 7.0, 3.0)
        case .sleep: return (2.5, 3.0, 1.03, 5.0, 4.2)
        case .workout: return (0.0, -4.5, 1.09, 3.0, 1.4)
        case .feelGood: return (2.0, -2.0, 1.05, 12.0, 3.6)
        default: return (0, 0, 1.0, 0, 3.0)
        }
    }

    var body: some View {
        let active = isAnimating && phase
        let cfg = config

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
                .offset(x: 24 + (active ? cfg.dx * 1.6 : 0), y: -32 + (active ? cfg.dy * 1.2 : 0))
                .scaleEffect(active ? 1.09 : 0.96)

            Image(systemName: card.icon)
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Color.white.opacity(isHovering ? 0.28 : 0.19))
                .offset(x: active ? cfg.dx : -cfg.dx * 0.4, y: active ? cfg.dy : -cfg.dy * 0.4)
                .scaleEffect(active ? cfg.scale : 0.98)
                .rotationEffect(.degrees(active ? cfg.angle : -cfg.angle * 0.5))
                .padding(RushTheme.heroCardPadding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .onAppear {
            guard isAnimating else { return }
            withAnimation(.easeInOut(duration: cfg.duration).repeatForever(autoreverses: true)) {
                phase = true
            }
        }
        .onChange(of: isAnimating) { _, shouldRun in
            if shouldRun {
                withAnimation(.easeInOut(duration: cfg.duration).repeatForever(autoreverses: true)) {
                    phase = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) {
                    phase = false
                }
            }
        }
        .onDisappear {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                phase = false
            }
        }
    }
}

// MARK: - Station Editorial Cards Shelf

enum StationPresentation {
    private static let trailingPatterns: [String] = [
        " | official youtube station",
        " | official station",
        " | youtube station",
        " — the station",
        " - the station",
        " – the station",
        " (official station)",
        " (live station)"
    ]

    /// Removes noisy boilerplate suffixes from station titles for compact card presentation
    /// while preserving the original string whenever stripping would leave it blank.
    nonisolated static func displayTitle(for rawTitle: String, artist: String) -> String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawTitle }
        let lowered = trimmed.lowercased()
        for suffix in trailingPatterns {
            if lowered.hasSuffix(suffix) {
                let candidate = String(trimmed.dropLast(suffix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !candidate.isEmpty {
                    return candidate
                }
            }
        }
        return trimmed
    }
}

struct StationCardsShelf: View {
    let tracks: [Track]
    @Environment(\.uiDensity) private var density

    var body: some View {
        let entries = ShelfIdentifiableItem.makeUnique(from: tracks, id: \.id)
        PagedHorizontalShelf(itemIDs: entries.map(\.id), alwaysShowArrows: true) {
            HStack(alignment: .top, spacing: density.cardGap) {
                ForEach(entries) { entry in
                    StationCard(track: entry.value, queue: tracks)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, RushTheme.pageGutter)
        }
        .frame(height: StationCard.totalHeight)
    }
}

private struct StationCard: View {
    static let width: CGFloat = 268
    static let artworkHeight: CGFloat = 152
    static let textHeight: CGFloat = 38
    static let totalHeight: CGFloat = artworkHeight + RushTheme.spaceSM + textHeight
    private static let radius: CGFloat = RushTheme.heroCardRadius
    private static let contentPadding: CGFloat = RushTheme.heroCardPadding

    let track: Track
    let queue: [Track]

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var displayTitle: String {
        StationPresentation.displayTitle(for: track.title, artist: track.artistDisplay)
    }

    var body: some View {
        let rowState = appState.trackRowState(for: track.id)
        let isCurrent = rowState.isCurrent
        let isPlayingCurrent = rowState.isPlaying
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        Button {
            appState.engine.play(track: track, inQueue: queue)
        } label: {
            VStack(alignment: .leading, spacing: RushTheme.spaceSM) {
                ZStack {
                    ArtworkImage(url: track.cardArtworkURL ?? track.mediumArtworkURL, cornerRadius: 0, targetSize: Self.width)
                        .frame(width: Self.width, height: Self.artworkHeight)
                        .scaleEffect(isHovering && !reduceMotion ? 1.03 : 1.0)
                        .animation(.easeOut(duration: 0.25), value: isHovering)

                    // Subtle top-edge tint so the badge reads cleanly on bright artwork without covering faces.
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.26), location: 0.0),
                            .init(color: .clear, location: 0.36),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Spacer()
                            StationBadgePill(isLivePlaying: isPlayingCurrent && AppFocusObserver.shared.isAppActive && !reduceMotion)
                        }

                        Spacer(minLength: RushTheme.spaceSM)

                        if isHovering || isCurrent {
                            HStack {
                                Spacer()
                                Image(systemName: isPlayingCurrent ? "speaker.wave.2.fill" : "play.fill")
                                    .font(.kres(.caption, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(
                                        (isHovering || isCurrent) ? appState.accentFill : Color.black.opacity(0.56),
                                        in: Circle()
                                    )
                                    .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                                    .accessibilityHidden(true)
                                    .transition(.scale(scale: 0.86).combined(with: .opacity))
                            }
                        }
                    }
                    .padding(Self.contentPadding)
                }
                .frame(width: Self.width, height: Self.artworkHeight)
                .containerShape(shape)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        isCurrent ? appState.accent : (isHovering ? RushTheme.strongHairline : RushTheme.hairline),
                        lineWidth: isCurrent ? 1.5 : RushTheme.hairlineWidth
                    )
                }
                .shadow(
                    color: isHovering ? .black.opacity(0.40) : .clear,
                    radius: isHovering ? 12 : 0,
                    y: isHovering ? 5 : 0
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(displayTitle)
                        .font(.kres(15, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(track.artistDisplay)
                        .font(RushTheme.cardSubtitle)
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }
                .frame(width: Self.width, height: Self.textHeight, alignment: .topLeading)
            }
            .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)
            .contentShape(Rectangle())
        }
        .buttonStyle(RushInteractiveCardStyle())
        .rushCardFocusRing(shape: shape)
        .accessibilityLabel("\(displayTitle), \(track.artistDisplay), Station")
        .accessibilityAction(named: "Play") {
            appState.engine.play(track: track, inQueue: queue)
        }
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
        // Concentric with the enclosing StationCard (20pt outer - 12pt padding = 8pt continuous corner).
        let badgeShape = ConcentricRectangle(
            corners: .concentric(minimum: .fixed(RushTheme.radiusSM)),
            isUniform: true
        )

        HStack(spacing: 6) {
            Circle()
                .fill(RushTheme.destructive)
                .frame(width: 7, height: 7)
                .modifier(StationPulseModifier(active: isLivePlaying))

            Text("Station")
                .font(.kres(11, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.68), in: badgeShape)
        .overlay {
            badgeShape.stroke(RushTheme.strongHairline, lineWidth: RushTheme.hairlineWidth * 2)
        }
        .clipShape(badgeShape)
    }
}

private struct StationPulseModifier: ViewModifier {
    let active: Bool
    @State private var pulsing = false

    func body(content: Content) -> some View {
        content
            .opacity(active ? (pulsing ? 0.55 : 1.0) : 1.0)
            .scaleEffect(active ? (pulsing ? 0.88 : 1.08) : 1.0)
            .onAppear {
                guard active else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    pulsing = true
                }
            }
            .onChange(of: active) { _, shouldPulse in
                if shouldPulse {
                    withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                        pulsing = true
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) {
                        pulsing = false
                    }
                }
            }
            .onDisappear {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    pulsing = false
                }
            }
    }
}
