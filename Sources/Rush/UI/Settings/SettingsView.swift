import AppKit
import CoreImage.CIFilterBuiltins
import KresCoreBindings
import RushCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @State private var filterQuery = ""
    @State private var proxyPasswordInput = ""
    @State private var rustCore = RustCoreBridge.shared
    @State private var lastFmUserInput = ""
    @State private var lastFmPassInput = ""
    @State private var lastFmStatus = ""
    @State private var isSigningInLastFm = false
    @State private var showAdvancedTokenEditor = false
    @State private var directTokenInput = ""
    @State private var directAuthUserInput = "0"
    @State private var directPageIdInput = ""
    @State private var isSyncingToken = false
    @State private var directTokenStatus = ""
    @State private var directTokenIsError = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }
    private var hasSongColor: Bool { appState.engine.currentTrack != nil && appState.songReactiveBackdropEnabled }
    private var activeAccent: Color { hasSongColor ? appState.palette.accent : RushTheme.playingAccent }
    private var chromeTint: Color? { hasSongColor ? appState.palette.subtleGlassTint : nil }

    private func matches(_ keywords: String...) -> Bool {
        let trimmed = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return keywords.contains { $0.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        @Bindable var state = appState
        @Bindable var engine = appState.engine

        ZStack {
            SongReactiveTranslucentBackdrop()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("Settings")
                        .font(RushTheme.pageTitle(24))
                        .foregroundStyle(.white)

                    Spacer()

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.68))
                        TextField("Search settings…", text: $filterQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                        if !filterQuery.isEmpty {
                            Button {
                                filterQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(width: 240)
                    .rustGlassMaterial(
                        .clear,
                        in: Capsule(),
                        tint: chromeTint,
                        interactive: false,
                        reduceTransparency: reduceTransparency,
                        castsShadow: false
                    )
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)

                RushHairline()
                    .padding(.horizontal, 24)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if matches(
                            "account", "google", "youtube", "channel", "sign in", "sign out",
                            "brand", "token", "cookie", "favorite", "liked", "advanced"
                        ) {
                            settingsSection("Account & Channels") {
                                accountSection(state: state)
                            }
                        }

                        if matches(
                            "appearance", "accessibility", "reduce motion", "reduce transparency",
                            "glass", "liquid", "low", "high", "translucent", "transparent", "background", "color"
                        ) {
                            settingsSection("Appearance & Liquid Glass") {
                                appearanceSection(state: state)
                            }
                        }

                        if matches(
                            "audio", "quality", "crossfade", "gapless", "loudness",
                            "normalization", "playback", "bitrate", "eq", "equalizer", "spatial", "speed"
                        ) {
                            settingsSection("Playback & Audio") {
                                playbackSection(engine: engine)
                            }
                        }

                        if matches("desktop", "mini player", "menu bar", "notification", "private", "privacy") {
                            settingsSection("Desktop, Privacy & Notifications") {
                                desktopSection(state: state)
                            }
                        }

                        if matches("shortcut", "hotkey", "keybind", "keyboard") {
                            settingsSection("Global Keyboard Shortcuts") {
                                shortcutsSection()
                            }
                        }

                        if matches("remote", "websocket", "phone", "lan", "qr", "stream deck", "raycast") {
                            settingsSection("WebSocket API & Web Remote") {
                                remoteSection(state: state)
                            }
                        }

                        if matches("lyrics", "offset", "timing", "source", "betterlyrics", "lrclib", "lrc.red") {
                            settingsSection("Lyrics") {
                                lyricsSection(state: state)
                            }
                        }

                        if matches("discord", "listenbrainz", "last.fm", "scrobble", "integrations", "presence") {
                            settingsSection("Integrations") {
                                integrationsSection(state: state)
                            }
                        }

                        if matches("network", "proxy", "http", "socks5", "rust", "sqlite", "core") {
                            settingsSection("Network & Proxy") {
                                networkSection()
                            }
                        }
                    }
                    .frame(maxWidth: 672)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                }
                .scrollContentBackground(.hidden)
            }
        }
        .tint(activeAccent)
        .frame(width: 720, height: 640)
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RushTheme.secondaryText)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .rustGlassMaterial(
                .regular,
                in: cardShape,
                tint: chromeTint,
                interactive: false,
                reduceTransparency: reduceTransparency,
                castsShadow: false
            )
        }
    }

    private func settingsToggleRow(
        _ title: String,
        subtitle: String? = nil,
        isOn: Binding<Bool>,
        padding: CGFloat = 14
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(padding)
    }

    @ViewBuilder
    private func accountSection(state: AppState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if let avatarURL = appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL {
                    ArtworkImage(url: avatarURL, cornerRadius: 20, targetSize: 40)
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                        .rushHairlineBorder(Circle())
                } else {
                    ZStack {
                        Circle()
                            .fill(RushTheme.insetFill)
                            .frame(width: 40, height: 40)
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.accountInfo?.name ?? "Browsing as Guest")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(appState.accountInfo?.email ?? appState.accountInfo?.handle ?? "Sign in to sync your library and brand channels.")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }

                Spacer()

                if appState.isSignedIn {
                    Button("Add Account") {
                        appState.showLoginSheet = true
                        bringMainWindowToFront()
                    }
                    .buttonStyle(.glass)

                    Button("Sign Out All", role: .destructive) {
                        appState.signOutGoogle()
                    }
                    .buttonStyle(.glass)
                    .foregroundStyle(RushTheme.destructive)
                } else {
                    Button("Sign In with Google") {
                        appState.showLoginSheet = true
                        bringMainWindowToFront()
                    }
                    .buttonStyle(.glassProminent)
                    .tint(activeAccent)
                }
            }
            .padding(14)

            if let account = appState.accountInfo, !account.channels.isEmpty {
                RushHairline()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Active Channel")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(RushTheme.secondaryText)

                    ForEach(account.channels) { channel in
                        let isActive = account.activeChannelId == channel.id
                        Button {
                            appState.switchChannel(channel, in: account)
                        } label: {
                            HStack(spacing: 10) {
                                ArtworkImage(url: channel.avatarURL ?? account.avatarURL, cornerRadius: 14, targetSize: 28)
                                    .frame(width: 28, height: 28)
                                    .clipShape(Circle())
                                    .rushHairlineBorder(Circle())

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(channel.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.white)
                                    Text(channel.handle ?? (channel.isBrandAccount ? "Brand Account" : "Personal Channel"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(RushTheme.secondaryText)
                                }

                                Spacer()

                                if isActive {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(activeAccent)
                                }
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RushPressStyle(pressedScale: 0.98))
                    }
                }
                .padding(14)
            }

            RushHairline()

            // Advanced User: Direct Cookie / SAPISID Token Auth + Instant Favorites Sync
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("Direct Token / Cookie Sync")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            if appState.isSignedIn {
                                Text("\(appState.likedTrackIds.count) favorites")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(activeAccent)
                                    .padding(.horizontal, 8)
                                    .frame(height: 20)
                                    .background(activeAccent.opacity(0.16), in: Capsule())
                            }
                        }
                        Text("Paste your YouTube Music Cookie header (with SAPISID) to instantly sync favorites.")
                            .font(.system(size: 12))
                            .foregroundStyle(RushTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 12)

                    HStack(spacing: 8) {
                        if appState.isSignedIn {
                            Button("Sync Favorites") {
                                isSyncingToken = true
                                directTokenIsError = false
                                Task {
                                    let count = await appState.syncFavoritesNow()
                                    isSyncingToken = false
                                    directTokenStatus = "Synced \(count) favorite songs."
                                }
                            }
                            .buttonStyle(.glass)
                            .controlSize(.regular)
                            .disabled(isSyncingToken)
                        }

                        Button(showAdvancedTokenEditor ? "Hide" : "Paste Token") {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showAdvancedTokenEditor.toggle()
                            }
                        }
                        .buttonStyle(.glass)
                        .controlSize(.regular)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                if showAdvancedTokenEditor {
                    VStack(alignment: .leading, spacing: 10) {
                        SecureField("Paste Cookie header (e.g. SAPISID=...; __Secure-3PAPISID=...; SID=...)", text: $directTokenInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))

                        HStack(spacing: 10) {
                            TextField("AuthUser (default 0)", text: $directAuthUserInput)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 120)
                            TextField("Brand Page ID (optional)", text: $directPageIdInput)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack {
                            Spacer()
                            Button {
                                isSyncingToken = true
                                directTokenIsError = false
                                directTokenStatus = "Authenticating & syncing favorites…"
                                Task {
                                    do {
                                        let result = try await appState.signInWithDirectToken(
                                            cookie: directTokenInput,
                                            authUser: directAuthUserInput,
                                            pageId: directPageIdInput
                                        )
                                        directTokenInput = ""
                                        directTokenIsError = false
                                        directTokenStatus = "Connected as \(result.accountName) · \(result.likedCount) favorite songs synced instantly."
                                    } catch {
                                        directTokenIsError = true
                                        directTokenStatus = error.localizedDescription
                                    }
                                    isSyncingToken = false
                                }
                            } label: {
                                if isSyncingToken {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text("Connect & Sync Favorites")
                                }
                            }
                            .buttonStyle(.glassProminent)
                            .controlSize(.regular)
                            .tint(activeAccent)
                            .disabled(isSyncingToken || directTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(.top, 2)
                    }
                    .padding(.top, 2)
                }

                if !directTokenStatus.isEmpty {
                    Text(directTokenStatus)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(directTokenIsError ? RushTheme.destructive : .green)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func playbackSection(engine: DualDeckAudioEngine) -> some View {
        @Bindable var bindableEngine = engine

        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Streaming Quality")
                        .font(.system(size: 13, weight: .medium))
                    Text("Select maximum AAC bitrate for resolved streams")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                Picker("Streaming Quality", selection: $bindableEngine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { quality in
                        Text(quality.label).tag(quality)
                    }
                }
                .labelsHidden()
                .frame(width: 220)
            }
            .padding(14)

            RushHairline()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Gapless / Crossfade")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text(engine.crossfadeSeconds < 1.0 ? "Gapless (0s)" : "\(Int(engine.crossfadeSeconds))s Crossfade")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(RushTheme.secondaryText)
                }
                RustGlassDropletSlider(
                    value: $bindableEngine.crossfadeSeconds,
                    range: 0...12,
                    step: 1,
                    scale: 0.92,
                    accent: activeAccent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride
                )
            }
            .padding(14)

            RushHairline()

            settingsToggleRow(
                "Loudness Normalization",
                subtitle: "Target -14 LUFS across tracks",
                isOn: $bindableEngine.loudnessNormalization
            )

            RushHairline()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Audio Labs (10-Band EQ, Spatial & Speed)")
                        .font(.system(size: 13, weight: .medium))
                    Text("Parametric EQ, Vibrant Bass, Auto Headroom & custom .wav IRs")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                Button("Open Audio Labs…") {
                    appState.showAudioLabsSheet = true
                    bringMainWindowToFront()
                }
                .buttonStyle(.glass)
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func desktopSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            settingsToggleRow(
                "Private Session",
                subtitle: "Temporarily pause Discord Rich Presence and Last.fm / ListenBrainz scrobbling",
                isOn: $bindableState.isPrivateSession
            )

            RushHairline()

            settingsToggleRow(
                "Track-Change Notifications",
                subtitle: "Show macOS banner with album art when tracks change in the background",
                isOn: $bindableState.trackNotificationsEnabled
            )

            RushHairline()

            settingsToggleRow(
                "Menu Bar Mini-Controller",
                subtitle: "Keep quick playback controls in the macOS menu bar",
                isOn: $bindableState.showMenuBarExtra
            )
        }
    }

    @ViewBuilder
    private func shortcutsSection() -> some View {
        VStack(spacing: 0) {
            ForEach(Array(GlobalShortcutAction.allCases.enumerated()), id: \.element.id) { idx, action in
                if idx > 0 { RushHairline() }
                HStack {
                    Text(action.label)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    ShortcutRecorderButton(action: action)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    private func remoteSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(alignment: .leading, spacing: 0) {
            settingsToggleRow(
                "Enable Local WebSocket API & Web Remote",
                subtitle: "Listens on port 26369 (127.0.0.1 by default) for Stream Deck, Raycast & Web Remote",
                isOn: $bindableState.remoteServerEnabled
            )

            if state.remoteServerEnabled {
                RushHairline()

                settingsToggleRow(
                    "Allow Phone Control over Local Wi-Fi (LAN)",
                    subtitle: "Binds to local Wi-Fi protected by a 6-digit pairing PIN",
                    isOn: $bindableState.remoteServerAllowLAN
                )

                RushHairline()

                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Remote URL")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(RushTheme.secondaryText)
                        Text(state.remoteWebURLString)
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                            .foregroundStyle(.white)

                        if state.remoteServerAllowLAN {
                            HStack(spacing: 8) {
                                Text("Pairing PIN: \(state.remotePairingToken)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(activeAccent)
                                Button("Rotate PIN") {
                                    state.regenerateRemoteToken()
                                }
                                .buttonStyle(.glass)
                                .controlSize(.small)
                            }
                        }

                        Button("Copy URL") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(state.remoteWebURLString, forType: .string)
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }

                    Spacer()

                    RemoteQRCodeView(text: state.remoteWebURLString)
                }
                .padding(14)
            }
        }
    }

    private func bringMainWindowToFront() {
        NSApp.activate(ignoringOtherApps: true)
        if let mainWin = NSApp.windows.first(where: { !($0 is NSPanel) && $0.canBecomeMain && $0 !== NSApp.keyWindow }) {
            mainWin.makeKeyAndOrderFront(nil)
        }
    }

    @ViewBuilder
    private func lyricsSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Default Timing Offset")
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text(String(format: "%+.1fs", state.defaultLyricsOffsetSeconds))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(RushTheme.secondaryText)
                    if abs(state.defaultLyricsOffsetSeconds) >= 0.05 {
                        Button("Reset") {
                            state.defaultLyricsOffsetSeconds = 0
                            state.lyricsOffsetSeconds = 0
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                }
                RustGlassDropletSlider(
                    value: $bindableState.defaultLyricsOffsetSeconds,
                    range: -5...5,
                    step: 0.2,
                    scale: 0.92,
                    accent: activeAccent,
                    reduceTransparencyOverride: appState.reduceTransparencyOverride,
                    reduceMotionOverride: appState.reduceMotionOverride
                )
            }
            .padding(14)

            RushHairline()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Provider Chain")
                        .font(.system(size: 13, weight: .medium))
                    Text("BetterLyrics (TTML) → lrc.red → LRCLIB → YouTube Music")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                if let doc = state.currentLyrics {
                    Text("Active: \(doc.source.rawValue)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(activeAccent)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func appearanceSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            // Liquid Glass Intensity: Low -> High
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Liquid Glass Intensity (Low → High)")
                            .font(.system(size: 13, weight: .medium))
                        Text("Controls Liquid Glass optical density, frosting, and tint across floating bars & drawers")
                            .font(.system(size: 12))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    Spacer()
                    Text(glassStrengthLabel(bindableState.glassTintLevel))
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(activeAccent)
                }

                HStack(spacing: 8) {
                    Text("Low")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(RushTheme.secondaryText)

                    RustGlassDropletSlider(
                        value: $bindableState.glassTintLevel,
                        range: 0.0...1.0,
                        scale: 1.0,
                        accent: activeAccent,
                        reduceTransparencyOverride: bindableState.reduceTransparencyOverride,
                        reduceMotionOverride: bindableState.reduceMotionOverride
                    )

                    Text("High")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(RushTheme.secondaryText)
                }

                HStack(spacing: 8) {
                    ForEach([("Low", 0.15), ("Medium", 0.48), ("High", 0.88)], id: \.0) { preset in
                        let isSelected = abs(bindableState.glassTintLevel - preset.1) < 0.08
                        Button(preset.0) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                bindableState.glassTintLevel = preset.1
                            }
                            RushHaptics.alignment()
                        }
                        .buttonStyle(.glass)
                        .tint(isSelected ? activeAccent : nil)
                        .controlSize(.small)
                    }
                    Spacer()
                    if abs(bindableState.glassTintLevel - RustGlassMaterial.defaultGlassTint) > 0.02 {
                        Button("Reset") {
                            bindableState.glassTintLevel = RustGlassMaterial.defaultGlassTint
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                }
            }
            .padding(14)

            RushHairline()

            // Semi-Transparent Window Background
            settingsToggleRow(
                "Semi-Transparent Window Background",
                subtitle: "Use macOS behind-window frosted vibrancy so your desktop softly shows through",
                isOn: $bindableState.translucentWindowEnabled
            )

            if bindableState.translucentWindowEnabled {
                RushHairline()

                settingsToggleRow(
                    "Song-Reactive Translucent Color",
                    subtitle: "Smoothly shift the semi-transparent background hue to match the playing song's artwork",
                    isOn: $bindableState.songReactiveBackdropEnabled
                )

                RushHairline()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Background Transparency")
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(Int((bindableState.backdropTransparency * 100).rounded()))%")
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    HStack(spacing: 8) {
                        Text("Deeper")
                            .font(.system(size: 11))
                            .foregroundStyle(RushTheme.secondaryText)
                        RustGlassDropletSlider(
                            value: Binding(
                                get: { bindableState.backdropTransparency },
                                set: { newVal in
                                    let oldVal = bindableState.backdropTransparency
                                    bindableState.backdropTransparency = newVal
                                    RushHaptics.fireIfCrossedDetent(from: oldVal, to: newVal, detents: [0.42, 0.50])
                                }
                            ),
                            range: 0.15...0.85,
                            scale: 0.92,
                            accent: activeAccent,
                            reduceTransparencyOverride: bindableState.reduceTransparencyOverride,
                            reduceMotionOverride: bindableState.reduceMotionOverride
                        )
                        Text("More See-Through")
                            .font(.system(size: 11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                }
                .padding(14)
            }

            RushHairline()

            settingsToggleRow(
                "Reduce Transparency",
                subtitle: "Use solid elevated fills on sidebars, bars, and controls",
                isOn: $bindableState.reduceTransparencyOverride
            )

            RushHairline()

            settingsToggleRow(
                "Reduce Motion",
                subtitle: "Replace spring transitions and lyric blur/lift with clean fades",
                isOn: $bindableState.reduceMotionOverride
            )
        }
    }

    private func glassStrengthLabel(_ value: Double) -> String {
        let pct = Int((value * 100).rounded())
        if value < 0.30 { return "Low (\(pct)%)" }
        if value < 0.68 { return "Medium (\(pct)%)" }
        return "High (\(pct)%)"
    }

    @ViewBuilder
    private func integrationsSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                settingsToggleRow(
                    "Discord Rich Presence (Local IPC)",
                    isOn: $bindableState.discordEnabled,
                    padding: 0
                )

                HStack {
                    Text("Local Discord Client")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                    Spacer()
                    Text(state.discordConnected ? "Connected" : "Not detected")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(state.discordConnected ? .green : RushTheme.secondaryText)
                    Button("Check") {
                        Task { await state.refreshDiscordStatus() }
                    }
                    .buttonStyle(.glass)
                    .tint(.white.opacity(0.85))
                    .controlSize(.small)
                }

                HStack(spacing: 10) {
                    Text("Application ID")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                        .frame(width: 96, alignment: .leading)
                    TextField("Discord Application ID", text: $bindableState.discordAppId)
                        .textFieldStyle(.roundedBorder)
                }
            }
            .padding(14)

            RushHairline()

            VStack(alignment: .leading, spacing: 10) {
                settingsToggleRow(
                    "ListenBrainz Scrobbling",
                    isOn: $bindableState.listenBrainzEnabled,
                    padding: 0
                )
                SecureField("User Token", text: $bindableState.listenBrainzToken)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(14)

            RushHairline()

            VStack(alignment: .leading, spacing: 10) {
                settingsToggleRow(
                    "Last.fm Scrobbling",
                    isOn: $bindableState.lastFmEnabled,
                    padding: 0
                )

                if !state.lastFmSessionKey.isEmpty {
                    HStack {
                        Text("Signed in as \(state.lastFmUsername)")
                            .font(.system(size: 12))
                        Spacer()
                        Button("Sign Out", role: .destructive) {
                            state.lastFmSessionKey = ""
                            state.lastFmUsername = ""
                        }
                        .buttonStyle(.glass)
                        .foregroundStyle(RushTheme.destructive)
                    }
                } else {
                    HStack(spacing: 10) {
                        TextField("Last.fm API Key", text: $bindableState.lastFmApiKey)
                            .textFieldStyle(.roundedBorder)
                        SecureField("Last.fm Shared Secret", text: $bindableState.lastFmApiSecret)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack(spacing: 10) {
                        TextField("Username", text: $lastFmUserInput)
                            .textFieldStyle(.roundedBorder)
                        SecureField("Password", text: $lastFmPassInput)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Spacer()
                        Button(isSigningInLastFm ? "Signing In…" : "Sign In to Last.fm") {
                            isSigningInLastFm = true
                            Task {
                                defer { isSigningInLastFm = false }
                                do {
                                    let res = try await ScrobbleService.shared.signInLastFm(
                                        username: lastFmUserInput,
                                        password: lastFmPassInput,
                                        apiKey: state.lastFmApiKey,
                                        secret: state.lastFmApiSecret
                                    )
                                    state.lastFmUsername = res.name
                                    state.lastFmSessionKey = res.sessionKey
                                    lastFmPassInput = ""
                                    lastFmStatus = "Connected as \(res.name)"
                                } catch {
                                    lastFmStatus = error.localizedDescription
                                }
                            }
                        }
                        .buttonStyle(.glassProminent)
                        .tint(activeAccent)
                        .disabled(
                            isSigningInLastFm
                                || lastFmUserInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || lastFmPassInput.isEmpty
                                || state.lastFmApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || state.lastFmApiSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }

                    if !lastFmStatus.isEmpty {
                        Text(lastFmStatus)
                            .font(.system(size: 11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func networkSection() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "cpu")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(activeAccent)
                Text(rustCore.coreStatus)
                    .font(.system(size: 12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .textSelection(.enabled)
                Spacer()
            }

            RushHairline()

            HStack {
                Text("Proxy Protocol")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                Picker("Proxy Protocol", selection: $rustCore.proxyProtocol) {
                    Text("Off").tag(FfiProxyProtocol.off)
                    Text("HTTP").tag(FfiProxyProtocol.http)
                    Text("SOCKS5").tag(FfiProxyProtocol.socks5)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)
            }

            if rustCore.proxyProtocol != .off {
                HStack(spacing: 10) {
                    TextField("Host (e.g. 127.0.0.1)", text: $rustCore.proxyHost)
                        .textFieldStyle(.roundedBorder)
                    TextField("Port", text: $rustCore.proxyPort)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                }

                HStack(spacing: 10) {
                    TextField("Username (optional)", text: $rustCore.proxyUsername)
                        .textFieldStyle(.roundedBorder)
                    SecureField(
                        rustCore.proxyHasPassword ? "Password saved in Keychain" : "Password (optional)",
                        text: $proxyPasswordInput
                    )
                    .textFieldStyle(.roundedBorder)
                }
            }

            if rustCore.proxyProtocol != .off {
                Text("Applies to the app's traffic, including sign-in and playback. Tracks offered only as HLS won't play. Discord and your browser connect on their own.")
                    .font(.system(size: 11))
                    .foregroundStyle(RushTheme.secondaryText)
            }

            HStack(spacing: 10) {
                Button("Test Connection") {
                    rustCore.testProxy(passwordOverride: proxyPasswordInput.isEmpty ? nil : proxyPasswordInput)
                }
                .buttonStyle(.glass)
                .tint(.white.opacity(0.85))
                .disabled(rustCore.isTestingProxy)

                if rustCore.proxyHasPassword && rustCore.proxyProtocol != .off {
                    Button("Clear Password", role: .destructive) {
                        proxyPasswordInput = ""
                        rustCore.saveProxy(newPassword: nil, clearPassword: true)
                    }
                    .buttonStyle(.glass)
                    .foregroundStyle(RushTheme.destructive)
                }

                Spacer()

                Button("Save") {
                    rustCore.saveProxy(newPassword: proxyPasswordInput.isEmpty ? nil : proxyPasswordInput)
                    proxyPasswordInput = ""
                }
                .buttonStyle(.glassProminent)
            }

            if !rustCore.proxyTestStatus.isEmpty {
                HStack(spacing: 6) {
                    if rustCore.isTestingProxy {
                        ProgressView()
                            .controlSize(.small)
                    } else if let ok = rustCore.proxyTestOK {
                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(ok ? .green : .orange)
                    }
                    Text(rustCore.proxyTestStatus)
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                }
            }
        }
        .padding(14)
    }
}

/// Caches the generated QR code `NSImage` and reuses a single `CIContext` so slider drags or typing
/// in Settings never recreate a CoreImage GPU pipeline on `@MainActor`.
private struct RemoteQRCodeView: View {
    let text: String
    @State private var qrImage: NSImage?

    private static let sharedContext = CIContext()

    var body: some View {
        Group {
            if let qrImage {
                Image(nsImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 120, height: 120)
                    .padding(8)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .task(id: text) {
            qrImage = Self.makeQRCodeImage(from: text)
        }
    }

    private static func makeQRCodeImage(from text: String) -> NSImage? {
        guard !text.isEmpty else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cgImage = sharedContext.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: 120, height: 120))
    }
}
