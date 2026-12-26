import SwiftUI

/// Interactive "How to Use" Settings hub featuring 12 animated motion-infographic guides.
struct HowToUsePage: View {
    var onNavigate: (SettingsPage) -> Void = { _ in }
    var onOpenAudioLabs: () -> Void = {}
    var onOpenImport: () -> Void = {}

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion

    @State private var selectedCategory: GuideCategory = .all
    @State private var selectedGuide: GuideTopic?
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
                columns: [GridItem(.adaptive(minimum: 220), spacing: 12)],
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
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(GuideCategory.allCases) { category in
                    let isSelected = selectedCategory == category
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                            selectedCategory = category
                        }
                    } label: {
                        Text(category.title)
                            .font(.kres(12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? appState.onAccent : .white.opacity(0.76))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                isSelected ? appState.accentFill : Color.white.opacity(0.06),
                                in: Capsule()
                            )
                            .overlay {
                                if !isSelected {
                                    Capsule().stroke(.white.opacity(0.08), lineWidth: 0.75)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func guideCard(_ topic: GuideTopic) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { context in
                let t = reduceMotion ? 1.8 : context.date.timeIntervalSinceReferenceDate
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.10, green: 0.12, blue: 0.16), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    GuideMotionArtwork(topic: topic, time: t, step: 0, accent: appState.accent, reduceMotion: reduceMotion)
                        .scaleEffect(0.72)
                }
                .frame(height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(.white.opacity(0.08), lineWidth: 0.75)
                }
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
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 2)
        }
        .padding(10)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 0.75)
        }
        .contentShape(Rectangle())
    }

    private func performAction(for topic: GuideTopic) {
        switch topic {
        case .signInImport: onOpenImport()
        case .shortcuts: onNavigate(.shortcuts)
        case .partyMode, .tvKaraoke:
            onNavigate(.remote)
        case .karaokeStudio, .dolbyAtmos: onNavigate(.playback)
        case .audioLabsBass: onOpenAudioLabs()
        case .lyricsTranslation: onNavigate(.lyrics)
        case .visualsPet: onNavigate(.appearance)
        case .lockScreenReplay: onNavigate(.lockScreen)
        case .phoneRemote: onNavigate(.remote)
        case .connectBackup: onNavigate(.connections)
        }
    }
}

// MARK: - Data Model

enum GuideCategory: String, CaseIterable, Identifiable {
    case all, gettingStarted, partyTV, audio, lyricsFun, connectSystem

    var id: String { rawValue }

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
        case .partyMode, .tvKaraoke: "Open Phone Remote"
        case .karaokeStudio, .dolbyAtmos: "Open Playback"
        case .audioLabsBass: "Open Audio Labs"
        case .lyricsTranslation: "Open Lyrics"
        case .visualsPet: "Open Appearance"
        case .lockScreenReplay: "Open Lock Screen"
        case .phoneRemote: "Open Phone Remote"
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
                ("3. DJ Access", "Grant temporary remote control", "Toggle Allow Remote on any guest to let them reorder (＝) or remove (✕) songs in the queue.")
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
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.09, green: 0.11, blue: 0.16), Color(red: 0.04, green: 0.05, blue: 0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    GuideMotionArtwork(topic: topic, time: t, step: step, accent: appState.accent, reduceMotion: reduceMotion)
                }
                .frame(height: 224)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        .frame(width: 540)
        .background(RushTheme.baseBackground)
        .tint(appState.accent)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Animated Motion Infographics (12 bespoke lightweight vector scenes)

private struct GuideMotionArtwork: View {
    let topic: GuideTopic
    let time: TimeInterval
    let step: Int
    let accent: Color
    let reduceMotion: Bool

    var body: some View {
        let phase = reduceMotion ? 0.5 : (time.truncatingRemainder(dividingBy: 3.2) / 3.2)
        let wave = reduceMotion ? 0.6 : (sin(time * 2.4) * 0.5 + 0.5)

        ZStack {
            // Ambient glow
            Circle()
                .fill(accent.opacity(0.16 + wave * 0.06))
                .frame(width: 150, height: 150)
                .blur(radius: 36)

            switch topic {
            case .signInImport:
                HStack(spacing: 28) {
                    badgeTile("music.note.list", label: "Spotify / Apple")
                    transferDots(phase: phase, accent: accent)
                    badgeTile("person.crop.circle.fill", label: "KresMusic", highlighted: true)
                }

            case .shortcuts:
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        keyCap("⌘", active: step == 0 || wave > 0.5)
                        keyCap("Space", active: wave > 0.3, width: 88)
                        keyCap("→", active: wave > 0.65)
                    }
                    HStack(spacing: 8) {
                        Circle().fill(accent).frame(width: 8, height: 8)
                            .scaleEffect(0.8 + wave * 0.4)
                        Text(wave > 0.5 ? "Playing · Next Track" : "Paused · Instant Hotkey")
                            .font(.kres(11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }

            case .partyMode:
                HStack(spacing: 26) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(.white).frame(width: 68, height: 68)
                        Image(systemName: "qrcode").font(.system(size: 50)).foregroundStyle(.black)
                    }
                    transferDots(phase: phase, accent: accent)
                    VStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { i in
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 3).fill(accent.opacity(0.8)).frame(width: 16, height: 16)
                                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.25 + (i == Int(phase * 3) % 3 ? 0.5 : 0))).frame(width: 78, height: 8)
                                Text(verbatim: i == 0 ? "🔥" : "≡").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }

            case .tvKaraoke:
                HStack(spacing: 22) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.white.opacity(0.08))
                        .frame(width: 170, height: 96)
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

            case .karaokeStudio:
                VStack(spacing: 14) {
                    HStack(spacing: 6) {
                        ForEach(0..<9, id: \.self) { i in
                            let h = 14 + abs(sin(time * 3.8 + Double(i) * 0.7)) * (i == 4 ? 12 : 34)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(i == 4 ? Color.white.opacity(0.28) : accent)
                                .frame(width: 8, height: reduceMotion ? 26 : h)
                        }
                    }
                    HStack(spacing: 10) {
                        pillBadge("Key +2", accent: accent)
                        pillBadge("Vocals Cut", accent: accent)
                        pillBadge("Score 96", accent: .green)
                    }
                }

            case .dolbyAtmos:
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        let p = (phase + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        Circle()
                            .stroke(accent.opacity((1.0 - p) * 0.6), lineWidth: 2)
                            .frame(width: 48 + CGFloat(p) * 124, height: 48 + CGFloat(p) * 124)
                    }
                    Image(systemName: "headphones")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundStyle(.white)
                }

            case .audioLabsBass:
                VStack(spacing: 12) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(0..<7, id: \.self) { i in
                            let height = 16 + abs(sin(time * 3.0 + Double(i) * 0.9)) * 42
                            RoundedRectangle(cornerRadius: 4)
                                .fill(LinearGradient(colors: [accent, .white.opacity(0.85)], startPoint: .bottom, endPoint: .top))
                                .frame(width: 14, height: reduceMotion ? 32 : height)
                        }
                    }
                    .frame(height: 60)
                    pillBadge("AutoEq + Trackpad Haptics", accent: accent)
                }

            case .lyricsTranslation:
                VStack(spacing: 10) {
                    let active = reduceMotion ? 1 : Int(phase * 3) % 3
                    ForEach(0..<3, id: \.self) { i in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(i == active ? .white : .white.opacity(0.28))
                                .frame(width: i == active ? 190 : 140, height: i == active ? 10 : 7)
                            if i == active {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(accent.opacity(0.8))
                                    .frame(width: 120, height: 5)
                            }
                        }
                    }
                }

            case .visualsPet:
                HStack(spacing: 28) {
                    ZStack {
                        Circle()
                            .fill(Color.black.opacity(0.8))
                            .frame(width: 84, height: 84)
                            .overlay(Circle().stroke(accent.opacity(0.55), lineWidth: 2))
                        Circle().fill(accent).frame(width: 22, height: 22)
                        Circle().fill(.black).frame(width: 6, height: 6)
                    }
                    .rotationEffect(.degrees(reduceMotion ? 0 : time * 48))

                    VStack(spacing: 6) {
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(accent)
                            .offset(y: reduceMotion ? 0 : -CGFloat(wave) * 14)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(.white.opacity(0.25))
                            .frame(width: 56, height: 6)
                    }
                }

            case .lockScreenReplay:
                HStack(spacing: 24) {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.white.opacity(0.08))
                        .frame(width: 78, height: 112)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.25), lineWidth: 1))
                        .overlay {
                            VStack(spacing: 8) {
                                Text("09:41").font(.kres(14, weight: .bold)).foregroundStyle(.white)
                                RoundedRectangle(cornerRadius: 6).fill(accent.opacity(0.7)).frame(width: 44, height: 44)
                                RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.5)).frame(width: 40, height: 5)
                            }
                        }

                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            let h = 24 + CGFloat(i * 12) + CGFloat(wave * 10)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(accent.opacity(0.5 + Double(i) * 0.14))
                                .frame(width: 14, height: h)
                        }
                    }
                }

            case .phoneRemote:
                HStack(spacing: 28) {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(.white.opacity(0.09))
                        .frame(width: 62, height: 104)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.32), lineWidth: 1.5))
                        .overlay {
                            VStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 5).fill(accent.opacity(0.8)).frame(width: 34, height: 34)
                                Image(systemName: wave > 0.5 ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.white)
                            }
                        }
                    transferDots(phase: phase, accent: accent)
                    badgeTile("laptopcomputer", label: "Mac", highlighted: true)
                }

            case .connectBackup:
                HStack(spacing: 22) {
                    badgeTile("gamecontroller.fill", label: "Discord", highlighted: wave > 0.5)
                    badgeTile("waveform.path.ecg", label: "Last.fm")
                    badgeTile("externaldrive.fill.badge.checkmark", label: "JSON", highlighted: wave <= 0.5)
                }
            }
        }
    }

    private func badgeTile(_ symbol: String, label: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(highlighted ? accent.opacity(0.22) : Color.white.opacity(0.08))
                    .frame(width: 58, height: 58)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(highlighted ? accent : .white.opacity(0.18), lineWidth: 1))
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
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.22), lineWidth: 1))
            .scaleEffect(active ? 0.95 : 1.0)
    }

    private func transferDots(phase: Double, accent: Color) -> some View {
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
            .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 0.75))
    }
}
