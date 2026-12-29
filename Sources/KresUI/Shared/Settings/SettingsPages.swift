import UniformTypeIdentifiers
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

// MARK: - General

struct GeneralSettings: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openURL) private var openURL
    var resetMessage: LocalizedStringKey?
    var onResetSettings: () -> Void = {}
    var onResetAllAppData: () -> Void = {}
    @State private var language = AppLanguage.chosen
    @State private var isChecking = false
    @State private var updateMessage: LocalizedStringKey?
    @State private var backupMessage: String?

    private static let languageAtLaunch = AppLanguage.chosen

    var body: some View {
        @Bindable var state = appState
        @Bindable var custom = appState.customization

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

        SettingsGroup("Language") {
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
            SettingsGroup("System Controls") {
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

        PowerAndDataSettingsGroup()

        SettingsGroup("Home & Content") {
            SettingsToggle("Hide Category Chips", icon: "tag", isOn: $custom.hideCategoryChips)
            SettingsToggle("Hide Top Picks for You", icon: "rectangle.portrait", isOn: $custom.hideTopPicks)
            SettingsToggle("Hide Recents", icon: "clock", isOn: $custom.hideRecents)
            SettingsToggle("Hide Find Your Mood", icon: "sparkles", isOn: $custom.hideFindYourMood)
            SettingsToggle("Hide Videos from Home", icon: "video.slash", isOn: $custom.hideVideosFromHome)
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

        SettingsGroup("Reset") {
            SettingsRow(
                "Reset Settings",
                subtitle: resetMessage,
                icon: "arrow.counterclockwise",
                help: "Restores preferences to defaults while keeping accounts, playlists, history, and downloads"
            ) {
                Button("Reset…", action: onResetSettings)
            }
            SettingsRow(
                "Reset All App Data",
                icon: "trash",
                help: "Signs out all accounts, resets preferences, wipes caches, and clears listening history"
            ) {
                Button("Reset All…", role: .destructive, action: onResetAllAppData)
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
        Task {
            do {
                try await Self.exportBackupAsync(to: url)
                backupMessage = String(localized: "Exported settings to \(url.lastPathComponent)")
            } catch {
                backupMessage = String(localized: "Export failed: \(error.localizedDescription)")
            }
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
        Task {
            do {
                let count = try await Self.importBackupAsync(from: url)
                appState.powerAndData.reload()
                appState.customization.reload()
                backupMessage = String(localized: "Restored \(count) settings — reopen app to apply all")
            } catch {
                backupMessage = String(localized: "Import failed: \(error.localizedDescription)")
            }
        }
        #endif
    }

    @MainActor
    static func exportBackupAsync(to url: URL, from defaults: UserDefaults = .standard) async throws {
        let data = try BackupManager.exportJSON(from: defaults)
        try await Task.detached(priority: .userInitiated) {
            try data.write(to: url, options: .atomic)
        }.value
    }

    @MainActor
    @discardableResult
    static func importBackupAsync(from url: URL, into defaults: UserDefaults = .standard) async throws -> Int {
        let data = try await Task.detached(priority: .userInitiated) {
            try Data(contentsOf: url)
        }.value
        return try BackupManager.importJSON(data, into: defaults)
    }
}

// MARK: - Power & Data

private struct PowerAndDataSettingsGroup: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var power = appState.powerAndData

        SettingsGroup(
            "Power & Data",
            footer: "Battery Saver pauses visualizers, moving covers, and display sleep locks. Data Saver caps audio to 64–96 kbps, stops prefetching, lowers cover resolution, and disables moving covers."
        ) {
            SettingsToggle(
                "Battery Saver",
                subtitle: batterySubtitle,
                icon: "battery.75percent",
                isOn: $power.batterySaverManual
            )
            SettingsToggle(
                "Auto-enable in Low Power Mode",
                icon: "bolt.batteryblock",
                isOn: $power.batterySaverAutoEnabled
            )
            SettingsToggle(
                "Data Saver",
                subtitle: dataSubtitle,
                icon: "antenna.radiowaves.left.and.right",
                isOn: $power.dataSaverManual
            )
            SettingsToggle(
                "Auto-enable on Hotspot",
                icon: "personalhotspot",
                help: "Automatically turns on for Personal Hotspot and Low Data Mode networks",
                isOn: $power.dataSaverAutoEnabled
            )
        }
    }

    private var batterySubtitle: LocalizedStringKey? {
        if appState.powerAndData.isBatterySaverAutoActive {
            return "Active (Low Power Mode)"
        }
        return appState.powerAndData.batterySaverManual ? "Active" : nil
    }

    private var dataSubtitle: LocalizedStringKey? {
        if appState.powerAndData.isDataSaverAutoActive {
            return appState.powerAndData.isNetworkExpensive
                ? "Active (Hotspot detected)"
                : "Active (Low Data Mode)"
        }
        return appState.powerAndData.dataSaverManual ? "Active" : nil
    }
}
