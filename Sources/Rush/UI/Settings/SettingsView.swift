import RushCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var filterQuery = ""
    @State private var lastFmUserInput = ""
    @State private var lastFmPassInput = ""
    @State private var lastFmStatus = ""

    private func matches(_ keywords: String...) -> Bool {
        let trimmed = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return keywords.contains { $0.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        @Bindable var state = appState
        @Bindable var engine = appState.engine

        VStack(spacing: 0) {
            // BitChord-1.8 Settings Header + Search Filter
            HStack(spacing: 12) {
                Text("Settings")
                    .font(RushTheme.pageTitle(24))
                    .foregroundStyle(.white)

                Spacer()

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(RushTheme.secondaryText)
                    TextField("Search settings…", text: $filterQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                    if !filterQuery.isEmpty {
                        Button {
                            filterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(RushTheme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(width: 240)
                .rushElevatedCard(cornerRadius: 10)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)

            RushHairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if matches("account", "google", "youtube", "channel", "sign in", "sign out", "brand") {
                        settingsSection("Account & Channels") {
                            accountSection(state: state)
                        }
                    }

                    if matches("audio", "quality", "crossfade", "gapless", "loudness", "normalization", "playback", "bitrate") {
                        settingsSection("Playback & Audio") {
                            playbackSection(engine: engine)
                        }
                    }

                    if matches("lyrics", "offset", "timing", "source", "betterlyrics", "lrclib", "lrc.red") {
                        settingsSection("Lyrics") {
                            lyricsSection(state: state)
                        }
                    }

                    if matches("appearance", "accessibility", "reduce motion", "reduce transparency", "glass") {
                        settingsSection("Appearance & Accessibility") {
                            appearanceSection(state: state)
                        }
                    }

                    if matches("discord", "listenbrainz", "last.fm", "scrobble", "integrations", "presence") {
                        settingsSection("Integrations") {
                            integrationsSection(state: state)
                        }
                    }
                }
                .frame(maxWidth: 720)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(RushTheme.baseBackground)
        .frame(width: 640, height: 560)
    }

    private func settingsSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RushTheme.secondaryText)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .rushElevatedCard(cornerRadius: 14)
        }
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
                    }
                    .buttonStyle(.glassProminent)
                    .tint(RushTheme.playingAccent)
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
                                        .foregroundStyle(RushTheme.playingAccent)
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
                        .font(.system(size: 11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                Picker("Streaming Quality", selection: $bindableEngine.audioQuality) {
                    ForEach(AudioQuality.allCases, id: \.self) { q in
                        Text(q.label).tag(q)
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
                Slider(value: $bindableEngine.crossfadeSeconds, in: 0...12, step: 1)
            }
            .padding(14)

            RushHairline()

            Toggle(isOn: $bindableEngine.loudnessNormalization) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Loudness Normalization")
                        .font(.system(size: 13, weight: .medium))
                    Text("Target -14 LUFS across tracks")
                        .font(.system(size: 11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
            }
            .toggleStyle(.switch)
            .padding(14)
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
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.glass)
                    }
                }
                Slider(value: $bindableState.defaultLyricsOffsetSeconds, in: -5...5, step: 0.2)
            }
            .padding(14)

            RushHairline()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Provider Chain")
                        .font(.system(size: 13, weight: .medium))
                    Text("BetterLyrics (TTML) → lrc.red → LRCLIB → YouTube Music")
                        .font(.system(size: 11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
                Spacer()
                if let doc = state.currentLyrics {
                    Text("Active: \(doc.source.rawValue)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(RushTheme.playingAccent)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder
    private func appearanceSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Glass: Clear to Tinted")
                            .font(.system(size: 13, weight: .medium))
                        Text("Adjusts Liquid Glass density across bars, drawers, and controls")
                            .font(.system(size: 11))
                            .foregroundStyle(RushTheme.secondaryText)
                    }
                    Spacer()
                    Text("\(Int((bindableState.glassTintLevel * 100).rounded()))%")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(RushTheme.secondaryText)
                    if abs(bindableState.glassTintLevel - RustGlassMaterial.defaultGlassTint) > 0.02 {
                        Button("Reset") {
                            bindableState.glassTintLevel = RustGlassMaterial.defaultGlassTint
                        }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                }

                RustGlassDropletSlider(
                    value: $bindableState.glassTintLevel,
                    range: 0.0...1.0,
                    scale: 1.0,
                    accent: bindableState.palette.accent,
                    reduceTransparencyOverride: bindableState.reduceTransparencyOverride,
                    reduceMotionOverride: bindableState.reduceMotionOverride
                )
            }
            .padding(14)

            RushHairline()

            Toggle(isOn: $bindableState.reduceTransparencyOverride) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reduce Transparency")
                        .font(.system(size: 13, weight: .medium))
                    Text("Use solid elevated fills on sidebars, bars, and controls")
                        .font(.system(size: 11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
            }
            .toggleStyle(.switch)
            .padding(14)

            RushHairline()

            Toggle(isOn: $bindableState.reduceMotionOverride) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reduce Motion")
                        .font(.system(size: 13, weight: .medium))
                    Text("Replace spring transitions and lyric blur/lift with clean fades")
                        .font(.system(size: 11))
                        .foregroundStyle(RushTheme.secondaryText)
                }
            }
            .toggleStyle(.switch)
            .padding(14)
        }
    }

    @ViewBuilder
    private func integrationsSection(state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Discord Rich Presence (Local IPC)", isOn: $bindableState.discordEnabled)
                    .toggleStyle(.switch)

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
                    .controlSize(.small)
                }

                TextField("Discord Application ID", text: $bindableState.discordAppId)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(14)

            RushHairline()

            VStack(alignment: .leading, spacing: 10) {
                Toggle("ListenBrainz Scrobbling", isOn: $bindableState.listenBrainzEnabled)
                    .toggleStyle(.switch)
                SecureField("User Token", text: $bindableState.listenBrainzToken)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(14)

            RushHairline()

            VStack(alignment: .leading, spacing: 10) {
                Toggle("Last.fm Scrobbling", isOn: $bindableState.lastFmEnabled)
                    .toggleStyle(.switch)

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
                    TextField("Last.fm API Key", text: $bindableState.lastFmApiKey)
                        .textFieldStyle(.roundedBorder)
                    SecureField("Last.fm Shared Secret", text: $bindableState.lastFmApiSecret)
                        .textFieldStyle(.roundedBorder)
                    TextField("Username", text: $lastFmUserInput)
                        .textFieldStyle(.roundedBorder)
                    SecureField("Password", text: $lastFmPassInput)
                        .textFieldStyle(.roundedBorder)
                    Button("Sign In to Last.fm") {
                        Task {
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
                    .buttonStyle(.glass)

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
}
