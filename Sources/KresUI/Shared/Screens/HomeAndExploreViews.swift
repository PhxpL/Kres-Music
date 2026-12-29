import RushCore
import SwiftUI

struct HomeAndExploreView: View {
    let title: LocalizedStringKey
    let sections: [HomeSection]
    let isLoading: Bool
    let isHome: Bool
    let onRefresh: () -> Void

    @Environment(AppState.self) private var appState

    var body: some View {
        RushPullToRefreshScrollView(isRefreshing: isLoading, onRefresh: onRefresh) {
            LazyVStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center) {
                    Text(title)
                        .font(RushTheme.pageTitle(28))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)

                    Spacer()

                    GlassEffectContainer(spacing: 8) {
                        Button(action: onRefresh) {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.rushIcon)
                        .iconHelp("Refresh")
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)

                if isHome && !appState.isSignedIn {
                    signInBanner
                        .padding(.horizontal, RushTheme.pageGutter)
                }

                if isLoading && sections.isEmpty {
                    loadingSkeleton
                } else if sections.isEmpty {
                    ContentUnavailableView(
                        "No Content Loaded",
                        systemImage: "music.note.list",
                        description: Text("Check your internet connection, then refresh.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    let triggerIDs = isHome ? Set(sections.suffix(3).map(\.id)) : []
                    ForEach(sections) { section in
                        HomeSectionView(section: section, isHome: isHome, isFirst: section.id == sections.first?.id)
                            .onAppear {
                                // Early enough that the next rows are there before the last one is reached.
                                if isHome && triggerIDs.contains(section.id) {
                                    appState.loadMoreHome()
                                }
                            }
                    }
                    if isHome { endOfHome }
                }
            }
            .padding(.bottom, 36)
        }
        .background(Color.clear)
    }

    /// While it is on screen it asks for more after every batch, so fast scrolling cannot get stuck.
    @ViewBuilder
    private var endOfHome: some View {
        switch appState.homeMoreState {
        case .ready:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 60)
                .task(id: sections.count) { appState.loadMoreHome() }
        case .failed:
            HStack(spacing: 12) {
                Text("Couldn't load more music")
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.62))
                Button("Try Again") { appState.loadMoreHome() }
                    .buttonStyle(.rush)
                    .controlSize(.small)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
        case .finished:
            EmptyView()
        }
    }

    private var signInBanner: some View {
        Group {
            if SystemDevice.isTouch {
                SideOrBelow(minimumText: 260) {
                    signInText
                    signInButton
                }
            } else {
                HStack(spacing: 16) {
                    signInText
                    Spacer()
                    signInButton
                }
            }
        }
        .padding(14)
        .rushElevatedCard(cornerRadius: 12, fill: RushTheme.insetFill)
    }

    private var signInText: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(RushTheme.insetFill)
                    .frame(width: 42, height: 42)
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(appState.accent)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Sign in to YouTube Music")
                    .font(.kres(14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Sign in to sync your library and brand channels.")
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
            }
        }
    }

    private var signInButton: some View {
        Button("Sign In") {
            appState.showLoginSheet = true
        }
        .buttonStyle(.rushProminent)
    }

    private var loadingSkeleton: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(0..<3, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(RushTheme.elevatedSurface)
                        .frame(width: 180, height: 20)
                        .padding(.horizontal, RushTheme.pageGutter)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(0..<5, id: \.self) { _ in
                                VStack(alignment: .leading, spacing: 8) {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(RushTheme.elevatedSurface)
                                        .frame(width: 160, height: 160)
                                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(RushTheme.elevatedSurface)
                                        .frame(width: 120, height: 12)
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(RushTheme.elevatedSurface)
                                        .frame(width: 85, height: 10)
                                }
                            }
                        }
                        .padding(.horizontal, RushTheme.pageGutter)
                    }
                    .scrollDisabled(true)
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// One titled row of Home or Explore. Its height is fixed: a lazy page asks every row for its height
/// again and again while it scrolls, and working it out would build all the cards inside.
private struct HomeSectionView: View {
    let section: HomeSection
    let isHome: Bool
    let isFirst: Bool

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Namespace private var recentsToggleNamespace

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    private static let titleHeight: CGFloat = 30
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// 1 on a Mac, and more or less with the text size setting of an iPhone or iPad.
    @ScaledMetric(relativeTo: .body) private var textPercent: CGFloat = 100
    private var textScale: CGFloat { textPercent / 100 }

    @Environment(\.dynamicTypeSize) private var textSize

    private var cardSize: HomeCardSize {
        HomeCardSize(
            side: TouchDesign.coverSide(isWide: sizeClass == .regular), textScale: textScale,
            titleLines: textSize.isAccessibilitySize ? 2 : 1
        )
    }

    var body: some View {
        let tracks = section.tracks
        let matchesQuickTitle = section.title.localizedCaseInsensitiveContains("quick")
            || section.title.localizedCaseInsensitiveContains("recent")
        let isQuickPicks = isHome && tracks.count >= 4 && (isFirst || matchesQuickTitle)
        let showsColumns = isQuickPicks ? appState.recentsAsList : (isHome && tracks.count >= 8)

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text(verbatim: section.title)
                    .font(RushTheme.sectionTitle(20))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if isQuickPicks {
                    Spacer()
                    layoutModePicker
                }
            }
            .padding(.horizontal, RushTheme.pageGutter)
            .frame(height: Self.titleHeight * max(1, textScale))

            if showsColumns {
                songColumns(tracks)
            } else {
                cards
            }
        }
    }

    private var cards: some View {
        PagedHorizontalShelf(itemCount: section.items.count) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(section.items.indices, id: \.self) { idx in
                    HomeCardView(item: section.items[idx], sectionItems: section.items, size: cardSize)
                        .id(idx)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, RushTheme.pageGutter)
        }
        .frame(height: cardSize.height)
    }

    /// A row of songs, four to a column.
    private func songColumns(_ tracks: [Track]) -> some View {
        let perColumn = 4
        let columns = stride(from: 0, to: tracks.count, by: perColumn).map {
            Array(tracks[$0..<min($0 + perColumn, tracks.count)])
        }
        let rows = CGFloat(min(perColumn, tracks.count))
        return PagedHorizontalShelf(itemCount: columns.count) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(columns.indices, id: \.self) { idx in
                    VStack(spacing: 2) {
                        ForEach(columns[idx]) { track in
                            CompactTrackRowView(track: track, queue: tracks)
                        }
                    }
                    .songColumnWidth()
                    .id(idx)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, RushTheme.pageGutter)
        }
        .frame(height: rows * CompactTrackRowView.height(for: textSize) * max(1, textScale) + (rows - 1) * 2)
    }

    private var layoutModePicker: some View {
        GlassEffectContainer(spacing: 4) {
            HStack(spacing: 2) {
                layoutModeButton(icon: "list.bullet", isList: true)
                layoutModeButton(icon: "square.grid.2x2", isList: false)
            }
            .padding(3)
            .rushChromeGlass(in: Capsule(), reduceTransparency: reduceTransparency)
        }
    }

    private func layoutModeButton(icon: String, isList: Bool) -> some View {
        let selected = appState.recentsAsList == isList
        return Button {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.recentsAsList = isList
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? .white : RushTheme.secondaryText)
                .frame(width: 28, height: 24)
                .background {
                    if selected {
                        Capsule()
                            .fill(Color.white.opacity(0.16))
                            .matchedGeometryEffect(id: "recentsMode", in: recentsToggleNamespace)
                    }
                }
                .contentShape(Rectangle())
                .fingerSized()
        }
        .buttonStyle(RushPressStyle())
        .iconHelp(isList ? "Show as List" : "Show as Grid")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension HomeSection {
    var tracks: [Track] {
        items.compactMap { if case .track(let track) = $0 { track } else { nil } }
    }
}

/// Where a shelf's arrows go: one screenful on, from what is on screen now, however it got there.
/// A class, so that noting what is on screen does not redraw the row.
@MainActor
final class ShelfPaging {
    /// The first and last item that are fully on screen.
    private(set) var shown: ClosedRange<Int>?

    func update(shown indexes: [Int]) {
        // Between two wide items neither is fully on screen, so the last answer stands.
        guard let first = indexes.min(), let last = indexes.max() else { return }
        shown = first...last
    }

    var canGoBack: Bool { (shown?.lowerBound ?? 0) > 0 }

    func canGoForward(count: Int) -> Bool { (shown?.upperBound ?? 0) < count - 1 }

    func next(count: Int) -> Int { max(0, min(count - 1, (shown?.upperBound ?? 0) + 1)) }

    func previous() -> Int {
        guard let shown else { return 0 }
        return max(0, shown.lowerBound - shown.count)
    }
}

/// Horizontal scroll shelf with paging arrows that show on hover. Its content is a stack of views with
/// their index as id, marked with `scrollTargetLayout()`.
struct PagedHorizontalShelf<Content: View>: View {
    let itemCount: Int
    @ViewBuilder let content: () -> Content

    @State private var isHovering = false
    @State private var scrollPos = ScrollPosition(idType: Int.self)
    @State private var paging = ShelfPaging()
    @State private var canGoBack = false
    @State private var canGoForward = true
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        ZStack {
            ScrollView(.horizontal, showsIndicators: false) {
                content()
            }
            .scrollPosition($scrollPos)
            .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.95) { shown in
                paging.update(shown: shown)
                // Only a change at either end redraws the row, not every card that goes by.
                if canGoBack != paging.canGoBack { canGoBack = paging.canGoBack }
                let hasMore = paging.canGoForward(count: itemCount)
                if canGoForward != hasMore { canGoForward = hasMore }
            }

            if isHovering && itemCount > 1 {
                HStack {
                    if canGoBack {
                        pagingArrow(systemName: "chevron.left") { scroll(to: paging.previous()) }
                    }

                    Spacer()

                    if canGoForward {
                        pagingArrow(systemName: "chevron.right") { scroll(to: paging.next(count: itemCount)) }
                    }
                }
                .padding(.horizontal, 10)
                .transition(.opacity)
                // VoiceOver moves through the row by itself.
                .accessibilityHidden(true)
            }
        }
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
    }

    private func scroll(to index: Int) {
        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
            scrollPos.scrollTo(id: index, anchor: .leading)
        }
    }

    private func pagingArrow(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.68), in: Circle())
                .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
        }
        .buttonStyle(RushPressStyle())
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

/// Worked out once for a whole row, so no card is asked for its height.
struct HomeCardSize {
    let side: CGFloat
    let textHeight: CGFloat
    let titleLines: Int
    var height: CGFloat { side + 8 + textHeight }
    var isLarge: Bool { side > 160 }

    init(side: CGFloat, textScale: CGFloat, titleLines: Int = 1, isTouch: Bool = SystemDevice.isTouch) {
        self.side = side
        self.titleLines = titleLines
        let oneTitleLine: CGFloat = side > 160 ? 46 : 42
        let moreLines = CGFloat(titleLines - 1) * (side > 160 ? 24 : 22)
        textHeight = isTouch ? ((oneTitleLine + moreLines) * max(1, textScale)).rounded(.up) : 38
    }
}

extension View {
    /// A column of songs in a sideways row. On a phone it is as wide as the page, less a glimpse of the next.
    @ViewBuilder
    func songColumnWidth() -> some View {
        if SystemDevice.isTouch {
            containerRelativeFrame(.horizontal, alignment: .leading) { page, _ in
                min(page >= 700 ? 380 : 344, page - RushTheme.pageGutter - 26)
            }
        } else {
            frame(width: 344)
        }
    }
}

private struct HomeCardView: View {
    let item: HomeItem
    let sectionItems: [HomeItem]

    let size: HomeCardSize

    @State private var isHovering = false
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        Button {
            activateItem()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    ArtworkImage(url: item.artworkURL, cornerRadius: 10, targetSize: size.side)
                        .frame(width: size.side, height: size.side)
                        .background {
                            // Cast the shadow from the opaque rounded shape instead of alpha-blurring the artwork pixels.
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(RushTheme.elevatedSurface)
                                .shadow(color: .black.opacity(isHovering ? 0.45 : 0.25), radius: isHovering ? 16 : 8, y: isHovering ? 8 : 4)
                        }
                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    if isHovering {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.black.opacity(0.66), in: Circle())
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                            .padding(9)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .scaleEffect(!reduceMotion && isHovering ? 1.03 : 1.0)
                .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(size.isLarge ? .body.weight(.semibold) : RushTheme.cardTitle)
                        .foregroundStyle(.white)
                        .lineLimit(size.titleLines)

                    Text(item.subtitle)
                        .font(size.isLarge ? .subheadline : RushTheme.cardSubtitle)
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }
                .frame(width: size.side, height: size.textHeight, alignment: .topLeading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushInteractiveCardStyle())
        .onDelayedHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            switch item {
            case .track(let track):
                let sectionTracks = sectionItems.compactMap { entry -> Track? in
                    if case .track(let t) = entry { return t }
                    return nil
                }
                TrackContextMenu(track: track, queue: sectionTracks.isEmpty ? [track] : sectionTracks)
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
            let sectionTracks = sectionItems.compactMap { entry -> Track? in
                if case .track(let t) = entry { return t }
                return nil
            }
            appState.engine.play(track: track, inQueue: sectionTracks.isEmpty ? [track] : sectionTracks)
        case .playlist(let summary):
            appState.openPlaylist(summary)
        }
    }
}
