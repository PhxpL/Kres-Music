import RushCore
import SwiftUI

extension RootSplitView {
    func touchMenu(isOpen: Bool) -> some View {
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
                toggle: { setSidebar(expanded: !isOpen) },
                icons: {
                    VStack(spacing: 4) {
                        ForEach(TouchMenuPages.folded, id: \.self) { page in
                            if page == .explore {
                                sidebarNavButton(
                                    title: "Explore",
                                    systemImage: "safari",
                                    destination: page,
                                    isExpanded: false
                                )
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
            )

            touchCornerButtons
        }
    }

    private var touchCornerButtons: some View {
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
                let offsetX = -(FoldingMenu<EmptyView>.width + TouchMenuPages.buttonSpacing)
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
                .offset(x: isTuckedAway && !reduceMotion ? offsetX : 0)
                .opacity(isTuckedAway ? 0 : 1)
                .allowsHitTesting(!isTuckedAway)
                .accessibilityHidden(isTuckedAway)
            }
        }
        .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
        .padding(.leading, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(RushTheme.hairline)
            .frame(width: 28, height: 0.5)
            .padding(.vertical, 4)
    }

    @ViewBuilder
    func collapsibleSidebar(isExpanded: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                KresBrandLogo(size: isExpanded ? 18 : 20, variant: .auto)
                    .opacity(0.90)
                if isExpanded {
                    Text(verbatim: "KresMusic")
                        .font(.kres(13.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.90))
                        .tracking(-0.2)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, isExpanded ? 20 : 8)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityHidden(true)

            ScrollView(showsIndicators: false) {
                VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 18 : 6) {
                    sidebarSection(title: "Discover", isExpanded: isExpanded) {
                        sidebarNavButton(title: "Home", systemImage: "house", destination: .home, isExpanded: isExpanded)
                        sidebarNavButton(
                            title: "Explore",
                            systemImage: "safari",
                            destination: .explore,
                            isExpanded: isExpanded
                        )
                        sidebarNavButton(
                            title: "Search",
                            systemImage: "magnifyingglass",
                            destination: .search,
                            isExpanded: isExpanded
                        )
                    }

                    if AppFeature.party.isAvailable() {
                        if !isExpanded { menuDivider }
                        sidebarSection(title: "Social", isExpanded: isExpanded) {
                            partyNavButton(isExpanded: isExpanded)
                        }
                    }

                    if !isExpanded { menuDivider }

                    sidebarSection(title: "Library", isExpanded: isExpanded) {
                        ForEach(SidebarDestination.libraryPages(), id: \.self) { page in
                            libraryNavButton(page, isExpanded: isExpanded)
                        }
                        if appState.subsonicConfig != nil {
                            sidebarNavButton(
                                title: "Media Server",
                                systemImage: "server.rack",
                                destination: .mediaServer,
                                isExpanded: isExpanded
                            )
                        }
                    }

                    if isExpanded {
                        sidebarPlaylistsSection
                    }
                }
                .padding(.horizontal, isExpanded ? 12 : 8)
                .padding(.vertical, 14)
            }

            sidebarFooter(isExpanded: isExpanded)
        }
    }

    private var sidebarPlaylistsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                    isPlaylistsExpanded.toggle()
                }
                RushHaptics.alignment()
            } label: {
                HStack(spacing: 6) {
                    Text("Playlists")
                        .font(.kres(11.5, weight: .semibold))
                        .foregroundStyle(RushTheme.tertiaryText)
                    if !appState.userPlaylists.isEmpty {
                        Text("\(appState.userPlaylists.count)")
                            .font(.kres(10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.09), in: Capsule())
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(RushTheme.tertiaryText)
                        .rotationEffect(.degrees(isPlaylistsExpanded ? 0 : -90))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .iconHelp(isPlaylistsExpanded ? "Collapse Playlists" : "Expand Playlists")

            if isPlaylistsExpanded {
                sidebarPlaylistList
            }
        }
    }

    @ViewBuilder
    private var sidebarPlaylistList: some View {
        if appState.userPlaylists.isEmpty {
            Label(appState.isSignedIn ? "No playlists yet" : "Sign in to sync", systemImage: "music.note.list")
                .font(.kres(12))
                .foregroundStyle(RushTheme.tertiaryText)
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

    private func sidebarFooter(isExpanded: Bool) -> some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(RushTheme.hairline)
                .frame(height: 0.5)

            if isExpanded {
                if let update = appState.availableUpdate { updateNotice(update) }
                sidebarAccountChrome
            } else {
                compactSidebarFooter
            }
        }
    }

    @ViewBuilder
    private func sidebarSection<Content: View>(
        title: LocalizedStringKey,
        isExpanded: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: isExpanded ? .leading : .center, spacing: isExpanded ? 3 : 4) {
            if isExpanded {
                Text(title)
                    .font(.kres(11.5, weight: .semibold))
                    .foregroundStyle(RushTheme.tertiaryText)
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
        case .library: sidebarNavButton(title: "Library", systemImage: "square.stack", destination: page, isExpanded: isExpanded)
        case .likedMusic: sidebarNavButton(title: "Liked Music", systemImage: "heart.fill", destination: page, isExpanded: isExpanded)
        case .downloads: sidebarNavButton(title: "Downloads", systemImage: "arrow.down.circle", destination: page, isExpanded: isExpanded)
        case .localLibrary: sidebarNavButton(title: "Local Library", systemImage: "folder", destination: page, isExpanded: isExpanded)
        case .mediaServer:
            if appState.subsonicConfig != nil {
                sidebarNavButton(title: "Media Server", systemImage: "server.rack", destination: page, isExpanded: isExpanded)
            }
        case .replay: sidebarNavButton(title: "Replay", systemImage: "chart.bar", destination: page, isExpanded: isExpanded)
        default: EmptyView()
        }
    }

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

    private var collapsedIconShape: AnyShape {
        SystemDevice.isTouch ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    var compactSidebarFooter: some View {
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

    var body: some View {
        Button(action: action) {
            if isExpanded {
                HStack(spacing: 10) {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? accent : .white.opacity(0.76))
                        .frame(width: 18)
                    Text(title)
                        .font(.kres(13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.86))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    isSelected ? accent.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? accent : .white.opacity(0.78))
                    .frame(width: iconSide, height: iconSide)
                    .background(isSelected ? accent.opacity(0.20) : Color.clear, in: collapsedShape)
                    .contentShape(collapsedShape)
            }
        }
        .buttonStyle(.plain)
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

    var body: some View {
        Button(action: action) {
            if isExpanded {
                HStack(spacing: 10) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected || isActive ? accent : .white.opacity(0.76))
                        .frame(width: 18)
                    Text("Party Mode")
                        .font(.kres(13, weight: isSelected || isActive ? .semibold : .medium))
                        .foregroundStyle(isSelected || isActive ? .white : .white.opacity(0.86))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isActive {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(accent)
                                .frame(width: 6, height: 6)
                            Text(guestCount == 0 ? "Live" : "\(guestCount)")
                                .font(.kres(10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(accent)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.16), in: Capsule())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    accent.opacity(isSelected ? 0.18 : (isActive ? 0.10 : 0.0)),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .contentShape(Rectangle())
            } else {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected || isActive ? accent : .white.opacity(0.78))
                        .frame(width: iconSide, height: iconSide)
                        .background(isSelected ? accent.opacity(0.20) : Color.clear, in: collapsedShape)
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
        .help(isActive ? "Party Mode (Live)" : "Party Mode")
        .accessibilityLabel(isActive ? "Party Mode, Live" : "Party Mode")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SidebarPlaylistRow: View {
    let title: String
    let isSelected: Bool
    let isPinned: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? accent : RushTheme.secondaryText)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.kres(13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.84))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.white.opacity(0.11) : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isPinned ? "Pinned" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
