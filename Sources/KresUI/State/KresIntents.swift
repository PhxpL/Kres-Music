import AppIntents
import RushCore

// What Siri, Shortcuts and Spotlight can do with the app.

struct PlayPauseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play/Pause"
    static let description = IntentDescription("Plays or pauses the current song.")

    @MainActor
    func perform() async throws -> some IntentResult {
        guard AppState.shared.engine.currentTrack != nil else { throw IntentFailure.nothingPlaying }
        AppState.shared.engine.togglePlayPause()
        return .result()
    }
}

struct NextSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Next Song"
    static let description = IntentDescription("Skips to the next song.")

    @MainActor
    func perform() async throws -> some IntentResult {
        guard AppState.shared.engine.currentTrack != nil else { throw IntentFailure.nothingPlaying }
        AppState.shared.engine.next()
        return .result()
    }
}

struct PreviousSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Previous Song"
    static let description = IntentDescription("Goes back to the previous song.")

    @MainActor
    func perform() async throws -> some IntentResult {
        guard AppState.shared.engine.currentTrack != nil else { throw IntentFailure.nothingPlaying }
        AppState.shared.engine.previous()
        return .result()
    }
}

struct PlaySongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play a Song"
    static let description = IntentDescription("Finds a song on YouTube Music and plays it.")
    static var parameterSummary: some ParameterSummary { Summary("Play \(\.$song)") }

    @Parameter(title: "Song", requestValueDialog: "Which song?")
    var song: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let track = try await InnerTubeClient.shared.search(query: song, filter: .songs).tracks.first else {
            throw IntentFailure.notFound
        }
        AppState.shared.engine.play(track: track)
        return .result(dialog: "Playing \(track.title) by \(track.artistDisplay)")
    }
}

struct CurrentSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Current Song"
    static let description = IntentDescription("Tells which song is playing.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let track = AppState.shared.engine.currentTrack else { throw IntentFailure.nothingPlaying }
        return .result(value: "\(track.title) – \(track.artistDisplay)", dialog: "\(track.title) by \(track.artistDisplay)")
    }
}

struct LikeSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Like Current Song"
    static let description = IntentDescription("Adds the current song to your liked music.")

    @MainActor
    func perform() async throws -> some IntentResult {
        let appState = AppState.shared
        guard let track = appState.engine.currentTrack else { throw IntentFailure.nothingPlaying }
        guard appState.isSignedIn else { throw IntentFailure.notSignedIn }
        if !appState.isTrackLiked(track.id) { appState.toggleLike(track: track) }
        return .result()
    }
}

struct PrivateSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Private Session"
    static let description = IntentDescription("Turns the Private Session on or off.")
    static var parameterSummary: some ParameterSummary { Summary("Turn Private Session \(\.$isOn)") }

    @Parameter(title: "Private Session", default: true)
    var isOn: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.isPrivateSession = isOn
        return .result()
    }
}

#if os(macOS)
struct DesktopLyricsIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Desktop Lyrics"
    static let description = IntentDescription("Shows or hides the lyrics floating over other windows.")
    static var parameterSummary: some ParameterSummary { Summary("Turn Desktop Lyrics \(\.$isOn)") }

    @Parameter(title: "Desktop Lyrics", default: true)
    var isOn: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        AppState.shared.isDesktopLyricsVisible = isOn
        return .result()
    }
}
#endif

enum IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    case nothingPlaying, notFound, notSignedIn

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .nothingPlaying: "Nothing is playing in KresMusic."
        case .notFound: "No song was found with that name."
        case .notSignedIn: "Sign in to KresMusic first."
        }
    }
}

struct KresShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlaySongIntent(),
            phrases: ["Play a song on \(.applicationName)", "Play something on \(.applicationName)"],
            shortTitle: "Play a Song", systemImageName: "music.note"
        )
        AppShortcut(
            intent: PlayPauseIntent(),
            phrases: ["Pause \(.applicationName)", "Resume \(.applicationName)", "Play or pause \(.applicationName)"],
            shortTitle: "Play/Pause", systemImageName: "playpause.fill"
        )
        AppShortcut(
            intent: NextSongIntent(),
            phrases: ["Next song on \(.applicationName)", "Skip this song on \(.applicationName)"],
            shortTitle: "Next Song", systemImageName: "forward.fill"
        )
        AppShortcut(
            intent: CurrentSongIntent(),
            phrases: ["What's playing on \(.applicationName)", "What song is this on \(.applicationName)"],
            shortTitle: "Get Current Song", systemImageName: "waveform"
        )
        AppShortcut(
            intent: LikeSongIntent(),
            phrases: ["Like this song on \(.applicationName)"],
            shortTitle: "Like Current Song", systemImageName: "heart.fill"
        )
        #if os(macOS)
        AppShortcut(
            intent: DesktopLyricsIntent(),
            phrases: ["Show lyrics from \(.applicationName)"],
            shortTitle: "Set Desktop Lyrics", systemImageName: "quote.bubble"
        )
        #endif
    }
}
