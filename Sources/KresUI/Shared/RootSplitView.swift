import RushCore
import SwiftUI

struct RootSplitView: View {
    @Environment(AppState.self) var appState
    @Environment(\.showAppSettings) var showAppSettings
    @Environment(\.layoutDirection) var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @AppStorage("kres.sidebar.playlistsExpanded") var isPlaylistsExpanded: Bool = true
    @State private var isCompactWidth: Bool = false
    let playerBarPlace: PlayerBarPlace = SystemDevice.isTouch ? .bottom : .top
    @State private var isSidebarExpanded: Bool = true
    @State private var userToggledSidebar: Bool = false
    /// The height of an iPad window's own buttons. None while the app fills the screen.
    @State var windowButtonsHeight: CGFloat = 0
    @State private var playerBarHeight: CGFloat = 78
    @State private var playerBarSink: CGFloat = 0
    @State private var rootHeight: CGFloat = 0
    @State private var rootWidth: CGFloat = 0
    /// How far up from the safe area the player reaches, which is what the page makes room for.
    var playerBarReach: CGFloat { playerBarHeight - playerBarSink }
    @Namespace private var playerNamespace
    /// The full-screen player has finished sliding up, so nothing of the page shows.
    @State private var isPlayerSettled = false
    /// The full-screen player is being dragged down, which shows the page behind it.
    @State private var isPlayerPulledDown = false
    @AppStorage(FirstLaunchTermsSheet.storageKey) private var acceptedTermsVersion = 0
    @AppStorage(WelcomeOverlay.storageKey) private var hasSeenWelcome = false

    var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    /// A message stays above the player at the bottom, or the row of buttons of the full-screen player.
    private var noticeGap: CGFloat {
        if appState.isNowPlayingExpanded { return SystemDevice.isTouch ? 72 : 88 }
        return playerBarPlace == .bottom ? FloatingGlassPlayerBar.room(barHeight: playerBarReach) : 24
    }

    /// An icon of the sidebar: big enough for a finger, and as it was for a pointer.
    static var iconSide: CGFloat { SystemDevice.isTouch ? TouchDesign.fingerSize : 38 }

    /// The full-screen player and karaoke use every part of the window.
    private var coversWholeWindow: Bool { appState.isNowPlayingExpanded || appState.isKaraokeActive }

    /// The page stays in place under the full-screen player, so it is there the moment that moves.
    var isPageHidden: Bool { appState.isNowPlayingExpanded && isPlayerSettled && !isPlayerPulledDown }

    /// On a touch screen the open sidebar slides over the page. A phone has no room beside it.
    private var sidebarCoversPage: Bool { playerBarPlace == .bottom }

    func closeSidebarOverPage() {
        guard sidebarCoversPage else { return }
        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) { isSidebarExpanded = false }
    }

    func setSidebar(expanded: Bool) {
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
        let effectiveMode = appState.effectiveWindowMaterialMode(reduceTransparency: reduceTransparency)
        let chromeVeilOpacity = WindowMaterialMode.darkVeilOpacity(for: appState.backdropTransparency)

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
                            chromeBackdrop(
                                mode: effectiveMode,
                                veilOpacity: chromeVeilOpacity,
                                showsSongTint: appState.followsSongColor,
                                palette: appState.palette
                            )
                            .ignoresSafeArea(edges: .top)
                        }
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(RushTheme.hairline)
                                .frame(width: 0.5)
                                .ignoresSafeArea(edges: .top)
                        }
                        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: showExpanded)
                        .zIndex(1)
                }

                if playerBarPlace == .top {
                    // Keep the glass player bar in its own non-overlapping header band above the
                    // ScrollView on macOS so Liquid Glass never re-samples moving album artwork
                    // under the full-width bar during scrolling.
                    VStack(spacing: 0) {
                        FloatingGlassPlayerBar(namespace: playerNamespace, barHeight: $playerBarHeight)
                            .frame(height: FloatingGlassPlayerBar.room(barHeight: playerBarReach))
                            .background {
                                chromeBackdrop(
                                    mode: effectiveMode,
                                    veilOpacity: chromeVeilOpacity,
                                    showsSongTint: appState.followsSongColor,
                                    palette: appState.palette,
                                    opaqueWhenSolid: true,
                                    clearWhenFullWindow: true
                                )
                                .ignoresSafeArea(edges: .top)
                            }
                            .overlay(alignment: .bottom) {
                                if effectiveMode != .fullWindow {
                                    Rectangle()
                                        .fill(RushTheme.hairline)
                                        .frame(height: 0.5)
                                }
                            }
                            .zIndex(2)

                        detailContent
                            .accessibilityHidden(isPageCovered)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background {
                                if effectiveMode != .fullWindow {
                                    OpaqueContentBackdrop(
                                        palette: appState.palette,
                                        showsSongTint: appState.followsSongColor,
                                        reduceMotion: reduceMotion
                                    )
                                }
                            }
                            .clipped()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    detailContent
                        // The open sidebar covers the page on a touch screen: VoiceOver stays in the menu.
                        .accessibilityHidden(isPageCovered)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        // The room for the bar stays when the bar is small, so the page never jumps.
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            Color.clear
                                .frame(height: FloatingGlassPlayerBar.room(barHeight: playerBarReach))
                                .allowsHitTesting(false)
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

            DataSaverBannerView(reduceMotion: reduceMotion) {
                appState.requestedSettingsPage = .general
                showAppSettings()
            }
            .chromeTextSize()
            .padding(.horizontal, SystemDevice.isTouch ? 16 : 24)
            .padding(.bottom, noticeGap + (appState.actionNotice == nil ? 0 : 48))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .zIndex(41)

            ActionNoticeView(reduceMotion: reduceMotion)
                .chromeTextSize()
                // Clear of the small player in the corner.
                .padding(.horizontal, SystemDevice.isTouch ? 76 : 24)
                .padding(.bottom, noticeGap)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .zIndex(40)

            if acceptedTermsVersion >= FirstLaunchTermsSheet.currentVersion && !hasSeenWelcome {
                WelcomeOverlay {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        hasSeenWelcome = true
                    }
                }
                .zIndex(50)
            }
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
        .environment(\.rushDataSaver, appState.isDataSaverActive)
        .environment(\.rushBatterySaver, appState.isBatterySaverActive)
        }
        .sheet(isPresented: $state.showSpotifyLoginSheet) {
            SpotifyLoginSheet()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .environment(\.rushDataSaver, appState.isDataSaverActive)
                .environment(\.rushBatterySaver, appState.isBatterySaverActive)
        }
        .sheet(isPresented: $state.showAudioLabsSheet) {
            AudioLabsSheet()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        .environment(\.rushDataSaver, appState.isDataSaverActive)
        .environment(\.rushBatterySaver, appState.isBatterySaverActive)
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
        .environment(\.rushDataSaver, appState.isDataSaverActive)
        .environment(\.rushBatterySaver, appState.isBatterySaverActive)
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
        .environment(\.rushDataSaver, appState.isDataSaverActive)
        .environment(\.rushBatterySaver, appState.isBatterySaverActive)
        }
        .sheet(isPresented: Binding(
            get: { appState.setupFlow.isPresented && acceptedTermsVersion >= FirstLaunchTermsSheet.currentVersion },
            set: { if !$0 { appState.setupFlow.suspend() } }
        )) {
            SetupAssistantSheet(store: appState.setupFlow)
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        .environment(\.rushDataSaver, appState.isDataSaverActive)
        .environment(\.rushBatterySaver, appState.isBatterySaverActive)
        }
        .onAppear {
            if acceptedTermsVersion >= FirstLaunchTermsSheet.currentVersion {
                appState.setupFlow.resumeIfNeeded()
            }
        }
        // After the sheets, so their sliders follow the song's colour too.
        .tint(appState.accent)
        .onKeyPress(.escape) {
            handleEscapeKey() ? .handled : .ignored
        }
    }

    @ViewBuilder
    private func chromeBackdrop(
        mode: WindowMaterialMode,
        veilOpacity: Double,
        showsSongTint: Bool,
        palette: ArtworkPalette,
        opaqueWhenSolid: Bool = true,
        clearWhenFullWindow: Bool = false
    ) -> some View {
        switch mode {
        case .solid:
            if opaqueWhenSolid {
                ZStack {
                    RushTheme.baseBackground
                    if showsSongTint {
                        palette.subtleGlassTint.opacity(0.10)
                    }
                }
            }
        case .chromeGlass:
            ZStack {
                ChromeGlassBlurView(material: .hudWindow)
                Color.black.opacity(veilOpacity)
                if showsSongTint {
                    palette.subtleGlassTint.opacity(0.18)
                }
            }
        case .fullWindow:
            if !clearWhenFullWindow {
                ZStack {
                    Color.black.opacity(0.24)
                    if showsSongTint {
                        palette.subtleGlassTint.opacity(0.18)
                    }
                }
            }
        }
    }

    private func handleEscapeKey() -> Bool {
        if acceptedTermsVersion >= FirstLaunchTermsSheet.currentVersion && !hasSeenWelcome {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                hasSeenWelcome = true
            }
            return true
        }
        if appState.isCoverLyricsFullScreen {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.exitCoverLyricsFullScreen()
            }
            return true
        }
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

    @ViewBuilder
    var destinationContent: some View {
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
        case .mediaServer:
            SubsonicLibraryView()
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
}

/// Pages fade out as they scroll up behind the player bar, so their text never shows through it.
/// Fading the page itself, not covering it, keeps the window's song colours behind.
struct FadesUnderPlayerBar: ViewModifier {
    let place: PlayerBarPlace
    let barHeight: CGFloat
    let reduceMotion: Bool
    @Environment(AppState.self) private var appState

    @ViewBuilder
    func body(content: Content) -> some View {
        if SystemDevice.isTouch {
            content.mask {
                GeometryReader { area in
                    let isSmall = appState.isPlayerBarSmall
                    let room = FloatingGlassPlayerBar.room(barHeight: barHeight)
                    let top = area.safeAreaInsets.top
                    VStack(spacing: 0) {
                        fade(from: .top, to: .bottom, halfAt: 0.80)
                            .frame(height: max(0, place == .top && isSmall ? top - room + 44 : top))
                        Color.black
                        if place == .bottom {
                            fade(from: .bottom, to: .top, halfAt: 0.88)
                                .frame(height: isSmall ? 0 : area.safeAreaInsets.bottom + 24)
                        }
                    }
                    .ignoresSafeArea()
                    .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
                }
            }
        } else {
            // On macOS, the player bar now lives in its own header band above the ScrollView,
            // so no fade mask or scroll-edge blur pass is needed over scrolling content.
            content
        }
    }

    private func fade(from edge: UnitPoint, to page: UnitPoint, halfAt half: Double) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0), location: 0.15),
                .init(color: .black.opacity(0.10), location: half - 0.30),
                .init(color: .black.opacity(0.45), location: half),
                .init(color: .black, location: 1)
            ],
            startPoint: edge,
            endPoint: page
        )
    }
}
