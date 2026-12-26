import RushCore
import SwiftUI

struct RootSplitView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.showAppSettings) private var showAppSettings
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @AppStorage("kres.sidebar.playlistsExpanded") private var isPlaylistsExpanded: Bool = true
    @State private var isCompactWidth: Bool = false
    private let playerBarPlace: PlayerBarPlace = SystemDevice.isTouch ? .bottom : .top
    @State private var isSidebarExpanded: Bool = true
    @State private var userToggledSidebar: Bool = false
    /// The height of an iPad window's own buttons. None while the app fills the screen.
    @State private var windowButtonsHeight: CGFloat = 0
    @State private var playerBarHeight: CGFloat = 78
    @State private var playerBarSink: CGFloat = 0
    @State private var rootHeight: CGFloat = 0
    @State private var rootWidth: CGFloat = 0
    /// How far up from the safe area the player reaches, which is what the page makes room for.
    private var playerBarReach: CGFloat { playerBarHeight - playerBarSink }
    @Namespace private var playerNamespace
    /// The full-screen player has finished sliding up, so nothing of the page shows.
    @State private var isPlayerSettled = false
    /// The full-screen player is being dragged down, which shows the page behind it.
    @State private var isPlayerPulledDown = false
    @AppStorage(FirstLaunchTermsSheet.storageKey) private var acceptedTermsVersion = 0

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    /// A message stays above the player at the bottom, or the row of buttons of the full-screen player.
    private var noticeGap: CGFloat {
        if appState.isNowPlayingExpanded { return SystemDevice.isTouch ? 72 : 88 }
        return playerBarPlace == .bottom ? FloatingGlassPlayerBar.room(barHeight: playerBarReach) : 24
    }

    /// An icon of the sidebar: big enough for a finger, and as it was for a pointer.
    private static var iconSide: CGFloat { SystemDevice.isTouch ? TouchDesign.fingerSize : 38 }

    /// The full-screen player and karaoke use every part of the window.
    private var coversWholeWindow: Bool { appState.isNowPlayingExpanded || appState.isKaraokeActive }

    /// The page stays in place under the full-screen player, so it is there the moment that moves.
    private var isPageHidden: Bool { appState.isNowPlayingExpanded && isPlayerSettled && !isPlayerPulledDown }

    /// On a touch screen the open sidebar slides over the page. A phone has no room beside it.
    private var sidebarCoversPage: Bool { playerBarPlace == .bottom }

    private func closeSidebarOverPage() {
        guard sidebarCoversPage else { return }
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) { isSidebarExpanded = false }
    }

    private func setSidebar(expanded: Bool) {
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
            userToggledSidebar = true
            isSidebarExpanded = expanded
        }
        RushHaptics.alignment()
    }

    /// A swipe from the left edge goes back, as the Back button does. One from the right opens the menu.
    private func edgeSwipe(isMenuOpen: Bool, containerHeight: CGFloat, bottomExclusion: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 20).onEnded { drag in
            let action = EdgeSwipe.action(
                startX: drag.startLocation.x,
                startY: drag.startLocation.y,
                containerHeight: containerHeight,
                containerWidth: rootWidth,
                bottomExclusion: bottomExclusion,
                translation: drag.translation,
                isMenuOpen: isMenuOpen,
                isInnerPage: appState.selectedDestination.isInnerPage,
                canGoBack: appState.canGoBack
            )
            switch action {
            case .back: appState.goBack()
            case .openMenu: setSidebar(expanded: true)
            case .closeMenu: setSidebar(expanded: false)
            case nil: break
            }
        }
    }

    var body: some View {
        @Bindable var state = appState
        let showExpanded = userToggledSidebar ? isSidebarExpanded : !isCompactWidth && !sidebarCoversPage
        let sidebarWidth: CGFloat = showExpanded ? RushTheme.sidebarWidth : RushTheme.collapsedSidebarWidth
        let isPageCovered = showExpanded && sidebarCoversPage

        ZStack {
            SongReactiveTranslucentBackdrop()
                .ignoresSafeArea()
                .opacity(isPageHidden ? 0 : 1)
                .animation(nil, value: isPageHidden)

            HStack(spacing: 0) {
                if !SystemDevice.isTouch {
                    collapsibleSidebar(isExpanded: showExpanded)
                        .chromeTextSize()
                        .frame(width: sidebarWidth)
                        .background {
                            ZStack {
                                Color.black.opacity(reduceTransparency ? 0.55 : 0.24)
                                if !reduceTransparency, appState.followsSongColor {
                                    appState.palette.subtleGlassTint.opacity(0.18)
                                }
                            }
                        }
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(RushTheme.hairline)
                                .frame(width: 0.5)
                        }
                        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: showExpanded)
                        .zIndex(1)
                }

                detailContent
                    // The open sidebar covers the page on a touch screen: VoiceOver stays in the menu.
                    .accessibilityHidden(isPageCovered)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The room for the bar stays when the bar is small, so the page never jumps.
                    .safeAreaInset(edge: playerBarPlace == .top ? .top : .bottom, spacing: 0) {
                        Color.clear
                            .frame(height: FloatingGlassPlayerBar.room(barHeight: playerBarReach))
                            .allowsHitTesting(false)
                    }
                    .overlay {
                        if playerBarPlace == .top {
                            FloatingGlassPlayerBar(namespace: playerNamespace, barHeight: $playerBarHeight)
                        }
                    }
            }
            .overlay {
                if playerBarPlace == .bottom {
                    FloatingGlassPlayerBar(namespace: playerNamespace, barHeight: $playerBarHeight, sink: $playerBarSink, place: .bottom)
                        .chromeTextSize()
                        .accessibilityHidden(isPageCovered)
                }
            }
            // Over the player, which a long menu may reach.
            .overlay {
                if SystemDevice.isTouch {
                    touchMenu(isOpen: showExpanded)
                        .padding(.top, windowButtonsHeight)
                        .chromeTextSize()
                }
            }
            // The keyboard covers the player instead of pushing it up over what you are searching.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .scrollDismissesKeyboard(.immediately)
            // Covered, but still there: VoiceOver would read the page behind the player.
            .accessibilityHidden(coversWholeWindow)
            .allowsHitTesting(!appState.isNowPlayingExpanded)
            .opacity(isPageHidden ? 0 : 1)
            .animation(nil, value: isPageHidden)
            .simultaneousGesture(
                edgeSwipe(
                    isMenuOpen: isPageCovered,
                    containerHeight: rootHeight,
                    bottomExclusion: playerBarPlace == .bottom ? FloatingGlassPlayerBar.room(barHeight: playerBarHeight) : 0
                ),
                isEnabled: SystemDevice.isTouch && !coversWholeWindow
            )
            .mainWindowChrome(isHidden: coversWholeWindow) {
                Button {
                    setSidebar(expanded: !showExpanded)
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .iconHelp(showExpanded ? "Collapse Sidebar" : "Expand Sidebar")

                Button {
                    appState.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(!appState.canGoBack)
                .iconHelp("Back")

                Button {
                    appState.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(!appState.canGoForward)
                .iconHelp("Forward")
            }

            if appState.isNowPlayingExpanded {
                ImmersiveNowPlayingView(namespace: playerNamespace, isPulledDown: $isPlayerPulledDown)
                    // It keeps clear of the Mac's window buttons by itself.
                    .ignoresSafeArea(.container, edges: SystemDevice.isTouch ? [] : .top)
                    .accessibilityHidden(appState.isKaraokeActive)
                    .zIndex(20)
                    // Up from the bottom and back down, however it was opened or closed.
                    .transition(
                        (reduceMotion ? AnyTransition.opacity : .move(edge: .bottom))
                            .animation(RushMotion.player(reduceMotion: reduceMotion))
                    )
            }

            if appState.isKaraokeActive {
                KaraokeView()
                    .zIndex(30)
                    .transition(.opacity)
            }

            ActionNoticeView(reduceMotion: reduceMotion)
                .chromeTextSize()
                // Clear of the small player in the corner.
                .padding(.horizontal, SystemDevice.isTouch ? 76 : 24)
                .padding(.bottom, noticeGap)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .zIndex(40)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { rootHeight = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rootWidth = $0 }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width < 780
        } action: { oldCollapsed, newCollapsed in
            isCompactWidth = newCollapsed
            if oldCollapsed != newCollapsed {
                userToggledSidebar = false
                isSidebarExpanded = !newCollapsed
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            SystemDevice.isTouch ? max(0, proxy.containerCornerInsets.topLeading.height - proxy.safeAreaInsets.top) : 0
        } action: { windowButtonsHeight = $0 }
        .task(id: appState.isNowPlayingExpanded) {
            isPlayerSettled = false
            isPlayerPulledDown = false
            guard appState.isNowPlayingExpanded else { return }
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { isPlayerSettled = true }
        }
        .pageTextSize()
        .spacebarPlayPause {
            appState.engine.togglePlayPause()
        }
        .escapeKeyHandler(onEscape: handleEscapeKey)
        .sheet(isPresented: $state.showImportSheet) {
            AlbumImportSheet()
                .environment(appState)
        }
        .sheet(isPresented: $state.showLoginSheet) {
            YouTubeLoginSheet { accountInfo in
                appState.completeSignIn(accountInfo)
            }
            .environment(appState)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .sheet(isPresented: $state.showAudioLabsSheet) {
            AudioLabsSheet()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .sheet(item: $state.lyricShare) { request in
            LyricShareSheet(request: request)
        }
        .sheet(isPresented: $state.showTrackInfoSheet) {
            if let track = appState.trackInfoTarget ?? appState.engine.currentTrack {
                TrackInfoSheet(track: track)
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: Binding(
            get: { acceptedTermsVersion < FirstLaunchTermsSheet.currentVersion },
            set: { _ in }
        )) {
            FirstLaunchTermsSheet {
                acceptedTermsVersion = FirstLaunchTermsSheet.currentVersion
            }
            .environment(appState)
            .environment(\.rustGlassTintLevel, appState.glassTintLevel)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        // After the sheets, so their sliders follow the song's colour too.
        .tint(appState.accent)
        .onKeyPress(.escape) {
            handleEscapeKey() ? .handled : .ignored
        }
    }

    private func handleEscapeKey() -> Bool {
        if appState.isKaraokeActive {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.stopKaraoke() }
            return true
        }
        if appState.showAccountSwitcher {
            appState.showAccountSwitcher = false
            return true
        }
        if appState.isNowPlayingExpanded {
            withAnimation(RushMotion.player(reduceMotion: reduceMotion)) {
                appState.isNowPlayingExpanded = false
            }
            return true
        }
        if appState.sidePanel != nil {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.sidePanel = nil
            }
            return true
        }
        return false
    }

    private var detailContent: some View {
        ZStack(alignment: .trailing) {
            Color.clear
                .ignoresSafeArea()

            destinationContent
                // The menu button has the top left corner to itself.
                .safeAreaInset(edge: .top, spacing: 0) {
                    if SystemDevice.isTouch {
                        Color.clear
                            .frame(height: FoldingMenu<EmptyView>.room + windowButtonsHeight)
                            .allowsHitTesting(false)
                    }
                }
                // From zero, so a page that is too wide cannot push the sidebar off the screen.
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .modifier(FadesUnderPlayerBar(place: playerBarPlace, barHeight: playerBarReach, reduceMotion: reduceMotion))
                .modifier(FadesUnderTopRow(height: SystemDevice.isTouch ? FoldingMenu<EmptyView>.room + windowButtonsHeight : 0))
                .trackpadSwipeNavigate(
                    canGoBack: appState.canGoBack && !appState.isNowPlayingExpanded,
                    canGoForward: appState.canGoForward && !appState.isNowPlayingExpanded,
                    reduceMotion: reduceMotion,
                    onBack: { appState.goBack() },
                    onForward: { appState.goForward() }
                )

            if SystemDevice.isTouch {
                panelBox
                    .modifier(FillsPlayerBarRoom(place: playerBarPlace, barHeight: playerBarReach, reduceMotion: reduceMotion))
                    .zIndex(10)
            } else if !isPageHidden, let panel = appState.sidePanel {
                // It floats over the page, which keeps its width and its buttons their places.
                sidePanel(panel)
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 8)
                    .padding([.trailing, .bottom], 16)
                    .padding(.top, 4)
                    .frame(maxWidth: Self.sidePanelRoom)
                    .modifier(FillsPlayerBarRoom(place: playerBarPlace, barHeight: playerBarReach, reduceMotion: reduceMotion))
                    .zIndex(10)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private static var sidePanelRoom: CGFloat { RushTheme.sidePanelWidth + 20 }

    private func sidePanel(_ panel: SidePanelMode) -> some View {
        SidePanelColumn(mode: panel) {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.sidePanel = nil
            }
        }
    }

    /// Lyrics or the queue on a touch screen.
    private var panelBox: some View {
        GeometryReader { page in
            let box = PanelBox.frame(in: page.frame(in: .global))
            ZStack(alignment: .bottomLeading) {
                if !appState.isNowPlayingExpanded, appState.sidePanel != nil {
                    Color.black.opacity(0.001)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                appState.sidePanel = nil
                            }
                        }
                        .accessibilityHidden(true)
                } else {
                    Color.clear.allowsHitTesting(false)
                }
                if !appState.isNowPlayingExpanded, let panel = appState.sidePanel {
                    sidePanel(panel)
                        .environment(\.layoutDirection, layoutDirection)
                        .frame(width: box.width, height: box.height)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.05, anchor: PanelBox.anchor(from: appState.sidePanelButton, in: box))
                                    .combined(with: .opacity)
                        )
                }
            }
            .padding(PanelBox.margin)
        }
        // The box's place is worked out from the left, across the page from the small player.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func touchMenu(isOpen: Bool) -> some View {
        ZStack {
            if isOpen {
                // A touch beside the menu closes it, and does nothing to the page.
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { closeSidebarOverPage() }
                    .accessibilityHidden(true)
            }
            FoldingMenu(
                isOpen: isOpen,
                reduceMotion: reduceMotion,
                reduceTransparency: reduceTransparency,
                toggle: { setSidebar(expanded: !isOpen) }
            ) {
                VStack(spacing: 4) {
                    ForEach(TouchMenuPages.folded, id: \.self) { page in
                        if page == .explore {
                            sidebarNavButton(title: "Explore", systemImage: "safari", destination: page, isExpanded: false)
                            menuDivider
                        } else {
                            libraryNavButton(page, isExpanded: false)
                        }
                    }
                    menuDivider
                    if let update = appState.availableUpdate {
                        Link(destination: update.page) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(appState.accent)
                                .frame(width: Self.iconSide, height: Self.iconSide)
                        }
                        .accessibilityLabel("See what's new")
                    }
                    compactSidebarFooter
                }
                // The first icon sits in the middle of the capsule's round end.
                .padding(.top, (FoldingMenu<EmptyView>.width - Self.iconSide) / 2)
            }

            // At the top left, across from the menu: Back on a page opened from another, then Search and Home.
            HStack(spacing: TouchMenuPages.buttonSpacing) {
                if appState.selectedDestination.isInnerPage, appState.canGoBack {
                    TopRowButton(
                        title: "Back",
                        systemImage: "chevron.backward",
                        tint: .white.opacity(0.92),
                        reduceTransparency: reduceTransparency
                    ) {
                        appState.goBack()
                        closeSidebarOverPage()
                    }
                    .transition(.opacity)
                }
                ForEach(TouchMenuPages.corner, id: \.self) { page in
                    let isTuckedAway = TouchMenuPages.isTuckedAway(page, isScrolledDown: appState.isPlayerBarSmall)
                    TopRowButton(
                        title: page == .home ? "Home" : "Search",
                        systemImage: page == .home ? "house" : "magnifyingglass",
                        tint: appState.selectedDestination == page ? appState.accent : .white.opacity(0.92),
                        reduceTransparency: reduceTransparency
                    ) {
                        appState.navigate(to: page)
                        closeSidebarOverPage()
                    }
                    .accessibilityAddTraits(appState.selectedDestination == page ? .isSelected : [])
                    // Into the button on its left, and out of it again.
                    .scaleEffect(isTuckedAway && !reduceMotion ? 0.4 : 1)
                    .offset(x: isTuckedAway && !reduceMotion ? -(FoldingMenu<EmptyView>.width + TouchMenuPages.buttonSpacing) : 0)
                    .opacity(isTuckedAway ? 0 : 1)
                    .allowsHitTesting(!isTuckedAway)
                    .accessibilityHidden(isTuckedAway)
                }
            }
            .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(RushTheme.hairline)
            .frame(width: 28, height: 0.5)
            .padding(.vertical, 4)
    }

    @ViewBuilder
    private func collapsibleSidebar(isExpanded: Bool) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 18 : 6) {
                    sidebarSection(title: "Discover", isExpanded: isExpanded) {
                        sidebarNavButton(title: "Home", systemImage: "house", selectedSystemImage: "house.fill", destination: .home, isExpanded: isExpanded)
                        sidebarNavButton(title: "Explore", systemImage: "safari", selectedSystemImage: "safari.fill", destination: .explore, isExpanded: isExpanded)
                        sidebarNavButton(title: "Search", systemImage: "magnifyingglass", destination: .search, isExpanded: isExpanded)
                    }

                    if AppFeature.party.isAvailable() {
                        if !isExpanded {
                            Rectangle()
                                .fill(RushTheme.hairline)
                                .frame(width: 28, height: 0.5)
                                .padding(.vertical, 4)
                        }
                        sidebarSection(title: "Social", isExpanded: isExpanded) {
                            partyNavButton(isExpanded: isExpanded)
                        }
                    }

                    if !isExpanded {
                        Rectangle()
                            .fill(RushTheme.hairline)
                            .frame(width: 28, height: 0.5)
                            .padding(.vertical, 4)
                    }

                    sidebarSection(title: "Library", isExpanded: isExpanded) {
                        ForEach(SidebarDestination.libraryPages(), id: \.self) { page in
                            libraryNavButton(page, isExpanded: isExpanded)
                        }
                    }

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 4) {
                            Button {
                                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                    isPlaylistsExpanded.toggle()
                                }
                                RushHaptics.alignment()
                            } label: {
                                HStack(spacing: 6) {
                                    Text("Playlists")
                                        .font(.kres(10, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.42))
                                        .textCase(.uppercase)
                                        .tracking(0.8)
                                    if !appState.userPlaylists.isEmpty {
                                        Text("\(appState.userPlaylists.count)")
                                            .font(.kres(9.5, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(.white.opacity(0.62))
                                            .padding(.horizontal, 5.5)
                                            .padding(.vertical, 1)
                                            .background(Color.white.opacity(0.09), in: Capsule())
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.40))
                                        .rotationEffect(.degrees(isPlaylistsExpanded ? 0 : -90))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .iconHelp(isPlaylistsExpanded ? "Collapse Playlists" : "Expand Playlists")

                            if isPlaylistsExpanded {
                                if appState.userPlaylists.isEmpty {
                                    Label(appState.isSignedIn ? "No playlists yet" : "Sign in to sync", systemImage: "music.note.list")
                                        .font(.kres(12))
                                        .foregroundStyle(.white.opacity(0.48))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                } else {
                                    LazyVStack(alignment: .leading, spacing: 2) {
                                        ForEach(appState.orderedSidebarPlaylists) { playlist in
                                            let pinned = appState.isPlaylistPinned(playlist.id)
                                            let selected = appState.selectedDestination == .playlist(playlist)
                                            SidebarPlaylistRow(
                                                title: playlist.title,
                                                isSelected: selected,
                                                isPinned: pinned,
                                                accent: appState.accent
                                            ) {
                                                appState.navigate(to: .playlist(playlist))
                                                closeSidebarOverPage()
                                            }
                                            .contextMenu {
                                                Button(pinned ? "Unpin Playlist" : "Pin to Top", systemImage: pinned ? "pin.slash" : "pin") {
                                                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                                        appState.togglePinPlaylist(playlist)
                                                    }
                                                    RushHaptics.alignment()
                                                }
                                                Button("Open Playlist", systemImage: "arrow.right.circle") {
                                                    appState.openPlaylist(playlist)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, isExpanded ? 12 : 8)
                .padding(.vertical, 14)
            }

            sidebarFooter(isExpanded: isExpanded)
        }
    }

    private func sidebarFooter(isExpanded: Bool) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(RushTheme.hairline)
                .frame(height: 0.5)

            if isExpanded {
                if let update = appState.availableUpdate {
                    updateNotice(update)
                }
                sidebarAccountChrome
            } else {
                compactSidebarFooter
            }
        }
    }

    @ViewBuilder
    private func sidebarSection<Content: View>(title: LocalizedStringKey, isExpanded: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 3 : 4) {
            if isExpanded {
                Text(title)
                    .font(.kres(10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.42))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 3)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: isExpanded ? .leading : .center)
    }

    @ViewBuilder
    private func libraryNavButton(_ page: SidebarDestination, isExpanded: Bool) -> some View {
        switch page {
        case .library: sidebarNavButton(title: "Library", systemImage: "square.stack", selectedSystemImage: "square.stack.fill", destination: page, isExpanded: isExpanded)
        case .likedMusic: sidebarNavButton(title: "Liked Music", systemImage: "heart", selectedSystemImage: "heart.fill", destination: page, isExpanded: isExpanded)
        case .downloads: sidebarNavButton(title: "Downloads", systemImage: "arrow.down.circle", selectedSystemImage: "arrow.down.circle.fill", destination: page, isExpanded: isExpanded)
        case .localLibrary: sidebarNavButton(title: "Local Library", systemImage: "folder", selectedSystemImage: "folder.fill", destination: page, isExpanded: isExpanded)
        case .replay: sidebarNavButton(title: "Replay", systemImage: "chart.bar", selectedSystemImage: "chart.bar.fill", destination: page, isExpanded: isExpanded)
        default: EmptyView()
        }
    }

    @ViewBuilder
    private func partyNavButton(isExpanded: Bool) -> some View {
        SidebarPartyButton(
            isSelected: appState.selectedDestination == .party,
            isActive: appState.isPartyActive,
            guestCount: appState.partyGuests.count,
            isExpanded: isExpanded,
            accent: appState.accent,
            iconSide: Self.iconSide,
            collapsedShape: collapsedIconShape
        ) {
            appState.navigate(to: .party)
            closeSidebarOverPage()
        }
    }

    @ViewBuilder
    private func sidebarNavButton(
        title: LocalizedStringKey,
        systemImage: String,
        selectedSystemImage: String? = nil,
        destination: SidebarDestination,
        isExpanded: Bool
    ) -> some View {
        SidebarNavButton(
            title: title,
            systemImage: systemImage,
            selectedSystemImage: selectedSystemImage ?? systemImage,
            isSelected: appState.selectedDestination == destination,
            isExpanded: isExpanded,
            accent: appState.accent,
            iconSide: Self.iconSide,
            collapsedShape: collapsedIconShape
        ) {
            appState.navigate(to: destination)
            closeSidebarOverPage()
        }
    }

    /// Round on a touch screen, like the capsule the icons stand in.
    private var collapsedIconShape: AnyShape {
        SystemDevice.isTouch ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var compactSidebarFooter: some View {
        VStack(spacing: 8) {
            Button(action: openAccount) {
                accountAvatarBadge(size: 28)
                    .frame(width: Self.iconSide, height: Self.iconSide)
                    .contentShape(Circle())
            }
            .buttonStyle(RushPressStyle())
            .help(activeDisplayName)
            // Or VoiceOver reads the symbol's own name, "Add People".
            .accessibilityLabel(activeDisplayName)
            .accountList(isPresented: accountListBinding)

            Button {
                closeSidebarOverPage()
                showAppSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: Self.iconSide, height: Self.iconSide)
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(RushPressStyle())
            .iconHelp("Settings")
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var destinationContent: some View {
        switch appState.selectedDestination {
        case .home:
            HomeAndExploreView(
                title: "Home",
                sections: appState.homeSections,
                isLoading: appState.isLoadingHome || (!appState.hasLoadedHome && appState.homeSections.isEmpty),
                isHome: true,
                onRefresh: { Task { await appState.loadHome(force: true) } }
            )
        case .explore:
            HomeAndExploreView(
                title: "Explore",
                sections: appState.exploreSections,
                isLoading: appState.isLoadingExplore || (!appState.hasLoadedExplore && appState.exploreSections.isEmpty),
                isHome: false,
                onRefresh: { Task { await appState.loadExplore(force: true) } }
            )
            .task { await appState.loadExplore() }
        case .search:
            SearchView()
        case .library:
            LibraryView()
        case .likedMusic:
            PlaylistDetailView(
                detail: appState.likedPlaylist,
                isLoading: appState.isLoadingLibrary,
                isAlbum: false
            )
        case .downloads:
            DownloadsView()
        case .localLibrary:
            LocalLibraryView()
        case .replay:
            ReplayView()
        case .party:
            PartyPageView()
        case .playlist(let summary):
            PlaylistDetailView(
                detail: appState.activePlaylistDetail,
                isLoading: appState.isLoadingPlaylist,
                isAlbum: summary.isAlbum
            )
            .onAppear {
                if !appState.isLoadingPlaylist && appState.activePlaylistDetail?.id != summary.browseId {
                    appState.openPlaylist(summary)
                }
            }
        case .album(let summary):
            PlaylistDetailView(
                detail: appState.activePlaylistDetail,
                isLoading: appState.isLoadingPlaylist,
                isAlbum: true
            )
            .onAppear {
                if !appState.isLoadingPlaylist && appState.activePlaylistDetail?.id != summary.browseId {
                    appState.openPlaylist(summary)
                }
            }
        case .artist(let summary):
            ArtistDetailView(
                data: appState.activeArtistData,
                isLoading: appState.isLoadingArtist
            )
            .onAppear {
                if !appState.isLoadingArtist && appState.activeArtistData?.summary.browseId != summary.browseId {
                    appState.openArtist(id: summary.browseId, name: summary.title)
                }
            }
        }
    }

    private func updateNotice(_ release: AppRelease) -> some View {
        HStack(spacing: 8) {
            Link(destination: release.page) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill")
                        .foregroundStyle(appState.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("KresMusic \(release.version)")
                            .font(.kres(12, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("See what's new")
                            .font(.kres(11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            Button { appState.dismissUpdate() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(RushTheme.secondaryText)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .fingerSized()
            }
                .iconHelp("Hide until the next version")
        }
        .buttonStyle(.plain)
        .padding(10)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    /// The one place for the account: signed out it opens the sign-in page, signed in the list of accounts.
    private var sidebarAccountChrome: some View {
        HStack(spacing: 2) {
            Button(action: openAccount) {
                HStack(spacing: 10) {
                    accountAvatarBadge(size: 30)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(activeDisplayName)
                            .font(.kres(13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(activeDisplaySubtitle)
                            .font(.kres(11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    .lineLimit(1)

                    Spacer(minLength: 0)

                    if hasAccounts {
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle())
            .help(hasAccounts ? "Accounts & Channels" : "Sign in to YouTube Music")
            .accountList(isPresented: accountListBinding)

            RushHairline(vertical: true)
                .frame(height: 22)

            Button { showAppSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(width: Self.iconSide, height: Self.iconSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RushPressStyle())
            .iconHelp("Settings")
        }
        .padding(.trailing, 3)
        .rushChromeGlass(
            in: RoundedRectangle(cornerRadius: 12, style: .continuous),
            interactive: false,
            reduceTransparency: reduceTransparency
        )
        .padding(10)
    }

    private var hasAccounts: Bool { !appState.accounts.isEmpty }

    private var accountListBinding: Binding<Bool> {
        Binding(
            get: { appState.showAccountSwitcher && hasAccounts },
            set: { appState.showAccountSwitcher = $0 }
        )
    }

    private func openAccount() {
        if hasAccounts {
            appState.showAccountSwitcher.toggle()
        } else {
            appState.showLoginSheet = true
        }
    }

    @ViewBuilder
    private func accountAvatarBadge(size: CGFloat) -> some View {
        let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL
        if let avatarURL {
            ArtworkImage(url: avatarURL, cornerRadius: size / 2, targetSize: size)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
        } else {
            ZStack {
                Circle()
                    .fill(RushTheme.insetFill)
                    .frame(width: size, height: size)
                Image(systemName: appState.isSignedIn ? "person.fill" : "person.crop.circle.badge.plus")
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(appState.isSignedIn ? .white : appState.accent)
                    .accessibilityHidden(true)
            }
        }
    }

    private var activeDisplayName: String {
        if let ch = appState.activeChannel {
            return ch.name
        }
        if let acc = appState.accountInfo {
            return acc.name
        }
        return String(localized: "Sign In")
    }

    private var activeDisplaySubtitle: String {
        if let ch = appState.activeChannel {
            if let handle = ch.handle, !handle.isEmpty {
                return handle
            }
            return ch.isBrandAccount ? String(localized: "Brand Channel") : String(localized: "Personal Account")
        }
        if let acc = appState.accountInfo {
            return acc.handle ?? acc.email ?? "YouTube Music"
        }
        return "YouTube Music"
    }
}

/// Pages fade out as they scroll up behind the round buttons of the top row, so their words never
/// mix with the icons.
private struct FadesUnderTopRow: ViewModifier {
    /// The room of the row, below the safe area. Zero where there is no row.
    let height: CGFloat

    func body(content: Content) -> some View {
        if height > 0 {
            content.mask {
                GeometryReader { area in
                    VStack(spacing: 0) {
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black.opacity(0.12), location: 0.75),
                                .init(color: .black, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: area.safeAreaInsets.top + height)
                        Color.black
                    }
                    .ignoresSafeArea()
                }
            }
        } else {
            content
        }
    }
}

// MARK: - Right-Hand Side Panel

private struct SidePanelColumn: View {
    let mode: SidePanelMode
    let onClose: () -> Void
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Namespace private var sideTabNamespace

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let panelShape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let chromeTint = appState.palette.subtleGlassTint
        let selectedTint = appState.accent.opacity(0.30)

        VStack(spacing: 0) {
            // Surface::Glass inner controls — zero nested .glassEffect inside the outer glass panel
            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    ForEach(SidePanelMode.allCases) { tab in
                        let selected = mode == tab
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                appState.sidePanel = tab
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tab == .lyrics ? "quote.bubble" : "list.bullet")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(LocalizedStringKey(tab.rawValue))
                                    .font(.kres(12, weight: selected ? .semibold : .medium))
                            }
                            .foregroundStyle(selected ? .white : .white.opacity(0.70))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background {
                                if selected {
                                    Capsule()
                                        .fill(selectedTint)
                                        .overlay {
                                            Capsule().fill(Color.white.opacity(0.12))
                                        }
                                        .overlay {
                                            Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.65)
                                        }
                                        .matchedGeometryEffect(id: "sidePanelTabThumb", in: sideTabNamespace)
                                }
                            }
                            .contentShape(Capsule())
                            .fingerSized()
                        }
                        .buttonStyle(RushPressStyle())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
                }

                Spacer(minLength: 4)

                RustGlassInnerButton(kind: .subtle, shape: .circle, help: SystemDevice.isTouch ? "Close" : "Close (Esc)") {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                        .fingerSized()
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            RushHairline()
                .padding(.horizontal, 14)

            Group {
                switch mode {
                case .lyrics:
                    WordSyncedLyricsView(compact: true)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                case .queue:
                    QueuePanelView()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // On a touch screen a list draws on into the room kept for the player, below the box.
        .clipShape(panelShape.inset(by: SystemDevice.isTouch ? 0 : -2000))
        .chromeTextSize()
        .background {
            // The box lies on the page's covers on a touch screen, and a bright one hides the words.
            if SystemDevice.isTouch, !reduceTransparency {
                panelShape.fill(.black.opacity(0.55))
            }
        }
        .rushChromeGlass(
            in: panelShape,
            tint: chromeTint,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
    }
}

// MARK: - Account & Brand Channel Switcher Popover

private extension View {
    func accountList(isPresented: Binding<Bool>) -> some View {
        popover(isPresented: isPresented, arrowEdge: .top) { AccountSwitcherPopover() }
    }
}

struct AccountSwitcherPopover: View {
    @Environment(AppState.self) private var appState
    @State private var isManaging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Accounts & Channels")
                    .font(.kres(15, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                    .foregroundStyle(.white)
                Spacer()
                if appState.isSwitchingAccount {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let error = appState.authErrorMessage {
                Text(error)
                    .font(.kres(11))
                    .foregroundStyle(RushTheme.destructive)
                    .lineLimit(2)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(appState.accounts) { account in
                        let isCurrentAccount = account.id == appState.accountInfo?.id
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(account.email ?? account.handle ?? account.name)
                                    .font(.kres(11, weight: .semibold))
                                    .foregroundStyle(RushTheme.secondaryText)
                                    .lineLimit(1)
                                Spacer()
                                if isManaging {
                                    Button("Sign Out", role: .destructive) {
                                        appState.signOutGoogle(accountId: account.id)
                                    }
                                    .buttonStyle(.rush)
                                    .controlSize(.small)
                                }
                            }

                            let channels = account.channels.isEmpty
                                ? [YouTubeChannel(id: account.id, name: account.name, handle: account.handle, avatarURL: account.avatarURL, authUser: account.authUser, isBrandAccount: false, isSelected: true)]
                                : account.channels

                            VStack(spacing: 0) {
                                ForEach(Array(channels.enumerated()), id: \.element.id) { idx, channel in
                                    let isActive = isCurrentAccount && (account.activeChannelId == channel.id || (account.activeChannelId == nil && idx == 0))
                                    Button {
                                        appState.switchChannel(channel, in: account)
                                    } label: {
                                        HStack(spacing: 10) {
                                            ArtworkImage(url: channel.avatarURL ?? account.avatarURL, cornerRadius: 20, targetSize: 34)
                                                .frame(width: 34, height: 34)
                                                .clipShape(Circle())
                                                .rushHairlineBorder(Circle())

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(channel.name)
                                                    .font(.kres(13, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(1)

                                                Text(channel.handle ?? (channel.isBrandAccount ? String(localized: "Brand Channel") : String(localized: "Personal Account")))
                                                    .font(.kres(11))
                                                    .foregroundStyle(RushTheme.secondaryText)
                                                    .lineLimit(1)
                                            }

                                            Spacer()

                                            if isActive {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(appState.accent)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(RushPressStyle(pressedScale: 0.98))
                                    .accessibilityAddTraits(isActive ? .isSelected : [])
                                    .disabled(appState.isSwitchingAccount)

                                    if idx < channels.count - 1 {
                                        RushHairline()
                                            .padding(.leading, 54)
                                    }
                                }
                            }
                            .rushElevatedCard(cornerRadius: 12)
                        }
                    }
                }
            }
            .frame(maxHeight: 280)

            RushHairline()

            HStack(spacing: 8) {
                Button {
                    appState.showAccountSwitcher = false
                    appState.showLoginSheet = true
                } label: {
                    Label("Add Account", systemImage: "plus")
                }
                .buttonStyle(.rush)

                Button(isManaging ? "Done" : "Manage") { isManaging.toggle() }
                    .buttonStyle(.rush)

                Spacer()

                Button("Refresh Session", systemImage: "arrow.clockwise") { appState.refreshAccountSession() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.rushIcon)
                    .iconHelp("Refresh Session")
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(RushTheme.elevatedSurface)
    }
}

private struct SidebarNavButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let selectedSystemImage: String
    let isSelected: Bool
    let isExpanded: Bool
    let accent: Color
    let iconSide: CGFloat
    let collapsedShape: AnyShape
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            if isExpanded {
                HStack(spacing: 10) {
                    Image(systemName: isSelected ? selectedSystemImage : systemImage)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? accent : .white.opacity(isHovered ? 0.92 : 0.72))
                        .frame(width: 18)
                    Text(title)
                        .font(.kres(13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .white : .white.opacity(isHovered ? 0.95 : 0.80))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.24), accent.opacity(0.13)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.065))
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(accent.opacity(0.36), lineWidth: 0.75)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: isSelected ? selectedSystemImage : systemImage)
                    .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? accent : .white.opacity(isHovered ? 0.95 : 0.76))
                    .frame(width: iconSide, height: iconSide)
                    .background(
                        isSelected ? accent.opacity(0.22) : (isHovered ? Color.white.opacity(0.08) : Color.clear),
                        in: collapsedShape
                    )
                    .contentShape(collapsedShape)
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarPartyButton: View {
    let isSelected: Bool
    let isActive: Bool
    let guestCount: Int
    let isExpanded: Bool
    let accent: Color
    let iconSide: CGFloat
    let collapsedShape: AnyShape
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            if isExpanded {
                HStack(spacing: 10) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 24, height: 24)
                        .background(accent.opacity(isSelected || isActive ? 0.24 : 0.15), in: RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Party Mode")
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white.opacity(isSelected || isActive || isHovered ? 1.0 : 0.92))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isActive {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(accent)
                                .frame(width: 6, height: 6)
                            Text(guestCount == 0 ? "Live" : "\(guestCount)")
                                .font(.kres(10, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(accent)
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(accent.opacity(0.18), in: Capsule())
                    } else {
                        Image(systemName: "qrcode")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(isHovered ? 0.72 : 0.42))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [
                            accent.opacity(isSelected ? 0.26 : (isHovered ? 0.16 : 0.10)),
                            accent.opacity(isSelected ? 0.14 : (isHovered ? 0.08 : 0.04))
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(accent.opacity(isSelected || isActive ? 0.45 : (isHovered ? 0.30 : 0.20)), lineWidth: 0.75)
                )
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected || isActive ? accent : .white.opacity(isHovered ? 0.95 : 0.80))
                        .frame(width: iconSide, height: iconSide)
                        .background(
                            isSelected ? accent.opacity(0.22) : (isHovered ? Color.white.opacity(0.08) : Color.clear),
                            in: collapsedShape
                        )
                        .contentShape(collapsedShape)
                    if isActive {
                        Circle()
                            .fill(accent)
                            .frame(width: 7, height: 7)
                            .offset(x: -5, y: 5)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .help(isActive ? "Party Mode (Live)" : "Party Mode")
        .accessibilityLabel(isActive ? "Party Mode, Live" : "Party Mode")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarPlaylistRow: View {
    let title: String
    let isSelected: Bool
    let isPinned: Bool
    let accent: Color
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? accent : .white.opacity(isHovered ? 0.82 : 0.56))
                    .frame(width: 18)
                Text(title)
                    .font(.kres(13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .white : .white.opacity(isHovered ? 0.94 : 0.80))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.white.opacity(0.11) : (isHovered ? Color.white.opacity(0.06) : Color.clear),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
