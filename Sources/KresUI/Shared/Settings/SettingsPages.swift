import UniformTypeIdentifiers
import KresCoreBindings
import RushCore
import SwiftUI

// MARK: - Account

struct AccountSettings: View {
    @Environment(AppState.self) private var appState
    let onImport: () -> Void

    var body: some View {
        SettingsGroup {
            accountRow
        }

        if let account = appState.accountInfo, !account.channels.isEmpty {
            SettingsGroup("Channels") {
                ForEach(account.channels) { channel in
                    channelRow(channel, in: account)
                }
            }
        }

        SettingsGroup("Playlists") {
            SettingsRow(
                "Import from Apple Music or Spotify",
                subtitle: appState.isSignedIn ? nil : "Sign in required"
            ) {
                Button("Import…", action: onImport)
                    .disabled(!appState.isSignedIn)
            }
        }

        CookieSignIn()
    }

    @ViewBuilder
    private var accountRow: some View {
        if SystemDevice.isTouch {
            SideOrBelow(minimumText: 210) {
                accountName
                accountButtons
            }
            .controlSize(.small)
        } else {
            HStack(spacing: 12) {
                accountName
                Spacer()
                accountButtons
            }
            .controlSize(.small)
        }
    }

    private var accountName: some View {
        HStack(spacing: 12) {
            avatar(appState.activeChannel?.avatarURL ?? appState.accountInfo?.avatarURL, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                if let account = appState.accountInfo {
                    Text(verbatim: account.name).font(.kres(14, weight: .semibold))
                    if let detail = account.email ?? account.handle {
                        Text(verbatim: detail).font(.kres(12)).foregroundStyle(.white.opacity(0.62))
                    }
                } else {
                    Text("Browsing as Guest").font(.kres(14, weight: .semibold))
                    Text("Sign in to sync your library")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }
            .foregroundStyle(.white)
        }
    }

    private var accountButtons: some View {
        HStack(spacing: 12) {
            if appState.isSignedIn {
                Button("Add Account", action: signIn)
                Button("Sign Out All", role: .destructive) { appState.signOutGoogle() }
            } else {
                Button("Sign In with Google", action: signIn)
                    .buttonStyle(.rushProminent)
            }
        }
    }

    private func signIn() {
        appState.showLoginSheet = true
        AppWindow.show()
    }

    private func channelRow(_ channel: YouTubeChannel, in account: YouTubeAccountInfo) -> some View {
        let isActive = account.activeChannelId == channel.id
        return Button {
            appState.switchChannel(channel, in: account)
        } label: {
            HStack(spacing: 10) {
                avatar(channel.avatarURL ?? account.avatarURL, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: channel.name).font(.kres(13, weight: .medium)).foregroundStyle(.white)
                    Group {
                        if let handle = channel.handle {
                            Text(verbatim: handle)
                        } else {
                            Text(channel.isBrandAccount ? "Brand Channel" : "Personal Account")
                        }
                    }
                    .font(.kres(11))
                    .foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
                if isActive {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(appState.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.98))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    @ViewBuilder
    private func avatar(_ url: URL?, size: CGFloat) -> some View {
        if let url {
            ArtworkImage(url: url, cornerRadius: size / 2, targetSize: size)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .rushHairlineBorder(Circle())
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.44))
                .foregroundStyle(.white.opacity(0.62))
                .frame(width: size, height: size)
                .background(RushTheme.insetFill, in: Circle())
        }
    }
}

/// Signing in without the Google page, for people who already have the browser's cookie.
private struct CookieSignIn: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var isExpanded = false
    @State private var cookie = ""
    @State private var authUser = "0"
    @State private var pageId = ""
    @State private var isBusy = false
    @State private var status: Text?
    @State private var failed = false

    var body: some View {
        SettingsGroup("Advanced") {
            SettingsRow("Sign In with a Cookie") {
                Button(isExpanded ? "Hide" : "Show") {
                    withAnimation(RushMotion.ui(reduceMotion: sysReduceMotion || appState.reduceMotionOverride)) { isExpanded.toggle() }
                }
            }
            if isExpanded {
                VStack(spacing: 10) {
                    SettingsField("Cookie Header", text: $cookie, isSecret: true)
                    FieldRow {
                        SettingsField("AuthUser (default 0)", text: $authUser, kind: .number)
                            .frame(maxWidth: SystemDevice.isTouch ? nil : 160)
                        SettingsField("Brand Page ID (optional)", text: $pageId)
                        Button("Sign In", action: signIn)
                            .buttonStyle(.rushProminent)
                            .disabled(isBusy || cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            if appState.isSignedIn {
                SettingsRow("Liked Music", subtitle: "\(appState.likedTrackIds.count) songs") {
                    Button("Sync Now", action: sync)
                        .disabled(isBusy)
                }
            }
            if let status {
                status
                    .font(.kres(12, weight: .medium))
                    .foregroundStyle(failed ? RushTheme.destructive : .green)
            }
        }
    }

    private func sync() {
        run {
            let count = await appState.syncFavoritesNow()
            return Text("Synced \(count) favorite songs.")
        }
    }

    private func signIn() {
        run {
            let result = try await appState.signInWithDirectToken(cookie: cookie, authUser: authUser, pageId: pageId)
            cookie = ""
            return Text("Connected as \(result.accountName)")
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Text) {
        isBusy = true
        failed = false
        status = Text("Checking…")
        Task {
            do {
                status = try await work()
            } catch {
                failed = true
                status = Text(verbatim: error.localizedDescription)
            }
            isBusy = false
        }
    }
}

// MARK: - Software Update

struct UpdateAvailableSettings: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var isChecking = false
    @State private var statusMessage: LocalizedStringKey?

    var body: some View {
        @Bindable var state = appState

        if let update = appState.availableUpdate {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(appState.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: "KresMusic \(update.version) is Available")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text(verbatim: "You're currently on version \(AppState.version)")
                            .font(.kres(12.5))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer(minLength: 8)
                    Button {
                        openURL(update.page)
                    } label: {
                        Label("Download Update", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.rushProminent)
                    .controlSize(.large)
                }
            }
            .padding(18)
            .background(appState.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(appState.accent.opacity(0.32), lineWidth: 0.75)
            }
        }

        SettingsGroup("Preferences") {
            SettingsToggle(
                "Tell Me About New Versions",
                icon: "arrow.down.circle",
                isOn: $state.checksForUpdates
            )
            SettingsRow("Version \(AppState.version)", subtitle: statusMessage, icon: "arrow.clockwise") {
                Button("Check Again") {
                    isChecking = true
                    statusMessage = "Checking…"
                    Task {
                        do {
                            if let release = try await appState.checkForUpdatesNow() {
                                statusMessage = "KresMusic \(release.version) is available"
                            } else {
                                statusMessage = "You have the latest version"
                            }
                        } catch {
                            statusMessage = "Could not reach GitHub. Try again later."
                        }
                        isChecking = false
                    }
                }
                .disabled(isChecking)
            }
        }
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    @State private var language = AppLanguage.chosen
    @State private var isChecking = false
    @State private var updateMessage: LocalizedStringKey?
    @State private var backupMessage: String?

    private static let languageAtLaunch = AppLanguage.chosen

    var body: some View {
        @Bindable var state = appState

        if let update = appState.availableUpdate {
            SettingsGroup("Update Available") {
                SettingsRow(
                    "KresMusic \(update.version) is available",
                    subtitle: "You're currently on version \(AppState.version)",
                    icon: "arrow.down.circle.fill"
                ) {
                    Button("Download") { openURL(update.page) }
                        .buttonStyle(.rushProminent)
                }
            }
        }

        SettingsGroup {
            SettingsRow(
                "Language",
                subtitle: language == Self.languageAtLaunch
                    ? nil
                    : (SystemDevice.isTouch
                        ? "The new language takes effect the next time KresMusic opens."
                        : "Quit and reopen KresMusic to use the new language."),
                icon: "globe"
            ) {
                Picker("Language", selection: $language) {
                    Text(SystemDevice.isTouch ? "Same as This Device" : "Same as This Mac").tag(String?.none)
                    Divider()
                    ForEach(AppLanguage.choices, id: \.code) { choice in
                        Text(verbatim: choice.name).tag(String?.some(choice.code))
                    }
                }
                .controlSize(.regular)
                .tint(.white)
                .onChange(of: language) { AppLanguage.chosen = language }
            }
        }

        if AppFeature.songNotifications.isAvailable() || AppFeature.menuBarControls.isAvailable() {
            SettingsGroup {
                SettingsToggle(
                    "Song Notifications",
                    icon: "bell.badge",
                    isOn: $state.trackNotificationsEnabled
                )
                SettingsToggle(
                    "Menu Bar Controls",
                    icon: "menubar.rectangle",
                    isOn: $state.showMenuBarExtra
                )
            }
        }

        SettingsGroup(
            "Now Playing & Queue",
            footer: "Filter Non-Music hides clips under 30 seconds and voice recordings in Local Library."
        ) {
            SettingsToggle(
                "Keep Screen Awake in Now Playing",
                icon: "sun.max",
                help: "Prevents display sleep while the full-screen player is open",
                isOn: $state.keepScreenOnInNowPlaying
            )
            SettingsToggle(
                "Show Stats for Nerds",
                icon: "chart.bar.xaxis",
                help: "Displays codec, bitrate, and sample rate on the player",
                isOn: $state.showStatsForNerds
            )
            SettingsToggle(
                "Show Queue History",
                icon: "clock.arrow.circlepath",
                help: "Shows up to 25 previously played songs in the queue",
                isOn: $state.showQueueHistory
            )
            SettingsToggle(
                "Filter Non-Music Local Audio",
                icon: "line.3.horizontal.decrease.circle",
                help: "Hides clips under 30 seconds and voice recordings in Local Library",
                isOn: $state.filterNonMusicLocalAudio
            )
        }

        SettingsGroup(
            "Backup and Restore",
            footer: "Exports and restores preferences as JSON. Passwords, cookies, and tokens are never included."
        ) {
            SettingsRow(
                "Export Settings",
                icon: "square.and.arrow.up",
                help: "Saves non-secret preferences as a JSON file"
            ) {
                Button("Export…", action: exportBackup)
            }
            SettingsRow(
                "Import Settings",
                subtitle: backupMessage.map { LocalizedStringKey($0) },
                icon: "square.and.arrow.down",
                help: "Restores preferences from a JSON backup"
            ) {
                Button("Import…", action: importBackup)
            }
        }

        SettingsGroup("Updates") {
            SettingsToggle(
                "Tell Me About New Versions",
                icon: "arrow.down.circle",
                isOn: $state.checksForUpdates
            )
            SettingsRow("Version \(AppState.version)", subtitle: updateMessage, icon: "info.circle") {
                Button("Check Now", action: checkForUpdates)
                    .disabled(isChecking)
            }
            SettingsRow("Setup Assistant", subtitle: "Walk through account, surfaces, and preferences", icon: "wand.and.stars") {
                Button("Open Setup…") {
                    appState.setupFlow.begin()
                }
            }
        }
    }

    private func checkForUpdates() {
        isChecking = true
        updateMessage = "Checking…"
        Task {
            do {
                if let release = try await appState.checkForUpdatesNow() {
                    updateMessage = "KresMusic \(release.version) is available"
                    openURL(release.page)
                } else {
                    updateMessage = "You have the latest version"
                }
            } catch {
                updateMessage = "Could not reach GitHub. Try again later."
            }
            isChecking = false
        }
    }

    private func exportBackup() {
        #if os(macOS)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "kresmusic-backup.json"
        panel.prompt = String(localized: "Export")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try BackupManager.exportJSON()
            try data.write(to: url, options: .atomic)
            backupMessage = String(localized: "Exported settings to \(url.lastPathComponent)")
        } catch {
            backupMessage = String(localized: "Export failed: \(error.localizedDescription)")
        }
        #endif
    }

    private func importBackup() {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Import")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let count = try BackupManager.importJSON(data)
            backupMessage = String(localized: "Restored \(count) settings — reopen app to apply all")
        } catch {
            backupMessage = String(localized: "Import failed: \(error.localizedDescription)")
        }
        #endif
    }
}

// MARK: - Appearance

struct AppearanceSettings: View {
    @Environment(AppState.self) private var appState

    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    private static let strengths: [(name: LocalizedStringKey, value: Double)] = [("Low", 0.15), ("Medium", 0.48), ("High", 0.88)]

    var body: some View {
        @Bindable var state = appState
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization

        if AppFeature.visualizer.isAvailable() {
            SettingsGroup("Full-Screen Player") {
                SettingsChoice("Visualizer", icon: "waveform.path", options: VisualizerStyle.allCases, selection: $extras.visualizer, name: \.name)
                SettingsChoice("Cover Style", icon: "record.circle", options: CoverStyle.allCases, selection: $extras.coverStyle, name: \.name)
                if extras.coverStyle == .turntable {
                    SettingsChoice("Record", icon: "opticaldisc", options: RecordStyle.allCases, selection: $extras.record, name: \.name)
                }
            }
        }

        if !SystemDevice.isTouch {
            SettingsGroup("Sidebar & Chrome") {
                SettingsToggle(
                    "Quick Actions in Sidebar",
                    subtitle: "Show direct Quick Search, Recognize Song, and Notch buttons in the sidebar",
                    icon: "sidebar.left",
                    isOn: $custom.showQuickActionsInSidebar
                )
                SettingsToggle(
                    "Show Explicit Badges",
                    subtitle: "Display compact E badges next to explicit songs across all players",
                    icon: "e.square",
                    isOn: $custom.showExplicitBadges
                )
            }
        }

        if AppFeature.desktopPet.isAvailable() {
            SettingsGroup("Desktop Pet") {
                SettingsToggle(
                    "Show Desktop Pet",
                    icon: "pawprint",
                    isOn: $extras.isPetVisible
                )
                if extras.isPetVisible {
                    PetChooser()
                    SettingsRow("Name", icon: "character.cursor.ibeam") {
                        SettingsField("Name", text: $extras.petName).frame(width: 180)
                    }
                    SettingsSlider(
                        title: "Size", value: Text(verbatim: percent(extras.petSize)), position: $extras.petSize, range: 0.6...1.8, step: 0.1, icon: "arrow.up.left.and.arrow.down.right"
                    )
                    SettingsToggle(
                        "Show Song Name Bubble",
                        icon: "text.bubble",
                        isOn: $custom.petShowsSongBubble
                    )
                }
            }
        }

        SettingsGroup("Glass") {
            VStack(alignment: .leading, spacing: 12) {
                SettingsSlider(
                    title: "Glass Strength",
                    value: Text(verbatim: percent(state.glassTintLevel)),
                    position: $state.glassTintLevel,
                    range: 0...1,
                    icon: "sparkles"
                )
                HStack(spacing: 8) {
                    ForEach(Self.strengths, id: \.value) { strength in
                        Button(strength.name) {
                            withAnimation(RushMotion.ui(reduceMotion: sysReduceMotion || state.reduceMotionOverride)) { state.glassTintLevel = strength.value }
                            RushHaptics.alignment()
                        }
                        .buttonStyle(.rush(isSelected: abs(state.glassTintLevel - strength.value) < 0.08))
                    }
                    Spacer()
                    if abs(state.glassTintLevel - RustGlassMaterial.defaultGlassTint) > 0.02 {
                        Button("Reset") { state.glassTintLevel = RustGlassMaterial.defaultGlassTint }
                    }
                }
                .controlSize(.small)
            }
        }

        SettingsGroup(AppFeature.seeThroughWindow.isAvailable() ? "Window" : nil) {
            if AppFeature.seeThroughWindow.isAvailable() {
                SettingsToggle(
                    "See-Through Window",
                    icon: "macwindow",
                    isOn: $state.translucentWindowEnabled
                )
                if state.translucentWindowEnabled {
                    SettingsSlider(
                        title: "Transparency",
                        value: Text(verbatim: percent(state.backdropTransparency)),
                        position: Binding {
                            state.backdropTransparency
                        } set: { new in
                            RushHaptics.fireIfCrossedDetent(from: state.backdropTransparency, to: new, detents: [0.42, 0.50])
                            state.backdropTransparency = new
                        },
                        range: 0.15...0.85
                    )
                }
            }
            SettingsToggle(
                "Follow the Song's Color",
                icon: "paintpalette",
                isOn: $state.songReactiveBackdropEnabled
            )
            SettingsToggle(
                "Moving Covers",
                icon: "film",
                isOn: $state.movingCoversEnabled
            )
        }

        SettingsGroup("Accessibility") {
            SettingsToggle("Reduce Transparency", icon: "circle.lefthalf.filled", isOn: $state.reduceTransparencyOverride)
            SettingsToggle("Reduce Motion", icon: "figure.walk.motion", isOn: $state.reduceMotionOverride)
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

// MARK: - Playback

struct PlaybackSettings: View {
    @Environment(AppState.self) private var appState
    /// Shown from Settings itself, so Done comes back here.
    let onOpenAudioLabs: () -> Void

    var body: some View {
        @Bindable var engine = appState.engine
        @Bindable var extras = appState.extras
        @Bindable var custom = appState.customization
        @AppStorage(PlayerTimeDisplayMode.storageKey) var timeModeRaw = PlayerTimeDisplayMode.total.rawValue

        SettingsGroup(footer: "Dolby Atmos uses native Spatial Audio passthrough for multichannel tracks.") {
            SettingsRow("Streaming Quality", icon: "waveform") {
                Picker("Streaming Quality", selection: $engine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { quality in
                        Text(verbatim: quality.label).tag(quality)
                    }
                }
                .controlSize(.regular)
                .tint(.white)
            }
            SettingsSlider(
                title: "Crossfade",
                value: engine.crossfadeSeconds < 1 ? Text("Gapless") : Text("\(Int(engine.crossfadeSeconds)) s"),
                position: $engine.crossfadeSeconds,
                range: 0...12,
                step: 1,
                icon: "arrow.triangle.2.circlepath"
            )
            SettingsSlider(
                title: "Playback Speed",
                value: Text(verbatim: String(format: "%.2g×", engine.playbackRate)),
                position: Binding(
                    get: { Double(engine.playbackRate) },
                    set: { engine.playbackRate = Float($0) }
                ),
                range: 0.5...2.0,
                step: 0.05,
                icon: "gauge.with.needle"
            ) {
                if abs(engine.playbackRate - 1.0) > 0.01 {
                    Button("1×") { engine.playbackRate = 1.0 }
                }
            }
            SettingsRow("Skip Step", icon: "goforward.10") {
                Picker("Skip Step", selection: $custom.skipStepSeconds) {
                    Text("5 s").tag(5.0)
                    Text("10 s").tag(10.0)
                    Text("15 s").tag(15.0)
                    Text("30 s").tag(30.0)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsRow("Time Label Display", icon: "clock") {
                Picker("Time Label Display", selection: $timeModeRaw) {
                    Text("Total").tag(PlayerTimeDisplayMode.total.rawValue)
                    Text("Remaining").tag(PlayerTimeDisplayMode.remaining.rawValue)
                    Text("End Time").tag(PlayerTimeDisplayMode.endTime.rawValue)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsRow(
                "Dolby Atmos",
                icon: "dot.radiowaves.left.and.right",
                help: "Native Spatial Audio passthrough for Atmos & multichannel tracks"
            ) {
                Picker("Dolby Atmos", selection: $engine.dolbyAtmosMode) {
                    ForEach(DolbyAtmosMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }
            SettingsToggle("AutoPlay Similar Songs", icon: "infinity", isOn: $engine.isAutoPlayEnabled)
            SettingsToggle("Even Out Volume", icon: "speaker.wave.2", isOn: $engine.loudnessNormalization)
            SettingsToggle("Skip Silence", icon: "forward.end", help: "Speeds smoothly through quiet gaps", isOn: $engine.skipSilence)
            SettingsToggle("Fade Out Before Pausing", icon: "moon.zzz", help: "Smoothly lowers volume when pausing", isOn: $engine.fadeOutOnPause)
            SettingsToggle("Don't Repeat in Session", icon: "repeat.1", help: "AutoPlay skips songs already played this session", isOn: $engine.noRepeatInSession)
        }

        SettingsGroup {
            SettingsRow("Audio Labs", icon: "slider.horizontal.3", help: "EQ, bass, spatial sound, speed, and sleep timer") {
                Button("Open…", action: onOpenAudioLabs)
            }
        }

        if AppFeature.miniPlayer.isAvailable() {
            SettingsGroup("Mini Player") {
                SettingsRow("Floating Mini Player", icon: "pip") {
                    Button(appState.isMiniPlayerVisible ? "Hide" : "Show") {
                        appState.toggleMiniPlayer()
                    }
                }
                SettingsToggle("Always Keep Above Other Windows", icon: "pin", isOn: $custom.miniPlayerAlwaysOnTop)
                SettingsToggle("Start in Compact Strip", icon: "rectangle.compress.vertical", isOn: $custom.miniPlayerCompactDefault)
                SettingsToggle("Trackpad Swipe to Skip", icon: "hand.draw", isOn: $custom.miniPlayerSwipeToSkip)
                SettingsToggle("Scroll Wheel for Volume", icon: "speaker.wave.2", isOn: $custom.miniPlayerScrollVolume)
            }
        }

        if AppFeature.trackpadBass.isAvailable() {
            SettingsGroup("Trackpad") {
                SettingsToggle(
                    "Feel the Bass", icon: "hand.tap", isOn: $extras.trackpadBass
                )
                if extras.trackpadBass {
                    SettingsSlider(
                        title: "Strength",
                        value: Text(verbatim: extras.trackpadBassStrength.formatted(.percent.precision(.fractionLength(0)))),
                        position: $extras.trackpadBassStrength, range: 0.1...1, step: 0.1
                    )
                    .onChange(of: extras.trackpadBassStrength) { _, strength in
                        AppState.surfaces?.tryTrackpadBass(strength: strength)
                    }
                }
            }
        }
    }
}

// MARK: - Lyrics

struct LyricsSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        @Bindable var extras = appState.lyricExtras

        SettingsGroup {
            SettingsSlider(
                title: "Lyrics Timing",
                value: Text(verbatim: String(format: "%+.1f s", state.defaultLyricsOffsetSeconds)),
                position: $state.defaultLyricsOffsetSeconds,
                range: -5...5,
                step: 0.2,
                icon: "timer"
            ) {
                if abs(state.defaultLyricsOffsetSeconds) >= 0.05 {
                    Button("Reset") {
                        state.defaultLyricsOffsetSeconds = 0
                        state.lyricsOffsetSeconds = 0
                    }
                }
            }
            SettingsRow("Where Lyrics Come From", icon: "text.quote", help: "BetterLyrics · lrc.red · LRCLIB · YouTube") {
                if let document = state.currentLyrics {
                    Text(verbatim: document.source.rawValue)
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(state.accent)
                }
            }
        }

        SettingsGroup {
            SettingsRow("Translate Lyrics Into", icon: "character.book.closed") {
                Picker("Translate Lyrics Into", selection: $extras.chosenTarget) {
                    Text(SystemDevice.isTouch ? "Same as This Device" : "Same as This Mac").tag(String?.none)
                    Divider()
                    ForEach(LyricExtras.targets, id: \.self) { target in
                        Text(verbatim: LyricExtras.name(of: target)).tag(String?.some(target))
                    }
                }
                .controlSize(.regular)
                .tint(.white)
            }
            SettingsToggle(
                "Translate Without Google",
                icon: "cpu",
                help: "On-device translation only",
                isOn: $extras.staysOnDevice
            )
        }

        if AppFeature.desktopLyrics.isAvailable() {
            let lyricSettings = Bindable(appState.desktopLyricsSettings)
            if state.isDesktopLyricsVisible {
                DesktopLyricsPreviewCard()
            }
            SettingsGroup(
                "Desktop & Wallpaper Lyrics",
                footer: "Wallpaper mode renders synced lyrics cleanly behind your desktop icons and never gets in the way of your work."
            ) {
                SettingsToggle("Desktop Lyrics", icon: "captions.bubble", isOn: $state.isDesktopLyricsVisible)
                if state.isDesktopLyricsVisible {
                    SettingsRow("Placement", icon: "macwindow.on.rectangle") {
                        Picker("Placement", selection: lyricSettings.placement) {
                            ForEach(DesktopLyricsPlacement.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }

                    if appState.desktopLyricsSettings.placement == .floatingGlass {
                        SettingsToggle(
                            "Let Clicks Through",
                            icon: "cursorarrow.click",
                            isOn: $state.desktopLyricsIgnoreClicks
                        )
                    } else {
                        SettingsRow("Position", icon: "rectangle.center.inset.filled") {
                            HStack(spacing: 8) {
                                Picker("Position", selection: lyricSettings.positionPreset) {
                                    ForEach(DesktopLyricsPositionPreset.allCases) { preset in
                                        Text(preset.label).tag(preset)
                                    }
                                }
                                .labelsHidden()
                                .controlSize(.regular)
                                .tint(.white)

                                Button(appState.desktopLyricsSettings.isRepositioningWallpaper ? "Done" : "Drag…") {
                                    appState.desktopLyricsSettings.isRepositioningWallpaper.toggle()
                                }
                                .controlSize(.small)
                            }
                        }
                    }

                    SettingsChoice(
                        "Second Line",
                        icon: "text.aligncenter",
                        options: DesktopLyricsSecondLine.allCases,
                        selection: lyricSettings.secondLineMode,
                        name: \.label
                    )

                    SettingsToggle("Word-by-Word Highlight", icon: "text.word.spacing", isOn: lyricSettings.wordByWordHighlight)
                    SettingsToggle("Hide When Paused", icon: "pause.circle", isOn: lyricSettings.hideWhenPaused)

                    SettingsDisclosure(title: "Typography, Color & Layout", subtitle: "Font, weight, size, alignment, opacity, shadow, width, and animation", icon: "textformat") {
                        SettingsRow("Font", icon: "textformat") {
                            Picker("Font", selection: lyricSettings.fontDesign) {
                                ForEach(DesktopLyricsFontDesign.allCases) { design in
                                    Text(design.label).tag(design)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsRow("Weight", icon: "bold") {
                            Picker("Weight", selection: lyricSettings.fontWeight) {
                                ForEach(DesktopLyricsFontWeight.allCases) { weight in
                                    Text(weight.label).tag(weight)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Size",
                            value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.fontSize)) pt"),
                            position: lyricSettings.fontSize,
                            range: 18...64,
                            step: 2,
                            icon: "textformat.size"
                        )

                        SettingsChoice(
                            "Alignment",
                            icon: "text.alignleft",
                            options: DesktopLyricsTextAlignment.allCases,
                            selection: lyricSettings.textAlignment,
                            name: \.label
                        )

                        SettingsRow("Color", icon: "paintpalette") {
                            Picker("Color", selection: lyricSettings.colorMode) {
                                ForEach(DesktopLyricsColorMode.allCases) { color in
                                    Text(color.label).tag(color)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Text Opacity",
                            value: Text(verbatim: appState.desktopLyricsSettings.textOpacity.formatted(.percent.precision(.fractionLength(0)))),
                            position: lyricSettings.textOpacity,
                            range: 0.5...1.0,
                            step: 0.05,
                            icon: "circle.lefthalf.striped.horizontal"
                        )

                        SettingsChoice(
                            "Shadow",
                            icon: "shadow",
                            options: DesktopLyricsShadowStrength.allCases,
                            selection: lyricSettings.shadowStrength,
                            name: \.label
                        )

                        SettingsRow("Movement", icon: "sparkles") {
                            Picker("Movement", selection: lyricSettings.animationStyle) {
                                ForEach(DesktopLyricsAnimation.allCases) { anim in
                                    Text(anim.label).tag(anim)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }

                        SettingsSlider(
                            title: "Max Width",
                            value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.maxWidth)) pt"),
                            position: lyricSettings.maxWidth,
                            range: 520...1200,
                            step: 20,
                            icon: "arrow.left.and.right"
                        )

                        if appState.desktopLyricsSettings.placement == .wallpaper {
                            SettingsSlider(
                                title: "Vertical Margin",
                                value: Text(verbatim: "\(Int(appState.desktopLyricsSettings.verticalOffset)) pt"),
                                position: lyricSettings.verticalOffset,
                                range: 16...160,
                                step: 8,
                                icon: "arrow.up.and.down"
                            )
                        }

                        SettingsRow("Reset Style Defaults", icon: "arrow.counterclockwise") {
                            Button("Reset") {
                                appState.desktopLyricsSettings.resetDefaults()
                                appState.showResetNotice(String(localized: "Desktop Lyrics"))
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Overlays & Tools

struct OverlaysSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState
        let custom = Bindable(appState.customization)

        if !SystemDevice.isTouch {
            NotchPreviewCard()

            SettingsGroup(
                "Notch Player",
                footer: "Dynamic Island pill anchored under your MacBook camera housing, or centered below the menu bar on external displays. Click or hover the pill to expand controls."
            ) {
                SettingsToggle(
                    "Show in Notch / Menu Bar",
                    icon: "macbook",
                    isOn: $state.isNotchPlayerEnabled
                )
                if appState.isNotchPlayerEnabled {
                    SettingsRow("Display Placement", icon: "display") {
                        Picker("Display Placement", selection: custom.notchDisplayMode) {
                            ForEach(NotchDisplayMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsChoice(
                        "Resting View",
                        icon: "rectangle.compress.vertical",
                        options: NotchRestingStyle.allCases,
                        selection: custom.notchRestingStyle,
                        name: \.label
                    )
                    SettingsChoice(
                        "Surface Style",
                        icon: "circle.lefthalf.filled",
                        options: NotchSurfaceStyle.allCases,
                        selection: custom.notchSurfaceStyle,
                        name: \.label
                    )
                    SettingsToggle("Show Synced Lyrics", icon: "quote.bubble", isOn: $state.notchShowsLyrics)
                    SettingsToggle("Show Album Art", icon: "photo", isOn: $state.notchShowsArtwork)
                    SettingsToggle("Show Song-Colored Equalizer", icon: "waveform", isOn: $state.notchShowsEqualizer)
                    SettingsDisclosure(title: "Advanced Notch Customization", subtitle: "Width, corner radius, hover controls, and gestures", icon: "slider.horizontal.3") {
                        SettingsRow("Width Behavior", icon: "arrow.left.and.right") {
                            Picker("Width Behavior", selection: custom.notchWidthMode) {
                                ForEach(NotchWidthMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .controlSize(.regular)
                            .tint(.white)
                        }
                        if appState.customization.notchWidthMode == .custom {
                            SettingsSlider(
                                title: "Custom Width",
                                value: Text(verbatim: "\(Int(appState.customization.notchCustomWidth)) pt"),
                                position: custom.notchCustomWidth,
                                range: 260...560,
                                step: 10,
                                icon: "ruler"
                            )
                        }
                        SettingsSlider(
                            title: "Corner Roundness",
                            value: Text(verbatim: "\(Int(appState.customization.notchCornerRadius)) pt"),
                            position: custom.notchCornerRadius,
                            range: 10...24,
                            step: 1,
                            icon: "square.on.circle"
                        )
                        SettingsToggle("Show Lyric Translation", icon: "character.book.closed", isOn: custom.notchShowsTranslation)
                        SettingsToggle("Expand Controls on Hover", icon: "cursorarrow.motionlines", isOn: custom.notchExpandOnHover)
                        SettingsToggle("Show Progress Bar on Hover", icon: "minus.rectangle", isOn: custom.notchShowProgressOnHover)
                        SettingsToggle("Show Like Button on Hover", icon: "heart", isOn: custom.notchShowLikeOnHover)
                        SettingsToggle("Trackpad Swipe to Skip", icon: "hand.draw", isOn: custom.notchSwipeToSkip)
                        SettingsToggle("Scroll Wheel for Volume", icon: "speaker.wave.2", isOn: custom.notchScrollForVolume)
                        SettingsToggle("Hide in Full-Screen Apps", icon: "rectangle.expand.vertical", isOn: $state.notchHideInFullScreen)
                        if appState.notchHideInFullScreen {
                            SettingsToggle("Reveal at Top Screen Edge", icon: "arrow.up.to.line", isOn: custom.notchRevealAtTopEdge)
                        }
                        SettingsRow("Reset Notch Defaults", icon: "arrow.counterclockwise") {
                            Button("Reset") {
                                appState.customization.resetNotchDefaults()
                                appState.showResetNotice(String(localized: "Notch Player"))
                            }
                        }
                    }
                }
            }

            SettingsGroup(
                "Quick Search",
                footer: "Floating Spotlight-style search that opens over any app without leaving full screen."
            ) {
                SettingsRow("Open Quick Search", subtitle: "Search YouTube Music, Local Library, and Media Server", icon: "magnifyingglass") {
                    Button(appState.isQuickSearchVisible ? "Close" : "Open…") {
                        AppState.surfaces?.toggleQuickSearch(appState: appState)
                    }
                    .buttonStyle(.rushProminent)
                }
                SettingsChoice(
                    "Position",
                    icon: "macwindow",
                    options: QuickSearchPlacement.allCases,
                    selection: custom.quickSearchPlacement,
                    name: \.label
                )
                SettingsChoice(
                    "Default Action",
                    icon: "play.fill",
                    options: QuickSearchDefaultAction.allCases,
                    selection: custom.quickSearchDefaultAction,
                    name: \.label
                )
                SettingsDisclosure(title: "Search Sources & Display", subtitle: "Sources, result count, speed, and row details", icon: "line.3.horizontal.decrease.circle") {
                    SettingsRow("Maximum Results", icon: "list.number") {
                        Picker("Maximum Results", selection: custom.quickSearchMaxResults) {
                            Text("6").tag(6)
                            Text("10").tag(10)
                            Text("12").tag(12)
                            Text("15").tag(15)
                            Text("20").tag(20)
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsRow("Search Speed", icon: "bolt") {
                        Picker("Search Speed", selection: custom.quickSearchDebounceMs) {
                            Text("Instant (100 ms)").tag(100)
                            Text("Balanced (180 ms)").tag(180)
                            Text("Relaxed (350 ms)").tag(350)
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsToggle("Search YouTube Music", icon: "play.rectangle", isOn: custom.quickSearchIncludeYouTube)
                    SettingsToggle("Instant Local & History Matches", icon: "clock.arrow.circlepath", isOn: custom.quickSearchIncludeLocal)
                    SettingsToggle("Search Subsonic / Navidrome Server", icon: "server.rack", isOn: custom.quickSearchIncludeSubsonic)
                    SettingsToggle("Show Album Artwork", icon: "photo", isOn: custom.quickSearchShowArtwork)
                    SettingsToggle("Show Track Duration", icon: "clock", isOn: custom.quickSearchShowDuration)
                    SettingsToggle("Show Source Tags", icon: "tag", isOn: custom.quickSearchShowSourceTags)
                    SettingsToggle("Show Queue When Empty", icon: "list.bullet", isOn: custom.quickSearchShowQueueWhenEmpty)
                    SettingsToggle("Close Automatically After Playing", icon: "xmark.circle", isOn: custom.quickSearchAutoClose)
                }
            }

            SettingsGroup(
                "Song Recognition",
                footer: "Uses Apple's native ShazamKit to identify songs playing around you — 100% free."
            ) {
                SettingsRow("Identify a Song", subtitle: "Listen via microphone and find the track in KresMusic", icon: "shazam.logo.fill") {
                    Button(appState.isSongRecognitionVisible ? "Stop" : "Listen Now…") {
                        AppState.surfaces?.toggleSongRecognition(appState: appState)
                    }
                    .buttonStyle(.rushProminent)
                }
                SettingsChoice(
                    "When Matched",
                    icon: "sparkles",
                    options: SongRecognitionMatchBehavior.allCases,
                    selection: custom.recognitionOnMatch,
                    name: \.label
                )
                SettingsDisclosure(title: "Recognition Behavior", subtitle: "Timeout, playback pause/resume, clipboard, and HUD position", icon: "slider.horizontal.3") {
                    SettingsSlider(
                        title: "Listening Timeout",
                        value: Text(verbatim: "\(Int(appState.customization.recognitionTimeoutSeconds)) s"),
                        position: custom.recognitionTimeoutSeconds,
                        range: 6...24,
                        step: 2,
                        icon: "timer"
                    )
                    SettingsRow("HUD Position", icon: "rectangle.topthird.inset.filled") {
                        Picker("HUD Position", selection: custom.recognitionHUDPlacement) {
                            ForEach(SongRecognitionHUDPlacement.allCases) { pos in
                                Text(pos.label).tag(pos)
                            }
                        }
                        .controlSize(.regular)
                        .tint(.white)
                    }
                    SettingsToggle("Pause Playback While Listening", icon: "pause.circle", isOn: custom.recognitionPauseMusic)
                    SettingsToggle("Resume Playback If No Match", icon: "play.circle", isOn: custom.recognitionResumeOnNoMatch)
                    SettingsToggle("Auto-Copy Matched Title & Artist", icon: "doc.on.doc", isOn: custom.recognitionAutoCopy)
                }
            }
        }
    }
}

/// Live opaque preview stage showing how Notch Player looks with the user's current customization.
private struct NotchPreviewCard: View {
    @Environment(AppState.self) private var appState

    private var custom: FeatureCustomizationStore { appState.customization }

    var body: some View {
        let bottomRadius = CGFloat(custom.notchCornerRadius)
        let attachesTop = custom.notchDisplayMode != .alwaysUnderMenuBar
        let pillShape = UnevenRoundedRectangle(
            topLeadingRadius: attachesTop ? 0 : min(14, bottomRadius),
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: attachesTop ? 0 : min(14, bottomRadius),
            style: .continuous
        )
        let sampleTitle = appState.engine.currentTrack?.title ?? "Swallow the glass!"
        let sampleArtist = appState.engine.currentTrack?.artistDisplay ?? "beach scum"

        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous)
                .fill(RushTheme.stageBackdrop)

            // Simulated macOS menu bar strip
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "apple.logo")
                    Text("KresMusic").fontWeight(.semibold)
                    Text("Playback").foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
                HStack(spacing: 8) {
                    Image(systemName: "wifi")
                    Text("9:41").monospacedDigit()
                }
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.76))
            .padding(.horizontal, 14)
            .frame(height: 24)
            .background(Color.white.opacity(0.06))

            // Simulated Notch pill
            HStack(spacing: 9) {
                if appState.notchShowsArtwork {
                    ArtworkImage(url: appState.engine.currentTrack?.mediumArtworkURL, cornerRadius: 5, targetSize: 20)
                        .frame(width: 20, height: 20)
                }

                if custom.notchRestingStyle != .minimalEqualizer {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: custom.notchRestingStyle == .lyricsAndArtwork && appState.notchShowsLyrics
                             ? "See all the scars, you live inside of them"
                             : "\(sampleTitle) · \(sampleArtist)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if custom.notchShowsTranslation && custom.notchRestingStyle == .lyricsAndArtwork && appState.notchShowsLyrics {
                            Text("Live lyric translation preview")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                    }
                }

                if appState.notchShowsEqualizer {
                    HStack(alignment: .center, spacing: 2) {
                        Capsule().fill(appState.accent).frame(width: 2.5, height: 9)
                        Capsule().fill(appState.accent).frame(width: 2.5, height: 13)
                        Capsule().fill(appState.accent.opacity(0.8)).frame(width: 2.5, height: 7)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                switch custom.notchSurfaceStyle {
                case .pureBlack:
                    pillShape.fill(Color.black)
                case .liquidGlass:
                    pillShape
                        .fill(Color.white.opacity(0.14))
                        .overlay(pillShape.fill(appState.accent.opacity(0.16)))
                }
            }
            .overlay {
                pillShape.strokeBorder(.white.opacity(custom.notchSurfaceStyle == .pureBlack ? 0.12 : 0.24), lineWidth: RushTheme.hairlineWidth)
            }
            .padding(.top, attachesTop ? 0 : 28)
            .opacity(appState.isNotchPlayerEnabled ? 1.0 : 0.45)
        }
        .frame(height: 96)
        .clipShape(RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous))
        .rushHairlineBorder(RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Live opaque preview stage showing Desktop & Wallpaper Lyrics typography, color, shadow, and placement.
private struct DesktopLyricsPreviewCard: View {
    @Environment(AppState.self) private var appState

    private var settings: DesktopLyricsSettings { appState.desktopLyricsSettings }

    private var previewColor: Color {
        switch settings.colorMode {
        case .white: .white
        case .songColor: appState.accent
        case .warmGold: Color(red: 1.0, green: 0.89, blue: 0.65)
        case .iceBlue: Color(red: 0.76, green: 0.91, blue: 1.0)
        case .softMint: Color(red: 0.72, green: 0.96, blue: 0.84)
        case .rose: Color(red: 1.0, green: 0.76, blue: 0.84)
        }
    }

    private var secondLinePreview: String? {
        switch settings.secondLineMode {
        case .none: nil
        case .nextLine: "Swallow the glass, then break it all away"
        case .translation: "มองเห็นรอยแผลทั้งหมดที่เธออาศัยอยู่ข้างใน"
        case .reading: "shī ōru za sukāzu"
        }
    }

    var body: some View {
        let previewFontSize = min(max(CGFloat(settings.fontSize) * 0.56, 15), 28)
        let shadowRadius = settings.shadowStrength.radius * 0.7
        let shadowOpacity = settings.shadowStrength.opacity

        ZStack {
            RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous)
                .fill(RushTheme.stageBackdrop)

            if settings.placement == .wallpaper {
                // Subtle desktop icon silhouettes sitting ABOVE wallpaper lyrics
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.14)).frame(width: 22, height: 22)
                        RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.14)).frame(width: 22, height: 22)
                    }
                    .padding(.trailing, 16)
                }
            }

            VStack(alignment: settings.textAlignment.horizontalAlignment, spacing: 4) {
                Text("See all the scars, you live inside of them")
                    .font(.system(size: previewFontSize, weight: settings.fontWeight.swiftUIWeight, design: settings.fontDesign.swiftUIDesign))
                    .foregroundStyle(previewColor)
                    .multilineTextAlignment(settings.textAlignment.swiftUITextAlignment)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, y: 1.5)

                if let secondLinePreview {
                    Text(verbatim: secondLinePreview)
                        .font(.system(size: max(11.5, previewFontSize * 0.62), weight: .semibold, design: settings.fontDesign.swiftUIDesign))
                        .foregroundStyle(previewColor.opacity(0.66))
                        .multilineTextAlignment(settings.textAlignment.swiftUITextAlignment)
                        .lineLimit(1)
                        .shadow(color: .black.opacity(shadowOpacity * 0.8), radius: shadowRadius * 0.6, y: 1)
                }
            }
            .opacity(settings.textOpacity)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: settings.placement == .wallpaper ? .infinity : nil, alignment: Alignment(horizontal: settings.textAlignment.horizontalAlignment, vertical: .center))
            .background {
                if settings.placement == .floatingGlass {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(.white.opacity(0.18), lineWidth: RushTheme.hairlineWidth)
                        }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 108)
        .clipShape(RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous))
        .rushHairlineBorder(RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Privacy

struct PrivacySettings: View {
    @Environment(AppState.self) private var appState
    let historyMessage: LocalizedStringKey?
    let onClearHistory: () -> Void

    private var keptHere: LocalizedStringKey {
        SystemDevice.isTouch ? "Kept only on this device, for Replay" : "Kept only on this Mac, for Replay"
    }

    var body: some View {
        @Bindable var state = appState

        SettingsGroup(footer: "Private Session pauses listening history and scrobbling on this Mac.") {
            SettingsToggle(
                "Private Session",
                icon: "eye.slash",
                help: "Pause listening history and scrobbling",
                isOn: $state.isPrivateSession
            )
            SettingsToggle(
                "Strict Private Session",
                icon: "hand.raised",
                help: "Block external lyrics lookups during Private Session",
                isOn: $state.hidesLyricsLookups
            )
        }

        SettingsGroup {
            SettingsRow("Listening History", subtitle: historyMessage, icon: "clock.arrow.circlepath") {
                Button("Clear…", role: .destructive, action: onClearHistory)
            }
        }
    }
}

// MARK: - Phone Remote

struct RemoteSettings: View {
    @Environment(AppState.self) private var appState
    /// A pairing code is offered only while its picture is scrolled into sight.
    @State private var isCodeInSight = false

    var body: some View {
        @Bindable var state = appState

        SettingsGroup {
            SettingsToggle(
                "Remote Control",
                icon: "iphone",
                help: "Local server on port 26369",
                isOn: $state.remoteServerEnabled
            )
            if state.remoteServerEnabled {
                SettingsToggle(
                    "Allow Phones on My Wi-Fi",
                    icon: "wifi",
                    isOn: $state.remoteServerAllowLAN
                )
            }
        }

        if state.remoteServerEnabled {
            if state.remoteServerAllowLAN {
                connectGroup
            } else {
                SettingsGroup {
                    SettingsRow("Open the Remote on This Mac", subtitle: "\(state.remoteAddress)", icon: "link") {
                        Button("Copy Link") { Clipboard.copy(state.remoteAddress) }
                    }
                }
            }
        }

        if !state.pairedPhones.isEmpty {
            SettingsGroup("Paired Phones") {
                ForEach(state.pairedPhones) { phone in
                    SettingsRow("\(phone.name)", subtitle: "Paired \(phone.pairedAt.formatted(date: .abbreviated, time: .shortened))", icon: "iphone") {
                        Button("Remove", role: .destructive) { appState.removePhone(phone) }
                    }
                }
            }
        }

        if AppFeature.party.isAvailable() {
            SettingsGroup(
                "Party Mode",
                footer: "Guests scan a QR code on the same Wi-Fi to queue songs without controlling playback."
            ) {
                SettingsRow(
                    "Create or Join a Party",
                    icon: "party.popper.fill"
                ) {
                    Button("Open Party Mode") {
                        appState.navigate(to: .party)
                        AppWindow.show()
                    }
                    .buttonStyle(.rushProminent)
                }
            }
        }
    }

    private var connectGroup: some View {
        SettingsGroup("Connect a Phone") {
            HStack(spacing: 18) {
                Group {
                    if let link = appState.pairingLink {
                        QRCodeView(text: link)
                    } else {
                        Text("Connect this Mac to Wi-Fi first")
                            .font(.kres(12))
                            .foregroundStyle(.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: 128, height: 128)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Scan this with your phone's camera")
                        .font(.kres(14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Your phone must be on the same Wi-Fi. Each code works once and changes every 2 minutes.")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .onScrollVisibilityChange(threshold: 0.2) { isCodeInSight = $0 }
            .task(id: isCodeInSight) {
                if isCodeInSight { await appState.offerPairingCodes() }
            }

            SettingsRow("No camera? Use the PIN", subtitle: "Open \(appState.remoteAddress) on your phone", icon: "key") {
                HStack(spacing: 10) {
                    Text(verbatim: appState.remotePairingToken)
                        .font(.kres(15, weight: .bold, design: .monospaced))
                        .foregroundStyle(appState.accent)
                        .textSelection(.enabled)
                        .accessibilityLabel("Pairing PIN")
                        .accessibilityValue(appState.remotePairingToken)
                    Button("New PIN") { appState.regenerateRemoteToken() }
                }
            }
        }
    }
}

// MARK: - Connections

struct ConnectionSettings: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        if AppFeature.discord.isAvailable() {
            let resolvedId = DiscordAppConfig.resolvedApplicationId(userOverride: state.discordAppId)
            let statusSubtitle: LocalizedStringKey = if resolvedId == nil {
                "Application ID needed"
            } else if state.discordConnected {
                "Connected"
            } else {
                "Not detected"
            }
            SettingsGroup("Discord") {
                SettingsToggle("Show My Music on Discord", icon: "gamecontroller", help: "Share your currently playing track on Discord", isOn: $state.discordEnabled)
                if state.discordEnabled {
                    SettingsRow("Discord on This Mac", subtitle: statusSubtitle) {
                        Button("Check") { Task { await state.refreshDiscordStatus() } }
                    }
                    SettingsRow("Status Header", subtitle: "What appears after Listening to") {
                        Picker("", selection: $state.discordStatusDisplay) {
                            Text("KresMusic").tag(DiscordStatusDisplay.appName)
                            Text("Artist").tag(DiscordStatusDisplay.artist)
                            Text("Song Title").tag(DiscordStatusDisplay.songTitle)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                    }
                    if DiscordAppConfig.hasBundledDefault {
                        DisclosureGroup("Custom Application ID (Optional)") {
                            SettingsField("Discord Application ID", text: $state.discordAppId, kind: .number)
                                .padding(.top, 6)
                        }
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.68))
                    } else {
                        SettingsField("Discord Application ID", text: $state.discordAppId, kind: .number)
                    }
                }
            }
        }

        SettingsGroup("ListenBrainz") {
            SettingsToggle("Send What I Play to ListenBrainz", icon: "ear", isOn: $state.listenBrainzEnabled)
            if state.listenBrainzEnabled {
                SettingsField("User Token", text: $state.listenBrainzToken, isSecret: true)
            }
        }

        LastFmSettings()
    }
}

private struct LastFmSettings: View {
    @Environment(AppState.self) private var appState
    @State private var username = ""
    @State private var password = ""
    @State private var status: Text?
    @State private var isSigningIn = false

    var body: some View {
        @Bindable var state = appState

        SettingsGroup("Last.fm") {
            SettingsToggle("Send What I Play to Last.fm", icon: "radio", isOn: $state.lastFmEnabled)
            if !state.lastFmSessionKey.isEmpty {
                SettingsRow("Signed in as \(state.lastFmUsername)") {
                    Button("Sign Out", role: .destructive) {
                        state.lastFmSessionKey = ""
                        state.lastFmUsername = ""
                    }
                }
            } else if state.lastFmEnabled {
                VStack(spacing: 10) {
                    FieldRow {
                        SettingsField("Last.fm API Key", text: $state.lastFmApiKey)
                        SettingsField("Last.fm Shared Secret", text: $state.lastFmApiSecret, isSecret: true)
                    }
                    FieldRow {
                        SettingsField("Username", text: $username)
                        SettingsField("Password", text: $password, isSecret: true)
                        Button("Sign In", action: signIn)
                            .buttonStyle(.rushProminent)
                            .disabled(!canSignIn)
                    }
                }
            }
            if let status {
                status
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.62))
            }
        }

        SubsonicSettingsGroup()
    }

    private var canSignIn: Bool {
        !isSigningIn && !password.isEmpty && [username, appState.lastFmApiKey, appState.lastFmApiSecret]
            .allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func signIn() {
        isSigningIn = true
        Task {
            defer { isSigningIn = false }
            do {
                let session = try await ScrobbleService.shared.signInLastFm(
                    username: username,
                    password: password,
                    apiKey: appState.lastFmApiKey,
                    secret: appState.lastFmApiSecret
                )
                appState.lastFmUsername = session.name
                appState.lastFmSessionKey = session.sessionKey
                password = ""
                status = nil
            } catch {
                status = Text(verbatim: error.localizedDescription)
            }
        }
    }
}

// MARK: - Network

struct NetworkSettings: View {
    @State private var core = RustCoreBridge.shared
    @State private var password = ""

    var body: some View {
        SettingsGroup(footer: "Applies to sign-in and playback traffic. HLS-only streams bypass the proxy.") {
            SettingsRow("Proxy", icon: "network") {
                Picker("Proxy", selection: $core.proxyProtocol) {
                    Text("Off").tag(FfiProxyProtocol.off)
                    Text(verbatim: "HTTP").tag(FfiProxyProtocol.http)
                    Text(verbatim: "SOCKS5").tag(FfiProxyProtocol.socks5)
                }
                .pickerStyle(.segmented)
                .controlSize(.regular)
            }

            if core.proxyProtocol != .off {
                VStack(alignment: .leading, spacing: 10) {
                    FieldRow {
                        SettingsField("Host", text: $core.proxyHost, kind: .address)
                        SettingsField("Port", text: $core.proxyPort, kind: .number)
                            .frame(width: 96)
                    }
                    FieldRow {
                        SettingsField("Username (optional)", text: $core.proxyUsername)
                        SettingsField(core.proxyHasPassword ? "Password saved locally" : "Password (optional)", text: $password, isSecret: true)
                    }
                    Text("Songs that are only offered as HLS won't play through a proxy.")
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }

            HStack(spacing: 8) {
                Button("Test Connection") { core.testProxy(passwordOverride: password.isEmpty ? nil : password) }
                    .disabled(core.isTestingProxy)
                if core.proxyHasPassword && core.proxyProtocol != .off {
                    Button("Clear Password", role: .destructive) {
                        password = ""
                        core.saveProxy(newPassword: nil, clearPassword: true)
                    }
                }
                Spacer()
                Button("Save") {
                    core.saveProxy(newPassword: password.isEmpty ? nil : password)
                    password = ""
                }
                .buttonStyle(.rushProminent)
            }
            .controlSize(.small)

            if !core.proxyTestStatus.isEmpty {
                HStack(spacing: 8) {
                    if core.isTestingProxy {
                        ProgressView().controlSize(.small)
                    } else if let worked = core.proxyTestOK {
                        Image(systemName: worked ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(worked ? .green : .orange)
                    }
                    Text(verbatim: core.proxyTestStatus)
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.62))
                }
            }
        }

        // A test of the old choice says nothing about the new one.
        .onChange(of: core.proxyProtocol) { core.proxyTestStatus = "" }

        if core.coreStatus.hasPrefix("Rust core init failed") {
            Text(verbatim: core.coreStatus)
                .font(.kres(11))
                .foregroundStyle(.white.opacity(0.62))
                .textSelection(.enabled)
                .padding(.horizontal, 14)
        }
    }
}
