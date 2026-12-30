import AppIntents
import AppKit
import KresShared
import SwiftUI
import WidgetKit

@main
struct KresWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
        KresPlaybackControlWidget()
    }
}

/// Interactive Control Center & Menu Bar toggle introduced with macOS 26 WidgetKit Controls.
struct KresPlaybackControlWidget: ControlWidget {
    static let kind = "com.kresmusic.control.playback"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: PlaybackControlProvider()) { isPlaying in
            ControlWidgetToggle(
                "KresMusic Playback",
                isOn: isPlaying,
                action: TogglePlaybackControlIntent()
            ) { running in
                Label(running ? "Pause" : "Play", systemImage: running ? "pause.fill" : "play.fill")
            }
        }
        .displayName("KresMusic Play/Pause")
        .description("Play or pause the current song from Control Center or the Menu Bar.")
    }
}

struct PlaybackControlProvider: ControlValueProvider {
    typealias Value = Bool

    var previewValue: Bool { true }

    func currentValue() async throws -> Bool {
        NowPlayingSnapshot.load(from: KresWidgetLink.folder)?.isPlaying ?? false
    }
}

struct TogglePlaybackControlIntent: SetValueIntent {
    static let title: LocalizedStringResource = "Toggle KresMusic Playback"
    static let isDiscoverable = false

    @Parameter(title: "Playing")
    var value: Bool

    func perform() async throws -> some IntentResult {
        PlayerCommand.playPause.send()
        return .result()
    }
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: KresWidgetLink.kind, provider: NowPlayingProvider()) { entry in
            NowPlayingWidgetView(entry: entry)
        }
        .configurationDisplayName("Now Playing")
        .description("The current song, with controls.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let song: NowPlayingSnapshot?
    let cover: NSImage?

    static func current() -> NowPlayingEntry {
        let folder = KresWidgetLink.folder
        return NowPlayingEntry(
            date: .now,
            song: NowPlayingSnapshot.load(from: folder),
            cover: NowPlayingSnapshot.cover(in: folder).flatMap(NSImage.init(data:))
        )
    }
}

/// The app reloads the widget whenever the song changes, so there is nothing to schedule.
struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: .now, song: nil, cover: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(.current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: [.current()], policy: .never))
    }
}

// The widget runs in its own process, so its buttons send the app a notification.

struct WidgetPlayPauseIntent: AppIntent {
    static let title: LocalizedStringResource = "Play/Pause"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        PlayerCommand.playPause.send()
        return .result()
    }
}

struct WidgetNextIntent: AppIntent {
    static let title: LocalizedStringResource = "Next Song"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        PlayerCommand.next.send()
        return .result()
    }
}

struct WidgetPreviousIntent: AppIntent {
    static let title: LocalizedStringResource = "Previous Song"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        PlayerCommand.previous.send()
        return .result()
    }
}

private extension PlayerCommand {
    func send() {
        DistributedNotificationCenter.default().postNotificationName(notification, object: nil, deliverImmediately: true)
    }
}

struct NowPlayingWidgetView: View {
    let entry: NowPlayingEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let song = entry.song {
                family == .systemSmall ? AnyView(small(song)) : AnyView(medium(song))
            } else {
                idle
            }
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { background }
    }

    private func small(_ song: NowPlayingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                cover(size: 56)
                Spacer()
                playButton(song)
            }
            Spacer(minLength: 0)
            titles(song, lines: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ song: NowPlayingSnapshot) -> some View {
        HStack(spacing: 14) {
            cover(size: 116)
            VStack(alignment: .leading, spacing: 4) {
                titles(song, lines: 1)
                if let next = song.upNext.first {
                    Text("Next: \(next)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Button(intent: WidgetPreviousIntent()) { icon("backward.fill") }
                        .accessibilityLabel("Previous Song")
                    playButton(song)
                    Button(intent: WidgetNextIntent()) { icon("forward.fill") }
                        .accessibilityLabel("Next Song")
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private var idle: some View {
        VStack(spacing: 8) {
            if let url = Bundle.main.url(forResource: "KresLogoWhite", withExtension: "png"),
               let logo = NSImage(contentsOf: url) {
                Image(nsImage: logo)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                    .opacity(0.88)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 26, weight: .semibold))
            }
            Text("Open KresMusic to play")
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.72))
        }
    }

    private func titles(_ song: NowPlayingSnapshot, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: song.title)
                .font(.system(size: 14, weight: .bold))
                .lineLimit(lines)
            Text(verbatim: song.artist)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
    }

    private func playButton(_ song: NowPlayingSnapshot) -> some View {
        Button(intent: WidgetPlayPauseIntent()) { icon(song.isPlaying ? "pause.fill" : "play.fill") }
            .buttonStyle(.plain)
            .accessibilityLabel(song.isPlaying ? Text("Pause") : Text("Play"))
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14, weight: .bold))
            .frame(width: 32, height: 32)
            .background(.white.opacity(0.22), in: Circle())
    }

    @ViewBuilder
    private func cover(size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
        if let cover = entry.cover {
            Image(nsImage: cover).resizable().scaledToFill().frame(width: size, height: size).clipShape(shape)
        } else {
            shape.fill(.white.opacity(0.16)).frame(width: size, height: size)
                .overlay { Image(systemName: "music.note").font(.system(size: size * 0.34)) }
        }
    }

    private var background: some View {
        ZStack {
            Color(red: 0.16, green: 0.07, blue: 0.11)
            if let cover = entry.cover {
                Image(nsImage: cover).resizable().scaledToFill().blur(radius: 26, opaque: true)
                Color.black.opacity(0.42)
            }
        }
    }
}
