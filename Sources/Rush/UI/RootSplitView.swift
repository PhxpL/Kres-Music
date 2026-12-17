import RushCore
import SwiftUI

struct RootSplitView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @AppStorage("kres.sidebar.playlistsExpanded") private var isPlaylistsExpanded: Bool = true
    @Namespace private var playerNamespace

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        @Bindable var state = appState

        let selectionBinding = Binding<SidebarDestination?>(
            get: { appState.selectedDestination },
            set: { newValue in
                guard let newValue else { return }
                appState.navigate(to: newValue)
            }
        )

        ZStack {
            SongReactiveTranslucentBackdrop()
                .ignoresSafeArea()

            NavigationSplitView {
                List(selection: selectionBinding) {
                    Section("Discover") {
                        Label("Home", systemImage: "house")
                            .tag(SidebarDestination.home)
                        Label("Explore", systemImage: "safari")
                            .tag(SidebarDestination.explore)
                        Label("Search", systemImage: "magnifyingglass")
                            .tag(SidebarDestination.search)
                    }

                    Section("Library") {
                        Label("Library", systemImage: "square.stack")
                            .tag(SidebarDestination.library)
                        Label("Liked Music", systemImage: "heart.fill")
                            .tag(SidebarDestination.likedMusic)
                    }

                    Section {
                        if isPlaylistsExpanded {
                            if appState.userPlaylists.isEmpty {
                                Label(appState.isSignedIn ? "No playlists yet" : "Sign in to sync", systemImage: "music.note.list")
                                    .foregroundStyle(RushTheme.secondaryText)
                            } else {
                                ForEach(appState.orderedSidebarPlaylists) { playlist in
                                    let pinned = appState.isPlaylistPinned(playlist.id)
                                    HStack(spacing: 6) {
                                        Label(playlist.title, systemImage: "music.note.list")
                                            .lineLimit(1)
                                        if pinned {
                                            Spacer(minLength: 4)
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundStyle(appState.palette.accent)
                                        }
                                    }
                                    .tag(SidebarDestination.playlist(playlist))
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
                    } header: {
                        Button {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                isPlaylistsExpanded.toggle()
                            }
                            RushHaptics.alignment()
                        } label: {
                            HStack(spacing: 6) {
                                Text("Playlists")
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
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(isPlaylistsExpanded ? "Collapse Playlists" : "Expand Playlists")
                    }
                }
                .scrollContentBackground(.hidden)
                .navigationSplitViewColumnWidth(min: 204, ideal: RushTheme.sidebarWidth, max: 276)
                .safeAreaInset(edge: .bottom) {
                    sidebarAccountChrome
                }
            } detail: {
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

                    if let panel = appState.sidePanel {
                        SidePanelColumn(mode: panel) {
                            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                appState.sidePanel = nil
                            }
                        }
                        .frame(width: RushTheme.sidePanelWidth + 20)
                        .zIndex(10)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if !appState.isNowPlayingExpanded {
                        FloatingGlassPlayerBar(namespace: playerNamespace)
                            .zIndex(15)
                            .transition(.opacity)
                    }
                }
                .toolbar(appState.isNowPlayingExpanded ? .hidden : .visible, for: .windowToolbar)
                .toolbar {
                    ToolbarItemGroup(placement: .navigation) {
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
            }

            if appState.isNowPlayingExpanded {
                ImmersiveNowPlayingView(namespace: playerNamespace)
                    .zIndex(20)
                    .transition(.opacity)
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
        }
        .sheet(isPresented: $state.showTrackInfoSheet) {
            if let track = appState.trackInfoTarget ?? appState.engine.currentTrack {
                TrackInfoSheet(track: track)
                    .environment(appState)
                    .environment(\.rustGlassTintLevel, appState.glassTintLevel)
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
                isLoading: appState.isLoadingPlaylist,
                isAlbum: false
            )
        case .playlist(let summary):
            PlaylistDetailView(
                detail: appState.activePlaylistDetail,
                isLoading: appState.isLoadingPlaylist,
                isAlbum: summary.isAlbum
            )
            .onAppear {
                if appState.activePlaylistDetail?.id != summary.browseId {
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
                if appState.activePlaylistDetail?.id != summary.browseId {
                    appState.openPlaylist(summary)
                }
            }
        case .artist(let summary):
            ArtistDetailView(
                data: appState.activeArtistData,
                isLoading: appState.isLoadingArtist
            )
            .onAppear {
                if appState.activeArtistData?.summary.browseId != summary.browseId {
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
        let selectedTint = appState.palette.accent.opacity(0.32)

        ZStack {
            // Subtle song-color aura behind the floating glass drawer so Liquid Glass refracts song hues
            if !reduceTransparency {
                panelShape
                    .fill(appState.palette.accent.opacity(0.08))
                    .blur(radius: 24)
                    .padding(6)
            }

            VStack(spacing: 0) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        // Unified Liquid Glass Segmented Switcher (Lyrics | Queue)
                        HStack(spacing: 4) {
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
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(RushPressStyle())
                                .background {
                                    if selected {
                                        Color.clear
                                            .rushChromeGlass(in: Capsule(), tint: selectedTint, reduceTransparency: reduceTransparency)
                                            .glassEffectID("sidePanelTabThumb", in: sideTabNamespace)
                                    }
                                }
                            }
                        }
                        .padding(3)
                        .rushChromeGlass(in: Capsule(), tint: chromeTint, reduceTransparency: reduceTransparency)

                        Spacer()

                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(RushPressStyle())
                        .rushChromeGlass(in: Circle(), tint: chromeTint, interactive: true, reduceTransparency: reduceTransparency)
                        .help("Close Panel")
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
            .rushChromeGlass(
                in: panelShape,
                tint: chromeTint,
                reduceTransparency: reduceTransparency
            )
            .shadow(color: .black.opacity(0.36), radius: 18, y: 8)
        }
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
