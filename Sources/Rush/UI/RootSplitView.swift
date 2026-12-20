import RushCore
import SwiftUI

struct RootSplitView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @AppStorage("kres.sidebar.playlistsExpanded") private var isPlaylistsExpanded: Bool = true
    @State private var isCompactWidth: Bool = false
    @State private var isSidebarExpanded: Bool = true
    @State private var userToggledSidebar: Bool = false
    @Namespace private var playerNamespace

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var state = appState
        let showExpanded = userToggledSidebar ? isSidebarExpanded : !isCompactWidth
        let sidebarWidth: CGFloat = showExpanded ? RushTheme.sidebarWidth : 60

        ZStack {
            if !appState.isNowPlayingExpanded {
                SongReactiveTranslucentBackdrop()
                    .ignoresSafeArea()
            }

            HStack(spacing: 0) {
                if !appState.isNowPlayingExpanded {
                    collapsibleSidebar(isExpanded: showExpanded)
                        .frame(width: sidebarWidth)
                        .background(Color.black.opacity(reduceTransparency ? 0.55 : 0.22))
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(RushTheme.hairline)
                                .frame(width: 0.5)
                        }
                        .animation(RustGlassTuning.smooth(reduceMotion: reduceMotion), value: showExpanded)
                }

                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if !appState.isNowPlayingExpanded {
                            FloatingGlassPlayerBar(namespace: playerNamespace)
                                .zIndex(15)
                                .transition(.opacity)
                        }
                    }
            }
            .toolbar(appState.isNowPlayingExpanded ? .hidden : .visible, for: .windowToolbar)
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button {
                        withAnimation(RustGlassTuning.smooth(reduceMotion: reduceMotion)) {
                            userToggledSidebar = true
                            isSidebarExpanded = !showExpanded
                        }
                        RushHaptics.alignment()
                    } label: {
                        Image(systemName: "sidebar.left")
                    }
                    .help(showExpanded ? "Collapse Sidebar" : "Expand Sidebar")

                    Button {
                        appState.goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(!appState.canGoBack)
                    .help("Back (Cmd+[)")

                    Button {
                        appState.goForward()
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(!appState.canGoForward)
                    .help("Forward (Cmd+])")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        appState.showAccountSwitcher.toggle()
                    } label: {
                        toolbarAvatarView
                    }
                    .help("Accounts & Channels")
                    .popover(isPresented: $state.showAccountSwitcher) {
                        AccountSwitcherPopover()
                            .environment(appState)
                    }
                }
            }

            if appState.isNowPlayingExpanded {
                ImmersiveNowPlayingView(namespace: playerNamespace)
                    .zIndex(20)
                    .transition(.opacity)
            }
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width < 780
        } action: { oldCollapsed, newCollapsed in
            isCompactWidth = newCollapsed
            if oldCollapsed != newCollapsed {
                userToggledSidebar = false
                isSidebarExpanded = !newCollapsed
            }
        }
        .spacebarPlayPause {
            appState.engine.togglePlayPause()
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
        .sheet(isPresented: $state.showTrackInfoSheet) {
            if let track = appState.trackInfoTarget ?? appState.engine.currentTrack {
                TrackInfoSheet(track: track)
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                    .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
            }
        }
        .onKeyPress(.escape) {
            if appState.showAccountSwitcher {
                appState.showAccountSwitcher = false
                return .handled
            }
            if appState.isNowPlayingExpanded {
                withAnimation(RushMotion.momentum(reduceMotion: reduceMotion)) {
                    appState.isNowPlayingExpanded = false
                }
                return .handled
            }
            if appState.sidePanel != nil {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                    appState.sidePanel = nil
                }
                return .handled
            }
            return .ignored
        }
    }

    private var detailContent: some View {
        ZStack(alignment: .trailing) {
            Color.clear
                .ignoresSafeArea()

            destinationContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .trackpadSwipeNavigate(
                    canGoBack: appState.canGoBack && !appState.isNowPlayingExpanded,
                    canGoForward: appState.canGoForward && !appState.isNowPlayingExpanded,
                    reduceMotion: reduceMotion,
                    onBack: { appState.goBack() },
                    onForward: { appState.goForward() }
                )

            if !appState.isNowPlayingExpanded, let panel = appState.sidePanel {
                SidePanelColumn(mode: panel) {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        appState.sidePanel = nil
                    }
                }
                .frame(maxWidth: RushTheme.sidePanelWidth + 20)
                .zIndex(10)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    @ViewBuilder
    private func collapsibleSidebar(isExpanded: Bool) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 16 : 6) {
                    sidebarSection(title: "Discover", isExpanded: isExpanded) {
                        sidebarNavButton(title: "Home", systemImage: "house", destination: .home, isExpanded: isExpanded)
                        sidebarNavButton(title: "Explore", systemImage: "safari", destination: .explore, isExpanded: isExpanded)
                        sidebarNavButton(title: "Search", systemImage: "magnifyingglass", destination: .search, isExpanded: isExpanded)
                    }

                    if !isExpanded {
                        Rectangle()
                            .fill(RushTheme.hairline)
                            .frame(width: 28, height: 0.5)
                            .padding(.vertical, 4)
                    }

                    sidebarSection(title: "Library", isExpanded: isExpanded) {
                        sidebarNavButton(title: "Library", systemImage: "square.stack", destination: .library, isExpanded: isExpanded)
                        sidebarNavButton(title: "Liked Music", systemImage: "heart.fill", destination: .likedMusic, isExpanded: isExpanded)
                        sidebarNavButton(title: "Downloads", systemImage: "arrow.down.circle", destination: .downloads, isExpanded: isExpanded)
                        sidebarNavButton(title: "Local Library", systemImage: "folder", destination: .localLibrary, isExpanded: isExpanded)
                        sidebarNavButton(title: "Replay", systemImage: "chart.bar", destination: .replay, isExpanded: isExpanded)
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
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(RushTheme.secondaryText)
                                    if !appState.userPlaylists.isEmpty {
                                        Text("\(appState.userPlaylists.count)")
                                            .font(.system(size: 10, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.white.opacity(0.08), in: Capsule())
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(isPlaylistsExpanded ? 0 : -90))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(isPlaylistsExpanded ? "Collapse Playlists" : "Expand Playlists")

                            if isPlaylistsExpanded {
                                if appState.userPlaylists.isEmpty {
                                    Label(appState.isSignedIn ? "No playlists yet" : "Sign in to sync", systemImage: "music.note.list")
                                        .font(.system(size: 12))
                                        .foregroundStyle(RushTheme.secondaryText)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                } else {
                                    LazyVStack(alignment: .leading, spacing: 2) {
                                        ForEach(appState.orderedSidebarPlaylists) { playlist in
                                            let pinned = appState.isPlaylistPinned(playlist.id)
                                            let selected = appState.selectedDestination == .playlist(playlist)
                                            Button {
                                                appState.navigate(to: .playlist(playlist))
                                            } label: {
                                                HStack(spacing: 8) {
                                                    Image(systemName: "music.note.list")
                                                        .font(.system(size: 12, weight: .medium))
                                                        .foregroundStyle(selected ? appState.palette.accent : RushTheme.secondaryText)
                                                        .frame(width: 18)
                                                    Text(playlist.title)
                                                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                                                        .foregroundStyle(selected ? .white : .white.opacity(0.84))
                                                        .lineLimit(1)
                                                    Spacer(minLength: 4)
                                                    if pinned {
                                                        Image(systemName: "pin.fill")
                                                            .font(.system(size: 9, weight: .semibold))
                                                            .foregroundStyle(appState.palette.accent)
                                                    }
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(selected ? Color.white.opacity(0.11) : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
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
                .padding(.horizontal, isExpanded ? 10 : 8)
                .padding(.vertical, 12)
            }

            Rectangle()
                .fill(RushTheme.hairline)
                .frame(height: 0.5)

            if isExpanded {
                sidebarAccountChrome
            } else {
                compactSidebarFooter
            }
        }
    }

    @ViewBuilder
    private func sidebarSection<Content: View>(title: String, isExpanded: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 2 : 4) {
            if isExpanded {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(RushTheme.secondaryText)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 2)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: isExpanded ? .leading : .center)
    }

    @ViewBuilder
    private func sidebarNavButton(
        title: String,
        systemImage: String,
        destination: SidebarDestination,
        isExpanded: Bool
    ) -> some View {
        let isSelected = appState.selectedDestination == destination
        Button {
            appState.navigate(to: destination)
        } label: {
            if isExpanded {
                HStack(spacing: 10) {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? appState.palette.accent : .white.opacity(0.76))
                        .frame(width: 18)
                    Text(title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.86))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    isSelected ? appState.palette.accent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? appState.palette.accent : .white.opacity(0.78))
                    .frame(width: 38, height: 38)
                    .background(
                        isSelected ? appState.palette.accent.opacity(0.20) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private var compactSidebarFooter: some View {
        VStack(spacing: 8) {
            Button {
                if appState.isSignedIn {
                    appState.showAccountSwitcher.toggle()
                } else {
                    appState.showLoginSheet = true
                }
            } label: {
                accountAvatarBadge(size: 28)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .buttonStyle(RushPressStyle())
            .help(activeDisplayName)

            Button {
                openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 38, height: 38)
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(RushPressStyle())
            .help("Settings (Cmd+,)")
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
                isLoading: appState.isLoadingHome,
                isHome: true,
                onRefresh: { Task { await appState.loadHome(force: true) } }
            )
        case .explore:
            HomeAndExploreView(
                title: "Explore",
                sections: appState.exploreSections,
                isLoading: appState.isLoadingExplore,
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

    private var sidebarAccountChrome: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    if appState.isSignedIn {
                        appState.showAccountSwitcher.toggle()
                    } else {
                        appState.showLoginSheet = true
                    }
                } label: {
                    HStack(spacing: 9) {
                        accountAvatarBadge(size: 26)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(activeDisplayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Text(activeDisplaySubtitle)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        Image(systemName: appState.isSignedIn ? "chevron.up.chevron.down" : "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                    interactive: true,
                    reduceTransparency: reduceTransparency
                )

                Button {
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(RushPressStyle())
                .rushChromeGlass(
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                    interactive: true,
                    reduceTransparency: reduceTransparency
                )
                .help("Settings (Cmd+,)")
            }
            .padding(10)
        }
    }

    @ViewBuilder
    private var toolbarAvatarView: some View {
        let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL
        if let avatarURL {
            ArtworkImage(url: avatarURL, cornerRadius: 11, targetSize: 22)
                .frame(width: 22, height: 22)
                .clipShape(Circle())
                .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
        } else {
            Image(systemName: appState.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle")
                .font(.system(size: 15))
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
                    .foregroundStyle(appState.isSignedIn ? .white : RushTheme.playingAccent)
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
        return "Sign In"
    }

    private var activeDisplaySubtitle: String {
        if let ch = appState.activeChannel {
            if let handle = ch.handle, !handle.isEmpty {
                return handle
            }
            return ch.isBrandAccount ? "Brand Channel" : "Personal Account"
        }
        if let acc = appState.accountInfo {
            return acc.handle ?? acc.email ?? "YouTube Music"
        }
        return "YouTube Music"
    }
}

// MARK: - Right-Hand Side Panel (BitChord-1.8 DesktopSidePanelColumn)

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
        let panelShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let chromeTint = appState.palette.subtleGlassTint
        let selectedTint = appState.palette.accent.opacity(0.30)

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
                                Text(tab.rawValue)
                                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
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
                        }
                        .buttonStyle(RushPressStyle())
                    }
                }
                .padding(3)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
                }

                Spacer(minLength: 4)

                RustGlassInnerButton(kind: .subtle, shape: .circle, help: "Close Panel") {
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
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
        .rushChromeGlass(
            in: panelShape,
            tint: chromeTint,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .padding(.trailing, 16)
        .padding(.bottom, 16)
        .padding(.top, 4)
    }
}

// MARK: - Account & Brand Channel Switcher Popover

struct AccountSwitcherPopover: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings
    @State private var isManaging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(appState.accounts.isEmpty ? "Account" : "Accounts & Channels")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                if appState.isSwitchingAccount {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let error = appState.authErrorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(RushTheme.destructive)
                    .lineLimit(2)
            }

            if appState.accounts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sign in to your Google account to sync Liked Music, playlists, and brand channels.")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)

                    Button("Sign In with Google") {
                        appState.showAccountSwitcher = false
                        appState.showLoginSheet = true
                    }
                    .buttonStyle(.glassProminent)
                    .tint(RushTheme.playingAccent)
                }
                .padding(12)
                .rushElevatedCard(cornerRadius: 12)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(appState.accounts) { account in
                            let isCurrentAccount = account.id == appState.accountInfo?.id
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(account.email ?? account.handle ?? account.name)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(RushTheme.secondaryText)
                                        .lineLimit(1)
                                    Spacer()
                                    if isManaging {
                                        Button("Sign Out", role: .destructive) {
                                            appState.signOutGoogle(accountId: account.id)
                                        }
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(RushTheme.destructive)
                                        .buttonStyle(.plain)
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
                                                ArtworkImage(url: channel.avatarURL ?? account.avatarURL, cornerRadius: 17, targetSize: 34)
                                                    .frame(width: 34, height: 34)
                                                    .clipShape(Circle())
                                                    .rushHairlineBorder(Circle())

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(channel.name)
                                                        .font(.system(size: 13, weight: .semibold))
                                                        .foregroundStyle(.white)
                                                        .lineLimit(1)

                                                    Text(channel.handle ?? (channel.isBrandAccount ? "Brand Account" : "Personal Channel"))
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(RushTheme.secondaryText)
                                                        .lineLimit(1)
                                                }

                                                Spacer()

                                                if isActive {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.system(size: 15))
                                                        .foregroundStyle(RushTheme.playingAccent)
                                                }
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 8)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(RushPressStyle(pressedScale: 0.98))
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
            }

            RushHairline()

            HStack(spacing: 8) {
                Button {
                    appState.showAccountSwitcher = false
                    appState.showLoginSheet = true
                } label: {
                    Label("Add Account", systemImage: "plus")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.glass)

                if !appState.accounts.isEmpty {
                    Button {
                        isManaging.toggle()
                    } label: {
                        Text(isManaging ? "Done" : "Manage")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.glass)

                    Button {
                        appState.refreshAccountSession()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.glass)
                    .help("Refresh Session")
                }

                Spacer()

                Button {
                    appState.showAccountSwitcher = false
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.glass)
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(RushTheme.elevatedSurface)
    }
}
