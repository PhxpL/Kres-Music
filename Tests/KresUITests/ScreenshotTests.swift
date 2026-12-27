#if os(macOS)
import AppKit
import AVFoundation
import RushCore
import SwiftUI
import Testing
@testable import KresUI

/// Takes the README's pictures of the main window, with songs, covers and lyrics that were made up.
/// It opens a window and plays silence, so it only runs when asked:
/// `KRES_SCREENSHOTS=<folder> swift test --filter ScreenshotTests`
@Suite("README pictures", .enabled(if: ProcessInfo.processInfo.environment["KRES_SCREENSHOTS"] != nil))
@MainActor
struct ScreenshotTests {
    private static let songs: [(title: String, artist: String)] = [
        ("Paper Lanterns", "Sample Artist"), ("Night Ferry", "Example Trio"), ("Second Sunrise", "Example Trio"),
        ("Glasshouse", "Sample Artist"), ("Blue Rooms", "Example Trio"), ("Slow Bloom", "Demo Ensemble"),
        ("Northbound", "Placeholder Club"), ("Kite Weather", "Sample Artist"), ("Low Tide", "Placeholder Club"),
        ("Long Way Home", "Demo Ensemble"), ("Soft Static", "Demo Ensemble"), ("Small Hours", "Placeholder Club")
    ]
    private static let words = [
        "One more song before we go", "Turn the evening up a little", "Hold the note and let it glow",
        "Paper lanterns in the rain", "Every word lands right on time", "Colours melt through the glass",
        "Leave the lights low, stay a while", "Let the whole room sing along"
    ]

    private static func cover(_ title: String) -> URL {
        let name = title.lowercased().replacingOccurrences(of: " ", with: "-")
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("SampleCovers/\(name).webp")
    }

    private static let tracks = songs.map { song in
        Track(
            id: "local:\(song.title)", title: song.title, artists: [ArtistRef(name: song.artist)],
            durationSeconds: 171, artworkURL: cover(song.title)
        )
    }

    private static func albums(_ order: [Int]) -> [HomeItem] {
        order.map { index in
            let song = songs[index]
            return .playlist(PlaylistSummary(
                id: "sample-\(index)", title: song.title, subtitle: song.artist, artworkURL: cover(song.title), isAlbum: true
            ))
        }
    }

    /// A line every four seconds, a word every half second.
    private static let lyrics = LyricDocument(source: .betterLyrics, lines: (0..<42).map { number in
        let start = number * 4000
        let text = words[number % words.count]
        let syllables = text.split(separator: " ").enumerated().map { index, word in
            LyricSyllable(
                id: index, text: String(word), startMs: start + index * 500, endMs: start + index * 500 + 480, trailingSpace: true
            )
        }
        return LyricLine(id: number, startMs: start, endMs: start + 3900, text: text, syllables: syllables)
    })

    private func silence(seconds: Double) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("screenshots-\(UUID().uuidString).caf")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(8000 * seconds)))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)
        return file
    }

    private func take(_ name: String, of window: NSWindow, into folder: URL) throws {
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", "-o", "-l\(window.windowNumber)", folder.appendingPathComponent("\(name).png").path]
        try capture.run()
        capture.waitUntilExit()
        #expect(capture.terminationStatus == 0)
    }

    @Test("Home and the full-screen player")
    func mainWindow() async throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["KRES_SCREENSHOTS"]), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = try silence(seconds: 171)
        defer { try? FileManager.default.removeItem(at: file) }
        LocalFiles.register(Dictionary(uniqueKeysWithValues: Self.tracks.map { ($0.id, file) }))

        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.finishLaunching()
        let state = AppState.shared
        state.movingCoversEnabled = false
        // Otherwise the sidebar offers a release that is older than the pictures.
        state.checksForUpdates = false
        state.recentsAsList = true
        state.nowPlayingPane = .lyrics

        let window = NSWindow(
            contentRect: NSRect(x: 40, y: 40, width: 1500, height: 940),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentViewController = NSHostingController(
            rootView: RootSplitView().environment(state).preferredColorScheme(.dark)
        )
        window.setContentSize(NSSize(width: 1500, height: 940))
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate()
        defer {
            state.engine.stop()
            window.close()
        }

        // The real Home would otherwise arrive later and take the place of the made-up one.
        for _ in 0..<300 where !state.hasLoadedHome { try await Task.sleep(for: .milliseconds(100)) }
        state.homeSections = [
            HomeSection(title: "Quick picks", items: [8, 9, 6, 7, 3, 10, 1, 4, 11, 5, 0, 2].map { .track(Self.tracks[$0]) }),
            HomeSection(title: "Albums for you", items: Self.albums([0, 1, 2, 3, 4, 5, 6, 7])),
            HomeSection(title: "Listen again", items: Self.albums([9, 8, 11, 10, 7, 6, 0, 5]))
        ]
        state.userPlaylists = ["Morning run", "Late study", "Road trip", "Sunday kitchen", "Rainy day"].map {
            PlaylistSummary(id: "sample-\($0)", title: $0)
        }
        state.engine.play(track: Self.tracks[0], inQueue: Self.tracks)
        for _ in 0..<300 where !state.engine.isPlaying || state.isLoadingLyrics { try await Task.sleep(for: .milliseconds(100)) }
        #expect(state.engine.isPlaying)
        state.currentLyrics = Self.lyrics
        state.engine.seek(to: 50)
        try await Task.sleep(for: .seconds(4))
        try take("home", of: window, into: folder)

        state.isNowPlayingExpanded = true
        state.engine.seek(to: 53)
        try await Task.sleep(for: .seconds(4))
        // In the middle of a line, so that a word is half lit.
        state.engine.pause()
        state.engine.seek(to: 57.75)
        try await Task.sleep(for: .seconds(2))
        try take("lyrics", of: window, into: folder)

        state.nowPlayingPane = .cover
        try await Task.sleep(for: .seconds(3))
        try take("cover", of: window, into: folder)
        state.isNowPlayingExpanded = false

        try await takeSearch(state: state, into: folder)
        try await takeLockScreen(state: state, into: folder)
        try await takePro(state: state, into: folder)
    }

    /// Drums and a chord, so that what moves with the sound has something to move to.
    private func beat(seconds: Double) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("screenshots-\(UUID().uuidString).caf")
        let rate = 44_100.0
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * seconds)))
        buffer.frameLength = buffer.frameCapacity
        let samples = try #require(buffer.floatChannelData)[0]
        for index in 0..<Int(buffer.frameLength) {
            let time = Double(index) / rate
            let inBeat = time.truncatingRemainder(dividingBy: 0.5)
            var sound = 0.5 * sin(2 * .pi * 55 * inBeat) * exp(-inBeat * 9)
            for note in [220.0, 277.2, 329.6, 880, 2637] { sound += 0.05 * sin(2 * .pi * note * time) }
            samples[index] = Float(sound)
        }
        try AVAudioFile(forWriting: file, settings: format.settings).write(from: buffer)
        return file
    }

    /// Two years of made-up listening.
    private static var history: [HeardSong] {
        var history: [HeardSong] = []
        for day in 0..<740 where day % 9 != 4 {
            for turn in 0..<(2 + day * 7 % 6) {
                let song = songs[(day * 5 + turn * turn) % songs.count]
                history.append(HeardSong(
                    trackId: song.title, title: song.title, artist: song.artist,
                    startedAt: Date().addingTimeInterval(-Double(day) * 86_400 - Double((turn * 5 + day) % 11) * 3600),
                    seconds: 171, isWhole: (day + turn) % 5 != 0
                ))
            }
        }
        return history
    }

    private func takePro(state: AppState, into folder: URL) async throws {
        let file = try beat(seconds: 60)
        defer { try? FileManager.default.removeItem(at: file) }
        LocalFiles.register(["local:beat": file])
        let song = Track(
            id: "local:beat", title: "Paper Lanterns", artists: [ArtistRef(name: "Sample Artist")],
            durationSeconds: 60, artworkURL: Self.cover("Paper Lanterns")
        )
        let extras = state.extras
        let saved = (extras.visualizer, extras.coverStyle, extras.record, extras.karaokeDuet, extras.isPetVisible, extras.trackpadBass)
        defer {
            (extras.visualizer, extras.coverStyle, extras.record, extras.karaokeDuet, extras.isPetVisible, extras.trackpadBass) = saved
        }
        state.engine.play(track: song, inQueue: [song])
        for _ in 0..<100 where !state.engine.isPlaying { try await Task.sleep(for: .milliseconds(100)) }
        state.currentLyrics = Self.lyrics
        state.nowPlayingPane = .cover
        extras.coverStyle = .turntable
        // With Reduce Motion on, the pictures show no visualizer, as they should.
        print("Reduce Motion: \(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)")
        for (style, record) in [(VisualizerStyle.bars, RecordStyle.black), (.waves, .song), (.glow, .clear)] {
            extras.visualizer = style
            extras.record = record
            try await take(
                "player-\(style.rawValue)", PlayerShot(), size: NSSize(width: 1500, height: 940), state: state, into: folder
            )
        }
        extras.karaokeDuet = true
        // By now the app has looked for this made-up song's lyrics and found none.
        state.currentLyrics = Self.lyrics
        try await take("karaoke-stage", PartyStage(), size: NSSize(width: 1440, height: 810), state: state, into: folder)

        func page(_ content: some View) -> some View {
            VStack(alignment: .leading, spacing: 20) { content }
                .buttonStyle(.rush)
                .padding(24)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(RushTheme.baseBackground)
        }
        let pets = HStack(spacing: 30) {
            ForEach(PetSkin.allCases) { PetPicture(skin: $0, accent: state.accent).frame(width: 150, height: 150) }
        }
        try await take("pets", page(pets), size: NSSize(width: 1140, height: 200), state: state, into: folder)
        let habits = ListeningHabits(Self.history, dayCount: 30, now: Date())
        try await take("replay-habits", page(HabitsPage(habits: habits)), size: NSSize(width: 900, height: 800), state: state, into: folder)
        try await take(
            "replay-time-machine", page(TimeMachinePage(machine: TimeMachine(Self.history, now: Date()))),
            size: NSSize(width: 900, height: 1000), state: state, into: folder
        )
        try await take(
            "replay-artist-cards", page(ArtistCardsPage(cards: ArtistCard.collection(from: Self.history))),
            size: NSSize(width: 900, height: 420), state: state, into: folder
        )
        extras.isPetVisible = true
        extras.trackpadBass = true
        try await take("settings-appearance", page(AppearanceSettings()), size: NSSize(width: 560, height: 980), state: state, into: folder)
        try await take("settings-support", page(SupportPage()), size: NSSize(width: 560, height: 760), state: state, into: folder)
    }

    /// The Search page before anything is typed, in the color of the song.
    private func takeSearch(state: AppState, into folder: URL) async throws {
        let saved = (state.recentSearches, state.searchQuery)
        defer { (state.recentSearches, state.searchQuery) = saved }
        state.recentSearches = Self.songs.prefix(5).map(\.title)
        state.searchQuery = ""
        // GitHub's Macs have Reduce Transparency on, which would show the solid look instead.
        let page = SearchView()
            .background { SongReactiveTranslucentBackdrop() }
            .environment(\._accessibilityReduceTransparency, false)
        try await take("search", page, size: NSSize(width: 1100, height: 700), state: state, into: folder)
    }

    /// Made-up lines in the player and in the side panel. The translation is put in the store, so nothing is asked of Apple or Google.
    @Test("Pronunciation and translation under the lyrics")
    func lyricExtras() async throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["KRES_SCREENSHOTS"]), isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = AppState.shared
        let extras = state.lyricExtras
        let saved = (state.currentLyrics, extras.showsReading, extras.showsTranslation, extras.chosenTarget, extras.staysOnDevice)
        defer {
            state.currentLyrics = saved.0
            extras.showsReading = saved.1
            extras.showsTranslation = saved.2
            extras.chosenTarget = saved.3
            extras.staysOnDevice = saved.4
        }
        let songs = [
            ("japanese", ["君の名前を呼ぶ", "明日へ走っていく", "今日は空が綺麗だね", "一人で東京の夜を歩く"],
             ["ฉันเรียกชื่อของเธอ", "วิ่งไปสู่วันพรุ่งนี้", "วันนี้ท้องฟ้าสวยจังเลยนะ", "เดินคนเดียวในค่ำคืนของโตเกียว"]),
            ("korean", ["사랑해 너를", "같이 걷던 그 길", "괜찮아 울지 마", "좋은 날이 올 거야"],
             ["ฉันรักเธอ", "ถนนที่เราเคยเดินด้วยกัน", "ไม่เป็นไร อย่าร้องไห้", "วันดีๆ จะมาถึง"])
        ]
        extras.chosenTarget = "th"
        extras.staysOnDevice = true
        extras.showsReading = true
        extras.showsTranslation = true
        // Soon after the start the app brings back the last song, which clears the lyrics.
        try await Task.sleep(for: .seconds(3))
        for _ in 0..<100 where state.isLoadingLyrics { try await Task.sleep(for: .milliseconds(100)) }
        for (name, words, meanings) in songs {
            await LyricTranslationStore.shared.save(meanings, of: words, into: "th")
            state.currentLyrics = LyricDocument(source: .betterLyrics, lines: words.enumerated().map { index, text in
                LyricLine(id: index, startMs: index * 4000, endMs: index * 4000 + 3900, text: text)
            })
            for compact in [false, true] {
                // The side panel is 356 points wide and leaves 14 on each side.
                let size = NSSize(width: compact ? 356 : 760, height: 700)
                let view = WordSyncedLyricsView(compact: compact).padding(14)
                    .frame(width: size.width, height: size.height)
                    .background { SongReactiveTranslucentBackdrop() }
                try await take(
                    "lyrics-\(name)-\(compact ? "panel" : "player")", view,
                    size: size, state: state, into: folder
                )
            }
            let shown = extras.lines(for: try #require(state.currentLyrics))
            #expect(shown.map(\.translation) == meanings)
            #expect(shown.allSatisfy { $0.reading != nil })
        }
        let page = VStack(alignment: .leading, spacing: 20) { LyricsSettings() }
            .buttonStyle(.rush)
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
            .background { SongReactiveTranslucentBackdrop() }
        try await take("settings-lyrics", page, size: NSSize(width: 560, height: 560), state: state, into: folder)
    }

    /// The wallpaper as it covers a 14-inch MacBook, and its page in Settings.
    private func takeLockScreen(state: AppState, into folder: URL) async throws {
        let saved = (state.lockScreenStyle, state.lockScreenWallpaper)
        defer {
            AppState.surfaces = nil
            state.lockScreenStyle = saved.0
            state.lockScreenWallpaper = saved.1
        }
        // Settings asks it whether this Mac can do it.
        AppState.surfaces = MacSurfaces()
        state.lockScreenWallpaper = true
        for style in LockScreenStyle.allCases {
            state.lockScreenStyle = style
            try await take(
                "lock-\(style.rawValue)", LockScreenScene(showsControls: true, isSeen: true, hint: "Press any key to unlock"),
                size: NSSize(width: 1512, height: 982), state: state, into: folder
            )
        }
        state.lockScreenStyle = .fullScreen
        let page = VStack(alignment: .leading, spacing: 20) { LockScreenSettings() }
            .buttonStyle(.rush)
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
            .background { SongReactiveTranslucentBackdrop() }
        try await take("settings-lock-screen", page, size: NSSize(width: 560, height: 760), state: state, into: folder)
    }

    private func take(_ name: String, _ view: some View, size: NSSize, state: AppState, into folder: URL) async throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view.environment(state).preferredColorScheme(.dark))
        window.setContentSize(size)
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(for: .seconds(3))
        try take(name, of: window, into: folder)
    }
}

private struct PlayerShot: View {
    @Namespace private var namespace

    var body: some View { ImmersiveNowPlayingView(namespace: namespace, isPulledDown: .constant(false)) }
}
#endif
