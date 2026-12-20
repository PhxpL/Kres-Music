import RushCore
import SwiftUI

struct HomeAndExploreView: View {
    let title: String
    let sections: [HomeSection]
    let isLoading: Bool
    let isHome: Bool
    let onRefresh: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Namespace private var recentsToggleNamespace

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        RushPullToRefreshScrollView(isRefreshing: isLoading, onRefresh: onRefresh) {
            LazyVStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center) {
                    Text(title)
                        .font(RushTheme.pageTitle(28))
                        .foregroundStyle(.white)

                    Spacer()

                    GlassEffectContainer(spacing: 8) {
                        Button(action: onRefresh) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(RushPressStyle())
                        .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
                        .help("Refresh \(title)")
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
                        description: Text("Check your internet connection or refresh to load \(title).")
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    ForEach(Array(sections.enumerated()), id: \.element.id) { idx, section in
                        let trackItems = section.items.compactMap { item -> Track? in
                            if case .track(let t) = item { return t }
                            return nil
                        }
                        let isQuickPicks = isHome && trackItems.count >= 4 && (idx == 0 || section.title.localizedCaseInsensitiveContains("quick") || section.title.localizedCaseInsensitiveContains("recent"))

                        if isQuickPicks {
                            quickPicksSection(section: section, tracks: trackItems)
                        } else {
                            standardShelfSection(section: section)
                        }
                    }
                }
            }
            .padding(.bottom, 36)
        }
        .background(Color.clear)
    }

    private var signInBanner: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(RushTheme.insetFill)
                    .frame(width: 42, height: 42)
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(RushTheme.playingAccent)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Sign in to YouTube Music")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Sync your Liked Music, personal playlists, and brand channels.")
                    .font(.system(size: 12))
                    .foregroundStyle(RushTheme.secondaryText)
            }

            Spacer()

            Button("Sign In") {
                appState.showLoginSheet = true
            }
            .buttonStyle(.glassProminent)
            .tint(RushTheme.playingAccent)
        }
        .padding(14)
        .rushElevatedCard(cornerRadius: 14)
    }

    @ViewBuilder
    private func quickPicksSection(section: HomeSection, tracks: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text(section.title)
                    .font(RushTheme.sectionTitle(20))
                    .foregroundStyle(.white)

                Spacer()

                GlassEffectContainer(spacing: 4) {
                    HStack(spacing: 2) {
                        layoutModeButton(icon: "list.bullet", isList: true)
                        layoutModeButton(icon: "square.grid.2x2", isList: false)
                    }
                    .padding(3)
                    .rushChromeGlass(in: Capsule(), reduceTransparency: reduceTransparency)
                }
            }
            .padding(.horizontal, RushTheme.pageGutter)

            if appState.recentsAsList {
                let columns = stride(from: 0, to: tracks.count, by: 4).map {
                    Array(tracks[$0..<min($0 + 4, tracks.count)])
                }

                PagedHorizontalShelf(itemCount: columns.count) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(Array(columns.enumerated()), id: \.offset) { colIdx, colTracks in
                            VStack(spacing: 2) {
                                ForEach(colTracks) { track in
                                    CompactTrackRowView(track: track, queue: tracks)
                                }
                            }
                            .frame(width: 344)
                            .id(colIdx)
                        }
                    }
                    .padding(.horizontal, RushTheme.pageGutter)
                }
            } else {
                standardShelfScroll(section: section)
            }
        }
    }

    @ViewBuilder
    private func layoutModeButton(icon: String, isList: Bool) -> some View {
        let selected = appState.recentsAsList == isList
        Button {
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
        }
        .buttonStyle(RushPressStyle())
    }

    @ViewBuilder
    private func standardShelfSection(section: HomeSection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(section.title)
                .font(RushTheme.sectionTitle(20))
                .foregroundStyle(.white)
                .padding(.horizontal, RushTheme.pageGutter)

            standardShelfScroll(section: section)
        }
    }

    @ViewBuilder
    private func standardShelfScroll(section: HomeSection) -> some View {
        PagedHorizontalShelf(itemCount: section.items.count) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(section.items.indices, id: \.self) { idx in
                    HomeCardView(item: section.items[idx], sectionItems: section.items)
                        .id(idx)
                }
            }
            .padding(.horizontal, RushTheme.pageGutter)
        }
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
            }
        }
    }
}

/// Horizontal scroll shelf with BitChord-1.8 desktop hover paging arrows.
struct PagedHorizontalShelf<Content: View>: View {
    let itemCount: Int
    @ViewBuilder let content: () -> Content

    @State private var isHovering = false
    @State private var scrollPos = ScrollPosition(idType: Int.self)
    @State private var currentLeadingIndex = 0
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        ZStack {
            ScrollView(.horizontal, showsIndicators: false) {
                content()
                    .scrollTargetLayout()
            }
            .scrollPosition($scrollPos)
            .onChange(of: scrollPos.viewID(type: Int.self)) { _, newID in
                if let newID {
                    currentLeadingIndex = newID
                }
            }

            if isHovering && itemCount > 3 {
                HStack {
                    if currentLeadingIndex > 0 {
                        pagingArrow(systemName: "chevron.left") {
                            let target = max(0, currentLeadingIndex - 3)
                            currentLeadingIndex = target
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                scrollPos.scrollTo(id: target, anchor: .leading)
                            }
                        }
                    }

                    Spacer()

                    if currentLeadingIndex < max(0, itemCount - 3) {
                        pagingArrow(systemName: "chevron.right") {
                            let target = min(max(0, itemCount - 1), currentLeadingIndex + 3)
                            currentLeadingIndex = target
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                scrollPos.scrollTo(id: target, anchor: .leading)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .transition(.opacity)
            }
        }
        .onHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
    }

    private func pagingArrow(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
        }
        .buttonStyle(RushPressStyle())
        .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
    }
}

private struct HomeCardView: View {
    let item: HomeItem
    let sectionItems: [HomeItem]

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
                    ArtworkImage(url: item.artworkURL, cornerRadius: 10, targetSize: 160)
                        .frame(width: 160, height: 160)
                        .background(RushTheme.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .rushHairlineBorder(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: .black.opacity(isHovering ? 0.45 : 0.25), radius: isHovering ? 16 : 8, y: isHovering ? 8 : 4)

                    if isHovering {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .rushChromeGlass(in: Circle(), interactive: true, reduceTransparency: reduceTransparency)
                            .padding(9)
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                    }
                }
                .scaleEffect(!reduceMotion && isHovering ? 1.03 : 1.0)
                .animation(RushMotion.hover(reduceMotion: reduceMotion), value: isHovering)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(RushTheme.cardTitle)
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(item.subtitle)
                        .font(RushTheme.cardSubtitle)
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }
                .frame(width: 160, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushInteractiveCardStyle())
        .onHover { hovering in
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
