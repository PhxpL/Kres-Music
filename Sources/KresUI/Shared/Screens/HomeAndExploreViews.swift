import KresCoreBindings
import RushCore
import SwiftUI

struct HomeAndExploreView: View {
    let title: LocalizedStringKey
    let sections: [HomeSection]
    let isLoading: Bool
    let isHome: Bool
    let onRefresh: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    @State private var lastMoreTriggerCount: Int?
    @State private var recentTracks: [Track] = HomeRecentsCache.tracks
    @State private var selectedMood: HomeMood?
    @State private var moodSections: [HomeSection] = []
    @State private var moodCache: [HomeMood: [HomeSection]] = [:]
    @State private var isMoodLoading = false
    @State private var moodError: String?
    @State private var moodRetryToken = 0

    private struct MoodLoadKey: Equatable {
        let mood: HomeMood?
        let retryToken: Int
    }

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    private var visibleSections: [HomeSection] {
        guard isHome && appState.customization.hideVideosFromHome else { return sections }
        return sections.filter { !Self.isVideoOnlySection($0) }
    }

    var body: some View {
        let custom = appState.customization
        let displaySections = visibleSections
        let showChips = isHome && !custom.hideCategoryChips
        let showRecents = isHome && !custom.hideRecents && !recentTracks.isEmpty
        let showFindYourMood = isHome && !custom.hideFindYourMood

        RushPullToRefreshScrollView(isRefreshing: isLoading, onRefresh: handleRefresh) {
            LazyVStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center) {
                    Text(title)
                        .font(RushTheme.pageTitle(28))
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)

                    Spacer()

                    GlassEffectContainer(spacing: 8) {
                        Button(action: handleRefresh) {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.rushIcon)
                        .iconHelp("Refresh")
                    }
                }
                .padding(.horizontal, RushTheme.pageGutter)
                .padding(.top, 16)

                if showChips {
                    moodChipsBar
                }

                if isHome && !appState.isSignedIn {
                    signInBanner
                        .padding(.horizontal, RushTheme.pageGutter)
                }

                if isHome, let mood = selectedMood {
                    moodResultsContent(for: mood)
                } else if isLoading && sections.isEmpty {
                    if showRecents {
                        HomeRecentsGridSection(tracks: recentTracks)
                    }
                    if showFindYourMood {
                        FindYourMoodShelf(selectedMood: selectedMood, onSelect: selectMood)
                    }
                    loadingSkeleton
                } else if displaySections.isEmpty && !showRecents && !showFindYourMood {
                    ContentUnavailableView(
                        "No Content Loaded",
                        systemImage: "music.note.list",
                        description: Text("Check your internet connection, then refresh.")
                    )
                    .readableNotice()
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    if isHome, let firstSection = displaySections.first, !custom.hideTopPicks {
                        TopPicksHeroShelf(section: firstSection)
                            .onAppear {
                                if displaySections.suffix(3).contains(where: { $0.id == firstSection.id }) {
                                    requestMoreHome()
                                }
                            }
                    }

                    if showRecents {
                        HomeRecentsGridSection(tracks: recentTracks)
                    }

                    if showFindYourMood {
                        FindYourMoodShelf(selectedMood: selectedMood, onSelect: selectMood)
                    }

                    let regularSections = isHome ? Array(displaySections.dropFirst()) : displaySections
                    let firstRegularID = regularSections.first?.id
                    ForEach(regularSections) { section in
                        HomeSectionView(
                            section: section,
                            isHome: isHome,
                            isFirst: !isHome && section.id == firstRegularID
                        )
                        .onAppear {
                            // Early enough that the next rows are there before the last one is reached.
                            if isHome && displaySections.suffix(3).contains(where: { $0.id == section.id }) {
                                requestMoreHome()
                            }
                        }
                    }
                    if isHome { endOfHome }
                }
            }
            .padding(.bottom, 36)
        }
        .background(Color.clear)
        .onChange(of: sections.first?.id) { _, _ in
            lastMoreTriggerCount = nil
        }
        .task(id: isHome ? appState.rustLibraryRefreshToken : -1) {
            guard isHome else { return }
            let token = appState.rustLibraryRefreshToken
            if HomeRecentsCache.lastRefreshToken == token {
                if recentTracks != HomeRecentsCache.tracks {
                    recentTracks = HomeRecentsCache.tracks
                }
                return
            }
            let plays = await RustCoreBridge.shared.recentPlaysAsync()
            guard !Task.isCancelled else { return }
            let tracks = Self.recentTracks(from: plays, limit: 16)
            HomeRecentsCache.store(tracks: tracks, token: token)
            if recentTracks != tracks {
                recentTracks = tracks
            }
        }
        .task(id: MoodLoadKey(mood: isHome ? selectedMood : nil, retryToken: moodRetryToken)) {
            guard isHome, let mood = selectedMood else { return }
            if let cached = moodCache[mood] {
                moodSections = cached
                moodError = nil
                isMoodLoading = false
                return
            }
            isMoodLoading = true
            moodError = nil
            do {
                let results = try await InnerTubeClient.shared.search(query: mood.searchQuery, filter: .all)
                guard !Task.isCancelled, selectedMood == mood else { return }
                let built = Self.sections(from: results, mood: mood)
                moodCache[mood] = built
                moodSections = built
                isMoodLoading = false
            } catch {
                guard !Task.isCancelled, selectedMood == mood else { return }
                moodSections = []
                moodError = error.localizedDescription
                isMoodLoading = false
            }
        }
    }

    private func handleRefresh() {
        lastMoreTriggerCount = nil
        moodCache.removeAll()
        moodSections = []
        moodError = nil
        selectedMood = nil
        HomeRecentsCache.invalidate()
        onRefresh()
    }

    private func selectMood(_ mood: HomeMood) {
        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
            if selectedMood == mood {
                selectedMood = nil
                moodError = nil
            } else {
                selectedMood = mood
            }
        }
    }

    private var moodChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(HomeMood.allCases) { mood in
                    let isSelected = selectedMood == mood
                    Button {
                        selectMood(mood)
                    } label: {
                        Text(mood.label)
                            .font(.kres(13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? appState.onAccent : Color.white.opacity(0.84))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background {
                                if isSelected {
                                    Capsule()
                                        .fill(appState.accentFill)
                                } else {
                                    Capsule()
                                        .fill(Color.white.opacity(0.08))
                                }
                            }
                            .rushChromeGlass(
                                in: Capsule(),
                                tint: isSelected ? appState.accent.opacity(0.28) : nil,
                                interactive: true,
                                reduceTransparency: reduceTransparency
                            )
                            .rushHairlineBorder(
                                Capsule(),
                                color: isSelected ? appState.accent.opacity(0.55) : RushTheme.hairline
                            )
                            .contentShape(Capsule())
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.96))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, RushTheme.pageGutter)
        }
    }

    @ViewBuilder
    private func moodResultsContent(for mood: HomeMood) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(mood.label)
                .font(RushTheme.sectionTitle(22))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                selectMood(mood)
            } label: {
                Label("Clear", systemImage: "xmark")
                    .font(.kres(12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(RushTheme.surfaceCard, in: Capsule())
                    .rushHairlineBorder(Capsule())
            }
            .buttonStyle(RushPressStyle())
        }
        .padding(.horizontal, RushTheme.pageGutter)

        if isMoodLoading && moodSections.isEmpty {
            loadingSkeleton
        } else if let message = moodError {
            ContentUnavailableView {
                Label("Couldn't Load \(mood.label)", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") {
                    moodCache.removeValue(forKey: mood)
                    moodError = nil
                    moodRetryToken &+= 1
                }
                .buttonStyle(.rushProminent)
            }
            .readableNotice()
            .frame(maxWidth: .infinity, minHeight: 240)
        } else if moodSections.isEmpty {
            ContentUnavailableView(
                "No Matches for \(mood.label)",
                systemImage: "music.note.list",
                description: Text("Try another mood chip or clear the filter.")
            )
            .readableNotice()
            .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            ForEach(moodSections) { section in
                HomeSectionView(section: section, isHome: true, isFirst: false)
            }
        }
    }

    private func requestMoreHome() {
        guard isHome,
              selectedMood == nil,
              appState.homeMoreState == .ready,
              !isLoading,
              lastMoreTriggerCount != sections.count else { return }
        lastMoreTriggerCount = sections.count
        appState.loadMoreHome()
    }

    private static func isVideoOnlySection(_ section: HomeSection) -> Bool {
        let lower = section.title.lowercased()
        return lower.contains("video") || lower.contains("live performance")
    }

    private static func recentTracks(from plays: [FfiPlay], limit: Int) -> [Track] {
        var seen = Set<String>()
        var result: [Track] = []
        result.reserveCapacity(min(limit, plays.count))
        for play in plays.sorted(by: { $0.startedAt > $1.startedAt }) {
            guard !play.trackId.isEmpty, seen.insert(play.trackId).inserted else { continue }
            let artworkURL = play.trackId.count == 11
                ? URL(string: "https://i.ytimg.com/vi/\(play.trackId)/mqdefault.jpg")
                : nil
            let artists = play.artist.flatMap { $0.isEmpty ? nil : [ArtistRef(name: $0)] } ?? []
            let album = play.album.flatMap { $0.isEmpty ? nil : AlbumRef(name: $0) }
            result.append(
                Track(
                    id: play.trackId,
                    title: play.title,
                    artists: artists,
                    album: album,
                    artworkURL: artworkURL
                )
            )
            if result.count >= limit { break }
        }
        return result
    }

    private static func sections(from results: SearchResults, mood: HomeMood) -> [HomeSection] {
        var built: [HomeSection] = []
        if !results.tracks.isEmpty {
            built.append(
                HomeSection(
                    id: "mood-\(mood.rawValue)-tracks",
                    title: "\(mood.label) Picks",
                    items: results.tracks.prefix(16).map { .track($0) }
                )
            )
        }
        let collections = results.playlists + results.albums
        if !collections.isEmpty {
            built.append(
                HomeSection(
                    id: "mood-\(mood.rawValue)-collections",
                    title: "\(mood.label) Playlists & Albums",
                    items: collections.prefix(16).map { .playlist($0) }
                )
            )
        }
        return built
    }

    /// While it is on screen it asks for more after every batch, so fast scrolling cannot get stuck.
    @ViewBuilder
    private var endOfHome: some View {
        switch appState.homeMoreState {
        case .ready:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, minHeight: 60)
                .task(id: sections.count) { requestMoreHome() }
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

/// Horizontal scroll shelf with paging arrows that show on hover (or persistently when requested).
/// Its content is a stack of views with their index as id, marked with `scrollTargetLayout()`.
struct PagedHorizontalShelf<Content: View>: View {
    let itemCount: Int
    var alwaysShowArrows: Bool = false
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

            if (isHovering || alwaysShowArrows) && itemCount > 1 {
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

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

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

private extension Array where Element == HomeItem {
    func trackQueue(fallback track: Track) -> [Track] {
        let sectionTracks = compactMap { entry -> Track? in
            if case .track(let t) = entry { return t }
            return nil
        }
        return sectionTracks.isEmpty ? [track] : sectionTracks
    }
}

// MARK: - Home Recents Cache & Mood Models

@MainActor
private enum HomeRecentsCache {
    static var lastRefreshToken: Int?
    static var tracks: [Track] = []

    static func store(tracks: [Track], token: Int) {
        self.tracks = tracks
        self.lastRefreshToken = token
    }

    static func invalidate() {
        lastRefreshToken = nil
    }
}

private enum HomeMood: String, CaseIterable, Identifiable, Hashable {
    case relax
    case sleep
    case sad
    case romance
    case energize
    case feelGood
    case party
    case focus
    case workout
    case commute

    var id: String { rawValue }

    var label: String {
        switch self {
        case .relax: return "Relax"
        case .sleep: return "Sleep"
        case .sad: return "Sad"
        case .romance: return "Romance"
        case .energize: return "Energize"
        case .feelGood: return "Feel good"
        case .party: return "Party"
        case .focus: return "Focus"
        case .workout: return "Workout"
        case .commute: return "Commute"
        }
    }

    var searchQuery: String {
        switch self {
        case .relax: return "relaxing chill music"
        case .sleep: return "sleep ambient calm music"
        case .sad: return "sad emotional songs"
        case .romance: return "romantic love songs"
        case .energize: return "upbeat energetic music"
        case .feelGood: return "feel good happy hits"
        case .party: return "party dance hits"
        case .focus: return "focus instrumental study music"
        case .workout: return "workout gym hype music"
        case .commute: return "driving commute music"
        }
    }
}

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

private struct TopPicksHeroShelf: View {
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
                    ForEach(section.items.indices, id: \.self) { idx in
                        TopPicksPortraitCard(item: section.items[idx], sectionItems: section.items)
                            .id(idx)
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
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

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
                ArtworkImage(url: item.artworkURL, cornerRadius: Self.radius, targetSize: Self.height)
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
            .background {
                shape
                    .fill(RushTheme.elevatedSurface)
                    .shadow(
                        color: .black.opacity(isHovering ? 0.5 : 0.3),
                        radius: isHovering ? 18 : 10,
                        y: isHovering ? 8 : 4
                    )
            }
            .rushHairlineBorder(shape, color: isHovering ? RushTheme.strongHairline : RushTheme.hairline)
            .scaleEffect(!reduceMotion && isHovering ? 1.02 : 1.0)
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

private struct HomeRecentsGridSection: View {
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

private struct FindYourMoodShelf: View {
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
                    ForEach(cards.indices, id: \.self) { idx in
                        let card = cards[idx]
                        moodCard(card)
                            .id(idx)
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
