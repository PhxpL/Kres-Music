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
    @Environment(\.uiDensity) private var density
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
            LazyVStack(alignment: .leading, spacing: density.sectionSpacing) {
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
                .padding(.top, 20)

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
        HStack(spacing: 16) {
            signInText
            Spacer()
            signInButton
        }
        .padding(RushTheme.spaceLG)
        .rushElevatedCard(cornerRadius: RushTheme.cardRadius, fill: RushTheme.insetFill)
    }

    private var signInText: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous)
                    .fill(RushTheme.insetFill)
                    .frame(width: 42, height: 42)
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.kres(.title3, weight: .semibold))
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
                        HStack(spacing: RushTheme.shelfItemSpacing) {
                            ForEach(0..<5, id: \.self) { _ in
                                VStack(alignment: .leading, spacing: RushTheme.spaceSM) {
                                    RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous)
                                        .fill(RushTheme.elevatedSurface)
                                        .frame(width: 160, height: 160)
                                        .rushHairlineBorder(RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous))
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
    @Environment(\.uiDensity) private var density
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
        let isStationSection = isHome && tracks.count >= 2 && (
            section.title.localizedCaseInsensitiveContains("listen together")
            || section.title.localizedCaseInsensitiveContains("station")
            || (tracks.filter(\.isStationLike).count * 2 >= tracks.count)
        )
        let showsColumns = isQuickPicks ? appState.recentsAsList : (isHome && !isStationSection && tracks.count >= 8)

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

            if isStationSection {
                StationCardsShelf(tracks: tracks)
            } else if showsColumns {
                songColumns(tracks)
            } else {
                cards
            }
        }
    }

    private var cards: some View {
        let entries = ShelfIdentifiableItem.makeUnique(from: section.items, id: \.id)
        return PagedHorizontalShelf(itemIDs: entries.map(\.id)) {
            HStack(alignment: .top, spacing: density.cardGap) {
                ForEach(entries) { entry in
                    HomeCardView(item: entry.value, sectionItems: section.items, size: cardSize)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, RushTheme.pageGutter)
        }
        .frame(height: cardSize.height)
    }

    /// Balanced full-width multi-column track grid on macOS (no ragged 1/3 right gap).
    private func songColumns(_ tracks: [Track]) -> some View {
        let columnCount = tracks.count >= 12 ? 4 : (tracks.count >= 6 ? 2 : 1)
        let rowCount = (tracks.count + columnCount - 1) / columnCount
        let densityDelta = (density.rowVerticalPadding - UIDensity.studio.rowVerticalPadding) * 2
        let rowHeight = CompactTrackRowView.height(for: textSize) * max(1, textScale) + densityDelta
        let gridHeight = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * 6

        // Eager fixed-height rows instead of LazyVGrid nested inside LazyVStack.
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<rowCount, id: \.self) { row in
                HStack(spacing: density.cardGap) {
                    ForEach(0..<columnCount, id: \.self) { col in
                        let index = row * columnCount + col
                        if index < tracks.count {
                            CompactTrackRowView(track: tracks[index], queue: tracks)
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
    }

    private var layoutModePicker: some View {
        HStack(spacing: 2) {
            layoutModeButton(icon: "list.bullet", isList: true)
            layoutModeButton(icon: "square.grid.2x2", isList: false)
        }
        .padding(3)
        .rushContentControlSurface(in: Capsule())
    }

    private func layoutModeButton(icon: String, isList: Bool) -> some View {
        let selected = appState.recentsAsList == isList
        return Button {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.recentsAsList = isList
            }
        } label: {
            Image(systemName: icon)
                .font(.kres(.caption, weight: .semibold))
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

private extension Track {
    var isStationLike: Bool {
        let lower = title.lowercased()
        return lower.contains("station")
            || lower.contains("radio")
            || lower.contains("24/7")
            || lower.hasSuffix(" tv")
            || lower.contains(" tv |")
    }
}

/// Per-occurrence wrapper giving horizontal shelf items stable `String` identities across refreshes.
struct ShelfIdentifiableItem<Value>: Identifiable {
    let id: String
    let value: Value

    static func makeUnique<ID: Hashable>(
        from items: [Value],
        id keyPath: (Value) -> ID
    ) -> [ShelfIdentifiableItem<Value>] {
        var counts: [ID: Int] = [:]
        counts.reserveCapacity(items.count)
        return items.map { item in
            let rawID = keyPath(item)
            let occurrence = counts[rawID, default: 0]
            counts[rawID] = occurrence + 1
            return ShelfIdentifiableItem(id: "\(rawID)#\(occurrence)", value: item)
        }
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
        guard var low = indexes.first else { return }
        var high = low
        for idx in indexes.dropFirst() {
            if idx < low { low = idx }
            if idx > high { high = idx }
        }
        shown = low...high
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
/// Supports either integer-indexed or stable `String`-identified `scrollTargetLayout()` children.
struct PagedHorizontalShelf<Content: View>: View {
    private let itemCount: Int
    private let itemIDs: [String]?
    private let alwaysShowArrows: Bool
    @ViewBuilder private let content: () -> Content

    @State private var isHovering = false
    @State private var scrollPos = ScrollPosition(idType: Int.self)
    @State private var stringScrollPos = ScrollPosition(idType: String.self)
    @State private var paging = ShelfPaging()
    @State private var canGoBack = false
    @State private var canGoForward = true
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    init(itemCount: Int, alwaysShowArrows: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.itemCount = itemCount
        self.itemIDs = nil
        self.alwaysShowArrows = alwaysShowArrows
        self.content = content
    }

    init(itemIDs: [String], alwaysShowArrows: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.itemCount = itemIDs.count
        self.itemIDs = itemIDs
        self.alwaysShowArrows = alwaysShowArrows
        self.content = content
    }

    var body: some View {
        ZStack {
            if let itemIDs {
                ScrollView(.horizontal, showsIndicators: false) {
                    content()
                }
                .scrollPosition($stringScrollPos)
                .modifier(
                    ShelfStringVisibilityTracker(
                        enabled: itemCount > 1 && (alwaysShowArrows || isHovering),
                        itemIDs: itemIDs,
                        paging: paging,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward
                    )
                )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    content()
                }
                .scrollPosition($scrollPos)
                .modifier(
                    ShelfVisibilityTracker(
                        enabled: itemCount > 1 && (alwaysShowArrows || isHovering),
                        itemCount: itemCount,
                        paging: paging,
                        canGoBack: $canGoBack,
                        canGoForward: $canGoForward
                    )
                )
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
            if let itemIDs {
                guard itemIDs.indices.contains(index) else { return }
                stringScrollPos.scrollTo(id: itemIDs[index], anchor: .leading)
            } else {
                scrollPos.scrollTo(id: index, anchor: .leading)
            }
        }
    }

    private func pagingArrow(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.kres(.body, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.68), in: Circle())
                .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
        }
        .buttonStyle(RushPressStyle())
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

private struct ShelfVisibilityTracker: ViewModifier {
    let enabled: Bool
    let itemCount: Int
    let paging: ShelfPaging
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.95) { shown in
                paging.update(shown: shown)
                // Only a change at either end redraws the row, not every card that goes by.
                if canGoBack != paging.canGoBack { canGoBack = paging.canGoBack }
                let hasMore = paging.canGoForward(count: itemCount)
                if canGoForward != hasMore { canGoForward = hasMore }
            }
        } else {
            content
        }
    }
}

private struct ShelfStringVisibilityTracker: ViewModifier {
    let enabled: Bool
    let itemIDs: [String]
    let paging: ShelfPaging
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.onScrollTargetVisibilityChange(idType: String.self, threshold: 0.95) { shownIDs in
                let indexByID = Dictionary(
                    itemIDs.enumerated().map { ($1, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                paging.update(shown: shownIDs.compactMap { indexByID[$0] })
                if canGoBack != paging.canGoBack { canGoBack = paging.canGoBack }
                let hasMore = paging.canGoForward(count: itemIDs.count)
                if canGoForward != hasMore { canGoForward = hasMore }
            }
        } else {
            content
        }
    }
}

/// Worked out once for a whole row, so no card is asked for its height.
struct HomeCardSize {
    let side: CGFloat
    let textHeight: CGFloat
    let titleLines: Int
    var height: CGFloat { side + 8 + textHeight }
    var isLarge: Bool { side > 160 }

    init(side: CGFloat, textScale: CGFloat, titleLines: Int = 1, isTouch: Bool = false) {
        self.side = side
        self.titleLines = titleLines
        let oneTitleLine: CGFloat = side > 160 ? 46 : 42
        let moreLines = CGFloat(titleLines - 1) * (side > 160 ? 24 : 22)
        textHeight = isTouch ? ((oneTitleLine + moreLines) * max(1, textScale)).rounded(.up) : 38
    }
}

extension View {
    /// A column of songs in a sideways row.
    func songColumnWidth() -> some View {
        frame(width: 344)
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
        let artworkShape = RoundedRectangle(cornerRadius: RushTheme.cardRadius, style: .continuous)
        Button {
            activateItem()
        } label: {
            VStack(alignment: .leading, spacing: RushTheme.spaceSM) {
                ZStack(alignment: .bottomTrailing) {
                    ArtworkImage(url: item.artworkURL, cornerRadius: RushTheme.cardRadius, targetSize: size.side)
                        .frame(width: size.side, height: size.side)
                        .background {
                            // Cast the shadow only on hover so resting cards inside horizontal shelves skip blur passes while scrolling.
                            artworkShape
                                .fill(RushTheme.elevatedSurface)
                                .shadow(
                                    color: isHovering ? .black.opacity(0.42) : .clear,
                                    radius: isHovering ? 14 : 0,
                                    y: isHovering ? 6 : 0
                                )
                        }
                        .rushHairlineBorder(artworkShape)

                    if isHovering {
                        Image(systemName: "play.fill")
                            .font(.kres(.body, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color.black.opacity(0.66), in: Circle())
                            .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
                            .padding(RushTheme.spaceSM)
                            .accessibilityHidden(true)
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
        .rushCardFocusRing(shape: artworkShape)
        .accessibilityAction(named: "Play") {
            activateItem()
        }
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

extension Array where Element == HomeItem {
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

enum HomeMood: String, CaseIterable, Identifiable, Hashable {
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

