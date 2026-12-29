import RushCore
import SwiftUI

extension RootSplitView {
    static var sidePanelRoom: CGFloat { RushTheme.sidePanelWidth + 20 }

    var detailContent: some View {
        ZStack(alignment: .trailing) {
            Color.clear
                .ignoresSafeArea()

            destinationContent
                .safeAreaInset(edge: .top, spacing: 0) {
                    if appState.isSignedIn && appState.sessionExpired {
                        SessionExpiredBanner(
                            reduceTransparency: reduceTransparency,
                            onSignIn: { appState.showLoginSheet = true },
                            onDismiss: {
                                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                                    appState.clearSessionExpired()
                                }
                            }
                        )
                        .chromeTextSize()
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(RushMotion.ui(reduceMotion: reduceMotion), value: appState.sessionExpired)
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
                .modifier(
                    FadesUnderTopRow(
                        height: SystemDevice.isTouch ? FoldingMenu<EmptyView>.room + windowButtonsHeight : 0
                    )
                )
                .trackpadSwipeNavigate(
                    canGoBack: appState.canGoBack && !appState.isNowPlayingExpanded,
                    canGoForward: appState.canGoForward && !appState.isNowPlayingExpanded,
                    reduceMotion: reduceMotion,
                    onBack: { appState.goBack() },
                    onForward: { appState.goForward() }
                )

            if SystemDevice.isTouch {
                panelBox
                    .modifier(
                        FillsPlayerBarRoom(place: playerBarPlace, barHeight: playerBarReach, reduceMotion: reduceMotion)
                    )
                    .zIndex(10)
            } else if !isPageHidden, let panel = appState.sidePanel {
                // It floats over the page, which keeps its width and its buttons their places.
                sidePanel(panel)
                    .shadow(color: .black.opacity(0.4), radius: 24, y: 8)
                    .padding([.trailing, .bottom], 16)
                    .padding(.top, 4)
                    .frame(maxWidth: Self.sidePanelRoom)
                    .modifier(
                        FillsPlayerBarRoom(place: playerBarPlace, barHeight: playerBarReach, reduceMotion: reduceMotion)
                    )
                    .zIndex(10)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    func sidePanel(_ panel: SidePanelMode) -> some View {
        SidePanelColumn(mode: panel) {
            withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                appState.sidePanel = nil
            }
        }
    }

    /// Lyrics or the queue on a touch screen.
    var panelBox: some View {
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
                    let anchor = PanelBox.anchor(from: appState.sidePanelButton, in: box)
                    let boxTransition: AnyTransition = reduceMotion
                        ? .opacity
                        : .scale(scale: 0.05, anchor: anchor).combined(with: .opacity)
                    sidePanel(panel)
                        .environment(\.layoutDirection, layoutDirection)
                        .frame(width: box.width, height: box.height)
                        .transition(boxTransition)
                }
            }
            .padding(PanelBox.margin)
        }
        // The box's place is worked out from the left, across the page from the small player.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The one place for the account: signed out it opens the sign-in page, signed in the list of accounts.
    var sidebarAccountChrome: some View {
        HStack(spacing: 2) {
            Button(action: openAccount) {
                HStack(spacing: 10) {
                    accountAvatarBadge(size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(activeDisplayName).font(.kres(13, weight: .semibold)).foregroundStyle(.white)
                        Text(activeDisplaySubtitle).font(.kres(11)).foregroundStyle(RushTheme.secondaryText)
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

            RushHairline(vertical: true).frame(height: 22)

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
        .rushChromeGlass(in: RoundedRectangle(cornerRadius: 12, style: .continuous), interactive: false, reduceTransparency: reduceTransparency)
        .padding(10)
    }

    var hasAccounts: Bool { !appState.accounts.isEmpty }

    var accountListBinding: Binding<Bool> {
        Binding(get: { appState.showAccountSwitcher && hasAccounts }, set: { appState.showAccountSwitcher = $0 })
    }

    func openAccount() {
        if hasAccounts { appState.showAccountSwitcher.toggle() } else { appState.showLoginSheet = true }
    }

    @ViewBuilder
    func accountAvatarBadge(size: CGFloat) -> some View {
        let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL
        if let avatarURL {
            ArtworkImage(url: avatarURL, cornerRadius: size / 2, targetSize: size)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .rushHairlineBorder(Circle(), color: RushTheme.strongHairline)
        } else {
            ZStack {
                Circle().fill(RushTheme.insetFill).frame(width: size, height: size)
                Image(systemName: appState.isSignedIn ? "person.fill" : "person.crop.circle.badge.plus")
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(appState.isSignedIn ? .white : appState.accent)
                    .accessibilityHidden(true)
            }
        }
    }

    var activeDisplayName: String {
        if let channel = appState.activeChannel { return channel.name }
        if let account = appState.accountInfo { return account.name }
        return String(localized: "Sign In")
    }

    var activeDisplaySubtitle: String {
        if let channel = appState.activeChannel {
            if let handle = channel.handle, !handle.isEmpty { return handle }
            return channel.isBrandAccount ? String(localized: "Brand Channel") : String(localized: "Personal Account")
        }
        if let account = appState.accountInfo { return account.handle ?? account.email ?? "YouTube Music" }
        return "YouTube Music"
    }
}

/// The side panel grows into the room of the full bar while the bar is small.
struct FillsPlayerBarRoom: ViewModifier {
    let place: PlayerBarPlace
    let barHeight: CGFloat
    let reduceMotion: Bool
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content
            .padding(place == .top ? .top : .bottom, appState.isPlayerBarSmall ? -(barHeight + FloatingGlassPlayerBar.topMargin) : 0)
            .animation(FloatingGlassPlayerBar.shapeChange(reduceMotion: reduceMotion), value: appState.isPlayerBarSmall)
    }
}

/// Pages fade out as they scroll up behind the round buttons of the top row, so their words never
/// mix with the icons.
struct FadesUnderTopRow: ViewModifier {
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

struct SidePanelColumn: View {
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

        VStack(spacing: 0) {
            panelHeader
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

    private var panelHeader: some View {
        let selectedTint = appState.accent.opacity(0.30)
        return HStack(spacing: 8) {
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
                                    .overlay { Capsule().fill(Color.white.opacity(0.12)) }
                                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.65) }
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

                        let closeHelp: LocalizedStringKey = SystemDevice.isTouch ? "Close" : "Close (Esc)"
                        RustGlassInnerButton(kind: .subtle, shape: .circle, help: closeHelp) { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
                    .fingerSized()
            }
        }
    }
}

// MARK: - Account & Brand Channel Switcher Popover

extension View {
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
                        accountSection(account)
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

    private func accountSection(_ account: YouTubeAccountInfo) -> some View {
        let isCurrentAccount = account.id == appState.accountInfo?.id
        let channels = account.channels.isEmpty
            ? [YouTubeChannel(
                id: account.id,
                name: account.name,
                handle: account.handle,
                avatarURL: account.avatarURL,
                authUser: account.authUser,
                isBrandAccount: false,
                isSelected: true
            )]
            : account.channels

        return VStack(alignment: .leading, spacing: 6) {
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

            VStack(spacing: 0) {
                ForEach(Array(channels.enumerated()), id: \.element.id) { idx, channel in
                    let isDefaultFirst = account.activeChannelId == nil && idx == 0
                    let isActive = isCurrentAccount && (account.activeChannelId == channel.id || isDefaultFirst)
                    channelButton(channel: channel, account: account, isActive: isActive)
                    if idx < channels.count - 1 {
                        RushHairline()
                            .padding(.leading, 54)
                    }
                }
            }
            .rushElevatedCard(cornerRadius: 12)
        }
    }

    private func channelButton(channel: YouTubeChannel, account: YouTubeAccountInfo, isActive: Bool) -> some View {
        let fallbackRole = channel.isBrandAccount
            ? String(localized: "Brand Channel")
            : String(localized: "Personal Account")
        return Button {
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

                    Text(channel.handle ?? fallbackRole)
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
    }
}

struct SessionExpiredBanner: View {
    let reduceTransparency: Bool
    let onSignIn: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            Text("Session Expired — Sign In Again")
                .font(.kres(12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)

            Spacer(minLength: 8)

            Button("Sign In", action: onSignIn)
                .buttonStyle(.rushProminent)
                .controlSize(.small)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(RushTheme.secondaryText)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .fingerSized()
            }
            .buttonStyle(.plain)
            .iconHelp("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            shape.fill(Color.black.opacity(reduceTransparency ? 0.85 : 0.45))
                .overlay { shape.fill(Color.orange.opacity(0.12)) }
        }
        .overlay {
            shape.strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.75)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
    }
}
