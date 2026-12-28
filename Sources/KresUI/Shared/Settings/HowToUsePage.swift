import SwiftUI

/// Interactive "How to Use" Settings hub featuring 12 guides with 3 unique animated motion-graphic steps each.
struct HowToUsePage: View {
    var onNavigate: (SettingsPage) -> Void = { _ in }
    var onOpenAudioLabs: () -> Void = {}
    var onOpenImport: () -> Void = {}

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    @State private var selectedCategory: GuideCategory = .all
    @State private var selectedGuide: GuideTopic?
    @State private var hoveredGuide: GuideTopic?
    @State private var showTVGuide = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    private var filteredGuides: [GuideTopic] {
        guard selectedCategory != .all else { return GuideTopic.allCases }
        return GuideTopic.allCases.filter { $0.category == selectedCategory }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            filterBar

            LazyVGrid(
                columns: [
                    GridItem(.flexible(minimum: 0), spacing: 12),
                    GridItem(.flexible(minimum: 0), spacing: 12)
                ],
                alignment: .leading,
                spacing: 12
            ) {
                ForEach(filteredGuides) { topic in
                    Button {
                        if topic == .tvKaraoke {
                            showTVGuide = true
                        } else {
                            selectedGuide = topic
                        }
                    } label: {
                        guideCard(topic)
                    }
                    .buttonStyle(RushPressStyle(pressedScale: 0.98))
                    .onHover { isHovering in
                        if isHovering { hoveredGuide = topic }
                        else if hoveredGuide == topic { hoveredGuide = nil }
                    }
                }
            }
        }
        .sheet(item: $selectedGuide) { topic in
            HowToUseDetailSheet(
                topic: topic,
                onTryIt: { performAction(for: topic) }
            )
            .environment(appState)
            .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
        .sheet(isPresented: $showTVGuide) {
            TVKaraokeGuideView(tvLink: appState.partyTVLink)
                .environment(appState)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
        }
    }

    private var filterBar: some View {
        HStack(spacing: 6) {
            ForEach(GuideCategory.allCases) { category in
                let isSelected = selectedCategory == category
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        selectedCategory = category
                    }
                } label: {
                    Text(category.shortTitle)
                        .font(.kres(11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? appState.onAccent : .white.opacity(0.76))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? appState.accentFill : Color.white.opacity(0.06),
                            in: Capsule()
                        )
                        .overlay {
                            if !isSelected {
                                Capsule().stroke(.white.opacity(0.08), lineWidth: RushTheme.hairlineWidth)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func guideCard(_ topic: GuideTopic) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Color.clear anchors the exact column width so scaled artwork never pushes or overlaps neighboring cells.
            let isAnimating = !reduceMotion && hoveredGuide == topic
            Color.clear
                .frame(height: 116)
                .overlay {
                    RoundedRectangle(cornerRadius: RushTheme.radiusMD, style: .continuous)
                        .fill(RushTheme.stageBackdrop)
                }
                .overlay {
                    TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isAnimating)) { context in
                        let t = isAnimating ? context.date.timeIntervalSinceReferenceDate : 1.8
                        GuideMotionArtwork(topic: topic, time: t, step: 0, accent: appState.accent, reduceMotion: !isAnimating)
                            .scaleEffect(0.66)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: RushTheme.radiusMD, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: RushTheme.radiusMD, style: .continuous)
                        .stroke(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
                }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(topic.title)
                        .font(.kres(13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(appState.accent.opacity(0.85))
                }
                Text(topic.summary)
                    .font(.kres(11.5))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(height: 30, alignment: .topLeading)
            }
            .padding(.horizontal, 2)
        }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RushTheme.surfaceSubtle, in: RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous)
                    .stroke(RushTheme.hairline, lineWidth: RushTheme.hairlineWidth)
            }
        .clipped()
        .contentShape(Rectangle())
    }

    private func performAction(for topic: GuideTopic) {
        switch topic {
        case .signInImport: onOpenImport()
        case .shortcuts: onNavigate(.shortcuts)
        case .partyMode, .tvKaraoke, .phoneRemote: onNavigate(.remote)
        case .karaokeStudio, .dolbyAtmos: onNavigate(.playback)
        case .audioLabsBass: onOpenAudioLabs()
        case .lyricsTranslation: onNavigate(.lyrics)
        case .visualsPet: onNavigate(.appearance)
        case .lockScreenReplay: onNavigate(.lockScreen)
        case .connectBackup: onNavigate(.connections)
        }
    }
}

// MARK: - Data Model

enum GuideCategory: String, CaseIterable, Identifiable {
    case all, gettingStarted, partyTV, audio, lyricsFun, connectSystem

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .all: "All"
        case .gettingStarted: "Start"
        case .partyTV: "Party & TV"
        case .audio: "Audio"
        case .lyricsFun: "Lyrics & Fun"
        case .connectSystem: "Connect"
        }
    }

    var title: String {
        switch self {
        case .all: "All"
        case .gettingStarted: "Getting Started"
        case .partyTV: "Party & TV"
        case .audio: "Audio"
        case .lyricsFun: "Lyrics & Fun"
        case .connectSystem: "Connect & System"
        }
    }
}

enum GuideTopic: String, CaseIterable, Identifiable {
    case signInImport
    case shortcuts
    case partyMode
    case tvKaraoke
    case karaokeStudio
    case dolbyAtmos
    case audioLabsBass
    case lyricsTranslation
    case visualsPet
    case lockScreenReplay
    case phoneRemote
    case connectBackup

    var id: String { rawValue }

    var category: GuideCategory {
        switch self {
        case .signInImport, .shortcuts: .gettingStarted
        case .partyMode, .tvKaraoke, .karaokeStudio: .partyTV
        case .dolbyAtmos, .audioLabsBass: .audio
        case .lyricsTranslation, .visualsPet, .lockScreenReplay: .lyricsFun
        case .phoneRemote, .connectBackup: .connectSystem
        }
    }

    var symbol: String {
        switch self {
        case .signInImport: "person.crop.circle.badge.plus"
        case .shortcuts: "keyboard"
        case .partyMode: "party.popper.fill"
        case .tvKaraoke: "tv.badge.wifi"
        case .karaokeStudio: "music.microphone"
        case .dolbyAtmos: "dot.radiowaves.left.and.right"
        case .audioLabsBass: "slider.horizontal.3"
        case .lyricsTranslation: "quote.bubble"
        case .visualsPet: "pawprint.fill"
        case .lockScreenReplay: "lock.display"
        case .phoneRemote: "iphone"
        case .connectBackup: "link"
        }
    }

    var title: String {
        switch self {
        case .signInImport: "Sign In & Import"
        case .shortcuts: "Shortcuts & Controls"
        case .partyMode: "Party Mode & QR"
        case .tvKaraoke: "Smart TV & Apple TV"
        case .karaokeStudio: "Karaoke Studio"
        case .dolbyAtmos: "Dolby Atmos & Spatial"
        case .audioLabsBass: "AutoEq & Feel the Bass"
        case .lyricsTranslation: "Lyrics & Translation"
        case .visualsPet: "Turntable & Desktop Pet"
        case .lockScreenReplay: "Lock Screen & Replay"
        case .phoneRemote: "Phone Remote"
        case .connectBackup: "Discord & Backup"
        }
    }

    var summary: String {
        switch self {
        case .signInImport: "Sign in to YouTube Music and bring playlists from Spotify or Apple Music."
        case .shortcuts: "Play, skip, and adjust volume from anywhere with global hotkeys."
        case .partyMode: "Host a live QR queue, send cheers, and grant temporary DJ control."
        case .tvKaraoke: "Open /tv on any Smart TV browser or AirPlay 2; press OK to toggle menu."
        case .karaokeStudio: "Lower vocals, shift key, sing in duet mode, and track live score."
        case .dolbyAtmos: "Native Spatial Audio passthrough for Atmos and multichannel tracks."
        case .audioLabsBass: "AutoEq headphone profiles plus trackpad haptics synced to bass."
        case .lyricsTranslation: "Word-synced lines, live translation, pronunciation, and desktop lyrics."
        case .visualsPet: "Spinning vinyl cover, beat-reactive visualizer, and dancing desktop pet."
        case .lockScreenReplay: "Live album art lock screen wallpaper, listening habits, and artist cards."
        case .phoneRemote: "Pair your phone with a 6-digit PIN or QR code to control playback."
        case .connectBackup: "Show status on Discord, scrobble to Last.fm, and back up settings."
        }
    }

    var actionLabel: String {
        switch self {
        case .signInImport: "Import Playlists…"
        case .shortcuts: "Open Shortcuts"
        case .partyMode, .tvKaraoke, .phoneRemote: "Open Phone Remote"
        case .karaokeStudio, .dolbyAtmos: "Open Playback"
        case .audioLabsBass: "Open Audio Labs"
        case .lyricsTranslation: "Open Lyrics"
        case .visualsPet: "Open Appearance"
        case .lockScreenReplay: "Open Lock Screen"
        case .connectBackup: "Open Connections"
        }
    }

    var steps: [(short: String, title: String, detail: String)] {
        switch self {
        case .signInImport:
            [
                ("1. Sign In", "Connect your YouTube Music account", "Open Settings → Account to sign in with Google or a session cookie so likes and playlists sync."),
                ("2. Pick Source", "Choose Spotify or Apple Music", "Paste a public playlist link or import albums right from Account → Import."),
                ("3. Matched", "Songs land straight in your library", "KresMusic matches every track automatically and keeps your imported playlists ready to play.")
            ]
        case .shortcuts:
            [
                ("1. Playback", "Instant control from anywhere", "Use global shortcuts for Play/Pause, Next, Previous, and Volume even while using another app."),
                ("2. Customize", "Pick keys that feel natural", "Open Settings → Shortcuts to rebind any hotkey without conflicting with macOS."),
                ("3. Quick Jump", "Navigate fast inside KresMusic", "Switch views, search tracks, and toggle full-screen lyrics effortlessly from the keyboard.")
            ]
        case .partyMode:
            [
                ("1. Start Party", "Open Party Mode in the sidebar", "Click Create Party to generate a live QR code on your Wi-Fi with zero app install for guests."),
                ("2. Guest Queue", "Friends scan, search, and cheer", "Guests can add songs and send emoji cheers without pausing, skipping, or changing volume."),
                ("3. DJ Access", "Grant temporary remote control", "Toggle Allow Remote on any guest to let them reorder (=) or remove (✕) songs in the queue.")
            ]
        case .tvKaraoke:
            [
                ("1. Same Wi-Fi", "Connect Mac & TV to same Wi-Fi", "Keep both devices on the same home network for instant low-latency sync."),
                ("2. Open /tv", "Open the TV link in browser", "Launch the Smart TV browser, enter the /tv link from Party Mode, and press Full Screen."),
                ("3. OK Button", "Toggle menus with your TV remote", "Press OK / Enter / Space on any TV remote to hide or show both controls and QR sidebar.")
            ]
        case .karaokeStudio:
            [
                ("1. Lower Vocals", "Turn down the original singer", "Switch on Quieter Vocals in Karaoke mode to reduce centered vocals in real time."),
                ("2. Shift Key", "Match your comfortable range", "Tap Key − / + to transpose smoothly while keeping tempo natural and tight."),
                ("3. Duet & Score", "Sing with friends for points", "Enable Two Singers to alternate lines and turn on Score for live microphone feedback.")
            ]
        case .dolbyAtmos:
            [
                ("1. Automatic", "Smart passthrough by default", "Automatic selects Dolby Atmos / multichannel streams when available and preserves spatial cues."),
                ("2. Bypass DSP", "Pure native spatial pipeline", "When Atmos plays, KresMusic automatically bypasses stereo taps so spatial positioning stays intact."),
                ("3. Control", "Choose your preferred mode", "Switch between Automatic, Always On, and Off anytime in Settings → Playback.")
            ]
        case .audioLabsBass:
            [
                ("1. AutoEq", "Tuned to your exact headphones", "Pick your headphone model in Audio Labs to apply balanced target correction automatically."),
                ("2. EQ & Speed", "Shape sound with zero clutter", "Adjust multiband EQ, bass boost, pitch/speed, and sleep timer in one floating studio sheet."),
                ("3. Feel Bass", "Sync trackpad haptics to music", "Turn on Feel the Bass to feel kick drums and low-end pulses right through your Mac trackpad.")
            ]
        case .lyricsTranslation:
            [
                ("1. Word Sync", "Follow every syllable live", "Synced lyrics highlight smoothly line by line and word by word in Now Playing and Karaoke."),
                ("2. Translate", "Understand lyrics in your language", "Choose a target language in Settings → Lyrics to show translations and pronunciation guides."),
                ("3. Desktop", "Float lyrics over your workspace", "Pin Desktop Lyrics cleanly above other windows and let clicks pass through while working.")
            ]
        case .visualsPet:
            [
                ("1. Turntable", "Interactive spinning vinyl cover", "Switch Now Playing to Turntable mode for a tactile vinyl sleeve that reacts to playback."),
                ("2. Visualizer", "Beat-reactive bars & glow", "Bring the screen alive with fluid waveforms, spectral bars, and song-matched color palettes."),
                ("3. Desktop Pet", "A companion that dances to beats", "Enable Desktop Pet in Appearance so it hangs out on screen and grooves to every track.")
            ]
        case .lockScreenReplay:
            [
                ("1. Wallpaper", "Live album art on your Lock Screen", "Turn on Music Lock Screen to display dynamic artwork, glass controls, and a clean clock."),
                ("2. Replay", "Track your listening journey", "Open Replay in the sidebar to explore habits, top artists, and Time Machine history."),
                ("3. Share Cards", "Export sleek Artist Cards", "Create shareable cards of your favorite tracks and listening milestones with one click.")
            ]
        case .phoneRemote:
            [
                ("1. Enable", "Turn on Phone Remote in Settings", "Switch on Remote Control and Allow Phones on My Wi-Fi inside Settings → Phone Remote."),
                ("2. Pair Once", "Scan the QR or enter 6-digit PIN", "Your phone receives a private key separate from Party Mode so guests stay safely isolated."),
                ("3. Control", "Full deck in your pocket", "Play, pause, skip, scrub, browse queue, read lyrics, and adjust volume from any phone browser.")
            ]
        case .connectBackup:
            [
                ("1. Discord", "Share what you're listening to", "Toggle Show My Music on Discord in Settings → Connections to update your Rich Presence live."),
                ("2. Scrobble", "Sync Last.fm & ListenBrainz", "Connect your scrobble accounts to keep your cross-app music diary always up to date."),
                ("3. Backup", "Export & restore safely", "Save non-secret preferences as a clean JSON file in Settings → General → Backup and Restore.")
            ]
        }
    }
}

// MARK: - Detail Modal

private struct HowToUseDetailSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    let topic: GuideTopic
    let onTryIt: () -> Void

    @State private var step = 0
    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: topic.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(appState.accent)
                    .frame(width: 38, height: 38)
                    .background(appState.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(topic.title)
                        .font(.kres(18, weight: .bold))
                        .foregroundStyle(.white)
                    Text(topic.category.title)
                        .font(.kres(12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(width: 28, height: 28)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            HStack(spacing: 8) {
                ForEach(0..<topic.steps.count, id: \.self) { index in
                    let active = step == index
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) { step = index }
                    } label: {
                        Text(topic.steps[index].short)
                            .font(.kres(12, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? appState.onAccent : .white.opacity(0.74))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(active ? appState.accentFill : Color.white.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                let t = reduceMotion ? 1.8 : context.date.timeIntervalSinceReferenceDate
                Color.clear
                    .frame(height: 232)
                    .overlay {
                        RoundedRectangle(cornerRadius: RushTheme.radiusLG, style: .continuous)
                            .fill(RushTheme.stageBackdrop)
                    }
                    .overlay {
                        GuideMotionArtwork(topic: topic, time: t, step: step, accent: appState.accent, reduceMotion: reduceMotion)
                            .id(step)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(.white.opacity(0.12), lineWidth: RushTheme.hairlineWidth)
                    }
            }

            VStack(spacing: 6) {
                Text(topic.steps[step].title)
                    .font(.kres(16, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(topic.steps[step].detail)
                    .font(.kres(13))
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 62)

            HStack {
                Button("Back") {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) { step = max(0, step - 1) }
                }
                .buttonStyle(.rush)
                .disabled(step == 0)

                Spacer()

                Button(topic.actionLabel) {
                    dismiss()
                    onTryIt()
                }
                .buttonStyle(.rush)

                if step < topic.steps.count - 1 {
                    Button("Next") {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) { step += 1 }
                    }
                    .buttonStyle(.rushProminent)
                } else {
                    Button("Done") { dismiss() }
                        .buttonStyle(.rushProminent)
                }
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(RushTheme.baseBackground)
        .tint(appState.accent)
        .preferredColorScheme(.dark)
    }
}
