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

// MARK: - 36 Unique Animated Motion Infographics (3 distinct visuals per guide)

private struct GuideMotionArtwork: View {
    let topic: GuideTopic
    let time: TimeInterval
    let step: Int
    let accent: Color
    let reduceMotion: Bool

    var body: some View {
        let phase = reduceMotion ? 0.55 : (time.truncatingRemainder(dividingBy: 3.4) / 3.4)
        let wave = reduceMotion ? 0.6 : (sin(time * 2.5) * 0.5 + 0.5)

        ZStack {
            RadialGradient(
                colors: [accent.opacity(0.22 + wave * 0.08), accent.opacity(0.0)],
                center: .center,
                startRadius: 4,
                endRadius: 96
            )
            .frame(width: 192, height: 192)

            switch topic {
            case .signInImport: signInScene(phase: phase, wave: wave)
            case .shortcuts: shortcutsScene(phase: phase, wave: wave)
            case .partyMode: partyScene(phase: phase, wave: wave)
            case .tvKaraoke: tvScene(wave: wave)
            case .karaokeStudio: karaokeScene(phase: phase, wave: wave)
            case .dolbyAtmos: atmosScene(phase: phase, wave: wave)
            case .audioLabsBass: audioLabsScene(phase: phase, wave: wave)
            case .lyricsTranslation: lyricsScene(phase: phase, wave: wave)
            case .visualsPet: visualsScene(phase: phase, wave: wave)
            case .lockScreenReplay: lockScreenScene(phase: phase, wave: wave)
            case .phoneRemote: phoneRemoteScene(phase: phase, wave: wave)
            case .connectBackup: connectScene(phase: phase, wave: wave)
            }
        }
    }

    // 1. Sign In & Import (3 steps)
    @ViewBuilder
    private func signInScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            HStack(spacing: 24) {
                badgeTile("person.crop.circle.fill", label: "Google", highlighted: true)
                transferDots(phase: phase)
                VStack(spacing: 8) {
                    statusChip("Synced", icon: "checkmark.circle.fill", color: .green, active: wave > 0.35)
                    Text("Likes & Playlists")
                        .font(.kres(10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                }
            }
        case 1:
            let sample = "open.spotify.com/playlist/…"
            let typed = String(sample.prefix(max(4, Int(Double(sample.count) * (reduceMotion ? 1 : min(1, phase * 1.4))))))
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    pillBadge("Spotify", accent: .green)
                    pillBadge("Apple Music", accent: .pink)
                }
                HStack(spacing: 8) {
                    Image(systemName: "link").font(.system(size: 12)).foregroundStyle(accent)
                    Text(verbatim: typed).font(.kres(11, weight: .medium, design: .monospaced)).foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("Import").font(.kres(10, weight: .bold)).foregroundStyle(.black).padding(.horizontal, 8).padding(.vertical, 3).background(accent, in: Capsule())
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(width: 280)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.45), lineWidth: RushTheme.hairlineWidth))
            }
        default:
            HStack(spacing: 26) {
                VStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        let lit = Int(phase * 3) == i
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 4).fill(lit ? accent : .white.opacity(0.25)).frame(width: 18, height: 18)
                            RoundedRectangle(cornerRadius: 3).fill(.white.opacity(lit ? 0.9 : 0.35)).frame(width: 90, height: 7)
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(lit ? .green : .white.opacity(0.2))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                    }
                }
                ZStack {
                    Circle().stroke(.white.opacity(0.14), lineWidth: 6).frame(width: 64, height: 64)
                    Circle().trim(from: 0, to: reduceMotion ? 1 : min(1, phase * 1.25))
                        .stroke(accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 64, height: 64)
                    Text(verbatim: "\(Int((reduceMotion ? 1 : min(1, phase * 1.25)) * 100))%")
                        .font(.kres(13, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
        }
    }

    // 2. Shortcuts & Controls (3 steps)
    @ViewBuilder
    private func shortcutsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    keyCap("←", active: Int(phase * 3) == 0)
                    keyCap("Space", active: Int(phase * 3) == 1, width: 92)
                    keyCap("→", active: Int(phase * 3) == 2)
                }
                HStack(spacing: 8) {
                    Image(systemName: Int(phase * 3) == 1 ? "pause.fill" : "play.fill").foregroundStyle(accent)
                    Text(Int(phase * 3) == 0 ? "Previous Track" : (Int(phase * 3) == 1 ? "Play / Pause" : "Next Track"))
                        .font(.kres(11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                }
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(.white.opacity(0.08), in: Capsule())
            }
        case 1:
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Text("Play / Pause").font(.kres(12.5, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    keyCap(wave > 0.5 ? "⌥ Space" : "Recording…", active: wave > 0.5, width: 104)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(width: 268)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.5), lineWidth: RushTheme.hairlineWidth))
                Text("Press any key combination").font(.kres(10.5)).foregroundStyle(.white.opacity(0.6))
            }
        default:
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(accent)
                    Text("Quick Jump").font(.kres(12, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    keyCap("⌘K", active: true, width: 42)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .frame(width: 230)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                ForEach(Array(["Home", "Karaoke", "Party Mode"].enumerated()), id: \.offset) { idx, label in
                    let sel = Int(phase * 3) % 3 == idx
                    HStack {
                        Text(label).font(.kres(11.5, weight: sel ? .bold : .medium)).foregroundStyle(sel ? .white : .white.opacity(0.55))
                        Spacer()
                        if sel { Image(systemName: "return").font(.system(size: 10)).foregroundStyle(accent) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .frame(width: 230)
                    .background(sel ? accent.opacity(0.24) : Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    // 3. Party Mode & QR (3 steps)
    @ViewBuilder
    private func partyScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            HStack(spacing: 24) {
                VStack(spacing: 8) {
                    pillBadge("Create Party", accent: accent)
                    statusChip("Live", icon: "circle.fill", color: .green, active: true)
                }
                transferDots(phase: phase)
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(.white).frame(width: 82, height: 82)
                    Image(systemName: "qrcode").font(.system(size: 62)).foregroundStyle(.black)
                }
                .scaleEffect(0.95 + wave * 0.06)
            }
        case 1:
            HStack(spacing: 20) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08)).frame(width: 62, height: 102)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.3), lineWidth: 1.2))
                    VStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill").font(.system(size: 20)).foregroundStyle(accent)
                        Text(verbatim: "🔥").font(.system(size: 16)).offset(y: -CGFloat(wave) * 8)
                    }
                }
                transferDots(phase: phase)
                VStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        HStack(spacing: 6) {
                            Circle().fill(accent.opacity(0.8)).frame(width: 10, height: 10)
                            RoundedRectangle(cornerRadius: 3).fill(.white.opacity(i == 0 ? 0.88 : 0.4)).frame(width: 88, height: 7)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        default:
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "person.fill").foregroundStyle(accent)
                    Text("Guest DJ").font(.kres(12, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    togglePill("Allow Remote", on: wave > 0.35)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(width: 268)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                VStack(spacing: 6) {
                    HStack {
                        RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.75)).frame(width: 110, height: 7)
                        Spacer()
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.red.opacity(0.85))
                        Image(systemName: "line.2.horizontal").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .frame(width: 268)
                    .background(accent.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
                    .offset(y: reduceMotion ? 0 : (wave > 0.5 ? -3 : 3))
                }
            }
        }
    }

    // 4. Smart TV thumbnail (full 3-step guide opens TVKaraokeGuideView)
    private func tvScene(wave: Double) -> some View {
        HStack(spacing: 22) {
            RoundedRectangle(cornerRadius: 12)
                .fill(.white.opacity(0.08))
                .frame(width: 168, height: 96)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.6), lineWidth: 1.5))
                .overlay {
                    VStack(spacing: 6) {
                        Text("/tv").font(.kres(12, weight: .bold, design: .monospaced)).foregroundStyle(accent)
                        RoundedRectangle(cornerRadius: 3).fill(.white).frame(width: 96, height: 8)
                        RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.35)).frame(width: 72, height: 6)
                    }
                }
            keyCap("OK", active: wave > 0.45, width: 52)
        }
    }

    // 5. Karaoke Studio (3 steps)
    @ViewBuilder
    private func karaokeScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(0..<9, id: \.self) { i in
                        let isCenter = (3...5).contains(i)
                        let base = 18 + abs(sin(time * 3.6 + Double(i) * 0.7)) * 34
                        let h = isCenter ? (reduceMotion ? 10 : base * (1.0 - wave * 0.72)) : base
                        RoundedRectangle(cornerRadius: 3)
                            .fill(isCenter ? Color.white.opacity(0.32) : accent)
                            .frame(width: 8, height: reduceMotion ? (isCenter ? 10 : 32) : h)
                    }
                }
                .frame(height: 54)
                togglePill("Quieter Vocals", on: wave > 0.3)
            }
        case 1:
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    ForEach(-2...2, id: \.self) { k in
                        let sel = (reduceMotion ? 1 : (Int(phase * 5) - 2)) == k
                        Text(verbatim: k > 0 ? "+\(k)" : "\(k)")
                            .font(.kres(13, weight: .bold))
                            .foregroundStyle(sel ? .black : .white.opacity(0.65))
                            .frame(width: 38, height: 38)
                            .background(sel ? accent : Color.white.opacity(0.08), in: Circle())
                            .scaleEffect(sel ? 1.12 : 1.0)
                    }
                }
                pillBadge("Smooth Pitch Shift", accent: accent)
            }
        default:
            HStack(spacing: 28) {
                VStack(spacing: 8) {
                    pillBadge("Singer 1", accent: wave > 0.5 ? accent : .white.opacity(0.4))
                    pillBadge("Singer 2", accent: wave <= 0.5 ? accent : .white.opacity(0.4))
                }
                ZStack {
                    Circle().stroke(.white.opacity(0.14), lineWidth: 7).frame(width: 78, height: 78)
                    Circle().trim(from: 0, to: 0.85 + wave * 0.12)
                        .stroke(Color.green, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 78, height: 78)
                    VStack(spacing: 0) {
                        Text(verbatim: "\(reduceMotion ? 96 : 88 + Int(wave * 9))")
                            .font(.kres(20, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("Score").font(.kres(9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
        }
    }

    // 6. Dolby Atmos & Spatial (3 steps)
    @ViewBuilder
    private func atmosScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let p = (phase + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    Circle()
                        .stroke(accent.opacity((1.0 - p) * 0.65), lineWidth: 2)
                        .frame(width: 52 + CGFloat(p) * 128, height: 52 + CGFloat(p) * 128)
                }
                Image(systemName: "headphones").font(.system(size: 38, weight: .semibold)).foregroundStyle(.white)
                pillBadge("Spatial Audio", accent: accent).offset(y: 66)
            }
        case 1:
            HStack(spacing: 14) {
                badgeTile("waveform", label: "Atmos", highlighted: true)
                transferDots(phase: phase)
                VStack(spacing: 4) {
                    Text("DSP Bypassed").font(.kres(10, weight: .bold)).foregroundStyle(.green)
                    RoundedRectangle(cornerRadius: 4).fill(Color.green.opacity(0.2)).frame(width: 82, height: 22)
                        .overlay(Text("Direct").font(.kres(10, weight: .bold)).foregroundStyle(.white))
                }
                transferDots(phase: phase)
                badgeTile("hifispeaker.fill", label: "Output", highlighted: true)
            }
        default:
            let idx = reduceMotion ? 0 : Int(phase * 3) % 3
            VStack(spacing: 14) {
                HStack(spacing: 4) {
                    ForEach(Array(["Automatic", "Always On", "Off"].enumerated()), id: \.offset) { i, title in
                        Text(title)
                            .font(.kres(11.5, weight: .bold))
                            .foregroundStyle(idx == i ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(idx == i ? accent : Color.clear, in: Capsule())
                    }
                }
                .padding(4)
                .background(.white.opacity(0.08), in: Capsule())
                Text("Settings → Playback").font(.kres(11)).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    // 7. AutoEq & Feel the Bass (3 steps)
    @ViewBuilder
    private func audioLabsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 12) {
                badgeTile("headphones", label: "AutoEq Target", highlighted: true)
                HStack(spacing: 6) {
                    ForEach(0..<9, id: \.self) { i in
                        let target = [24, 34, 28, 18, 22, 32, 38, 26, 20][i]
                        RoundedRectangle(cornerRadius: 3)
                            .fill(accent)
                            .frame(width: 12, height: CGFloat(target) * (0.7 + wave * 0.35))
                    }
                }
                .frame(height: 44)
            }
        case 1:
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    ForEach(0..<5, id: \.self) { i in
                        let pos = sin(time * 2.8 + Double(i) * 1.1) * 18
                        ZStack {
                            Capsule().fill(.white.opacity(0.14)).frame(width: 5, height: 64)
                            Circle().fill(accent).frame(width: 14, height: 14).offset(y: reduceMotion ? CGFloat(i - 2) * 8 : CGFloat(pos))
                        }
                    }
                }
                pillBadge("EQ · Bass · Speed · Timer", accent: accent)
            }
        default:
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    let p = (phase + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(accent.opacity((1 - p) * 0.65), lineWidth: 2)
                        .frame(width: 110 + CGFloat(p) * 90, height: 66 + CGFloat(p) * 56)
                }
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.10))
                    .frame(width: 128, height: 76)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.3), lineWidth: 1.2))
                    .overlay(Text("Trackpad Bass").font(.kres(11, weight: .bold)).foregroundStyle(.white))
            }
        }
    }

    // 8. Lyrics & Translation (3 steps)
    @ViewBuilder
    private func lyricsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 10) {
                Text("Tonight we sing along").font(.kres(12, weight: .semibold)).foregroundStyle(RushTheme.tertiaryText)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Text("Every word lights up live")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(RushTheme.tertiaryText)
                        Text("Every word lights up live")
                            .font(.kres(18, weight: .bold))
                            .foregroundStyle(.white)
                            .mask(alignment: .leading) {
                                Rectangle().frame(width: geo.size.width * (reduceMotion ? 0.7 : min(1, phase * 1.15)))
                            }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(width: 240, height: 26)
                Text("Right on the beat").font(.kres(12, weight: .semibold)).foregroundStyle(RushTheme.tertiaryText)
            }
        case 1:
            VStack(spacing: 8) {
                Text("Under the neon lights").font(.kres(17, weight: .bold)).foregroundStyle(.white)
                Text("Beneath the glowing city sky")
                    .font(.kres(12.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .opacity(0.75 + wave * 0.25)
                pillBadge("Translation + Pronunciation", accent: accent)
            }
        default:
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.06))
                    .frame(width: 250, height: 118)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.18), lineWidth: RushTheme.hairlineWidth))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 5) {
                            Circle().fill(.red.opacity(0.7)).frame(width: 7, height: 7)
                            Circle().fill(.yellow.opacity(0.7)).frame(width: 7, height: 7)
                            Circle().fill(.green.opacity(0.7)).frame(width: 7, height: 7)
                        }
                        .padding(10)
                    }
                Text("Floating Desktop Lyrics")
                    .font(.kres(12.5, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(accent.opacity(0.3), in: Capsule())
                    .overlay(Capsule().stroke(accent, lineWidth: RushTheme.hairlineWidth))
                    .offset(y: reduceMotion ? 6 : CGFloat(wave * 10 - 5))
            }
        }
    }

    // 9. Turntable & Desktop Pet (3 steps)
    @ViewBuilder
    private func visualsScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.85))
                    .frame(width: 108, height: 108)
                    .overlay(Circle().stroke(accent.opacity(0.55), lineWidth: 2.5))
                    .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1).padding(14))
                    .overlay(Circle().fill(accent).frame(width: 28, height: 28))
                    .overlay(Circle().fill(.black).frame(width: 7, height: 7))
                    .rotationEffect(.degrees(reduceMotion ? 0 : time * 54))
                Capsule()
                    .fill(.white.opacity(0.85))
                    .frame(width: 5, height: 62)
                    .rotationEffect(.degrees(-28), anchor: .top)
                    .offset(x: 42, y: -12)
            }
        case 1:
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<10, id: \.self) { i in
                    let h = 14 + abs(sin(time * 3.8 + Double(i) * 0.65)) * 54
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [accent, .white.opacity(0.8)], startPoint: .bottom, endPoint: .top))
                        .frame(width: 12, height: reduceMotion ? 34 : h)
                }
            }
            .frame(height: 76)
        default:
            ZStack {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(accent)
                    .offset(y: reduceMotion ? 0 : -CGFloat(wave) * 18)
                Text(verbatim: "♪")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: 44, y: reduceMotion ? -20 : -CGFloat(wave) * 28 - 10)
                    .opacity(0.5 + wave * 0.5)
                Text(verbatim: "♫")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(accent)
                    .offset(x: -44, y: reduceMotion ? -14 : -CGFloat(1 - wave) * 24 - 8)
            }
        }
    }

    // 10. Lock Screen & Replay (3 steps)
    @ViewBuilder
    private func lockScreenScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            RoundedRectangle(cornerRadius: 16)
                .fill(.white.opacity(0.08))
                .frame(width: 96, height: 132)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.28), lineWidth: 1.2))
                .overlay {
                    VStack(spacing: 8) {
                        Text("09:41").font(.kres(18, weight: .bold)).foregroundStyle(.white)
                        RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.75)).frame(width: 56, height: 56)
                        HStack(spacing: 10) {
                            Image(systemName: "backward.fill").font(.system(size: 9))
                            Image(systemName: "pause.fill").font(.system(size: 11))
                            Image(systemName: "forward.fill").font(.system(size: 9))
                        }
                        .foregroundStyle(.white.opacity(0.9))
                    }
                }
        case 1:
            VStack(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(0..<5, id: \.self) { i in
                        let base: [CGFloat] = [28, 44, 72, 52, 38]
                        RoundedRectangle(cornerRadius: 5)
                            .fill(i == 2 ? accent : accent.opacity(0.45))
                            .frame(width: 22, height: base[i] * (0.75 + wave * 0.28))
                    }
                }
                .frame(height: 82)
                Text("Top Artists & Habits").font(.kres(11, weight: .semibold)).foregroundStyle(.white.opacity(0.78))
            }
        default:
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [accent.opacity(0.38), Color.black.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 170, height: 112)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.6), lineWidth: 1.2))
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: "music.note").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                        Text("Artist Card").font(.kres(13, weight: .bold)).foregroundStyle(.white)
                        pillBadge("Share", accent: accent)
                    }
                }
                .rotationEffect(.degrees(reduceMotion ? 0 : (wave - 0.5) * 6))
        }
    }

    // 11. Phone Remote (3 steps)
    @ViewBuilder
    private func phoneRemoteScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            VStack(spacing: 10) {
                togglePill("Remote Control", on: true)
                togglePill("Allow Phones on Wi-Fi", on: wave > 0.35)
            }
        case 1:
            HStack(spacing: 22) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(.white).frame(width: 72, height: 72)
                    Image(systemName: "qrcode").font(.system(size: 54)).foregroundStyle(.black)
                }
                VStack(spacing: 6) {
                    Text("6-Digit PIN").font(.kres(10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.65))
                    HStack(spacing: 4) {
                        ForEach(Array(["4", "8", "2", "9", "1", "3"].enumerated()), id: \.offset) { idx, digit in
                            let lit = reduceMotion ? true : Int(phase * 6) >= idx
                            Text(verbatim: digit)
                                .font(.kres(14, weight: .bold, design: .monospaced))
                                .foregroundStyle(lit ? .white : .white.opacity(0.3))
                                .frame(width: 22, height: 30)
                                .background(lit ? accent.opacity(0.28) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
        default:
            HStack(spacing: 26) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.09))
                    .frame(width: 64, height: 106)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.3), lineWidth: 1.5))
                    .overlay {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5).fill(accent.opacity(0.8)).frame(width: 34, height: 34)
                            Image(systemName: wave > 0.5 ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 20)).foregroundStyle(.white)
                        }
                    }
                transferDots(phase: phase)
                badgeTile("laptopcomputer", label: "Mac", highlighted: true)
            }
        }
    }

    // 12. Discord & Backup (3 steps)
    @ViewBuilder
    private func connectScene(phase: Double, wave: Double) -> some View {
        switch step {
        case 0:
            HStack(spacing: 18) {
                badgeTile("music.note", label: "KresMusic", highlighted: true)
                transferDots(phase: phase)
                HStack(spacing: 10) {
                    Image(systemName: "gamecontroller.fill").font(.system(size: 20)).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Listening to").font(.kres(9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                        Text("Crawling").font(.kres(12, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.indigo.opacity(0.55), lineWidth: RushTheme.hairlineWidth))
            }
        case 1:
            HStack(spacing: 22) {
                VStack(spacing: 6) {
                    pillBadge("Last.fm", accent: .red)
                    Text(verbatim: "\(reduceMotion ? 128 : 120 + Int(phase * 10)) scrobbles").font(.kres(10, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.72))
                }
                VStack(spacing: 6) {
                    pillBadge("ListenBrainz", accent: .orange)
                    Text(verbatim: "\(reduceMotion ? 128 : 120 + Int(phase * 10)) synced").font(.kres(10, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.72))
                }
            }
        default:
            HStack(spacing: 20) {
                badgeTile("doc.text.fill", label: "backup.json", highlighted: true)
                transferDots(phase: phase)
                badgeTile("checkmark.seal.fill", label: "Restored", highlighted: wave > 0.4)
            }
        }
    }

    // Shared mini helpers
    private func badgeTile(_ symbol: String, label: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(highlighted ? accent.opacity(0.22) : Color.white.opacity(0.08))
                    .frame(width: 58, height: 58)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(highlighted ? accent : .white.opacity(0.18), lineWidth: RushTheme.hairlineWidth))
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(highlighted ? accent : .white)
            }
            Text(label)
                .font(.kres(10.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.76))
        }
    }

    private func keyCap(_ label: String, active: Bool, width: CGFloat = 46) -> some View {
        Text(verbatim: label)
            .font(.kres(13, weight: .bold))
            .foregroundStyle(active ? .black : .white)
            .frame(width: width, height: 40)
            .background(active ? accent : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.22), lineWidth: RushTheme.hairlineWidth))
            .scaleEffect(active ? 0.95 : 1.0)
    }

    private func transferDots(phase: Double) -> some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { i in
                let lit = Int(phase * 3) % 3 == i
                Circle()
                    .fill(lit ? accent : .white.opacity(0.22))
                    .frame(width: lit ? 9 : 6, height: lit ? 9 : 6)
            }
        }
    }

    private func pillBadge(_ text: String, accent: Color) -> some View {
        Text(verbatim: text)
            .font(.kres(10.5, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(accent.opacity(0.22), in: Capsule())
            .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: RushTheme.hairlineWidth))
    }

    private func statusChip(_ text: String, icon: String, color: Color, active: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11)).foregroundStyle(color)
            Text(text).font(.kres(11, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(color.opacity(active ? 0.22 : 0.08), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(active ? 0.55 : 0.2), lineWidth: RushTheme.hairlineWidth))
    }

    private func togglePill(_ label: String, on: Bool) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.kres(11.5, weight: .semibold)).foregroundStyle(.white)
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule().fill(on ? accent : Color.white.opacity(0.22)).frame(width: 34, height: 18)
                Circle().fill(.white).frame(width: 14, height: 14).padding(2)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.white.opacity(0.08), in: Capsule())
    }
}
