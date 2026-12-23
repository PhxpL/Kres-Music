import AppKit
import KresShared
import RushCore
import WidgetKit

/// Keeps the desktop widget showing the current song.
@MainActor
final class WidgetPublisher {
    static let shared = WidgetPublisher()

    private var shown: NowPlayingSnapshot?
    private var hasShown = false
    private var task: Task<Void, Never>?

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            NowPlayingSnapshot.clear(KresWidgetLink.folder)
            WidgetCenter.shared.reloadTimelines(ofKind: KresWidgetLink.kind)
        }
    }

    /// Cheap to call often: nothing happens unless the widget would look different.
    func update(from appState: AppState) {
        let engine = appState.engine
        // A Private Session shows nothing, and leaves nothing on disk.
        let track = appState.isPrivateSession ? nil : engine.currentTrack
        let snapshot = track.map { track in
            NowPlayingSnapshot(
                title: track.title,
                artist: track.artistDisplay,
                isPlaying: engine.isPlaying,
                upNext: engine.queue.dropFirst(engine.currentIndex + 1).prefix(3).map(\.title)
            )
        }
        guard snapshot != shown || !hasShown else { return }
        shown = snapshot
        hasShown = true

        task?.cancel()
        task = Task {
            // Changing songs reports several states in a row.
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            if let snapshot, let track {
                let cover = await Self.cover(of: track)
                guard !Task.isCancelled else { return }
                try? snapshot.save(cover: cover, in: KresWidgetLink.folder)
            } else {
                NowPlayingSnapshot.clear(KresWidgetLink.folder)
            }
            WidgetCenter.shared.reloadTimelines(ofKind: KresWidgetLink.kind)
        }
    }

    private static func cover(of track: Track) async -> Data? {
        guard let image = await ImageCache.shared.image(for: track.mediumArtworkURL ?? track.highResArtworkURL, maxPixelSize: 512),
              let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: pixels).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }
}

/// Does what the widget's buttons ask for.
@MainActor
final class PlayerCommands {
    static let shared = PlayerCommands()
    private var observers: [NSObjectProtocol] = []

    func listen(appState: AppState) {
        guard observers.isEmpty else { return }
        observers = PlayerCommand.allCases.map { command in
            DistributedNotificationCenter.default().addObserver(forName: command.notification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    switch command {
                    case .playPause: appState.engine.togglePlayPause()
                    case .next: appState.engine.next()
                    case .previous: appState.engine.previous()
                    }
                }
            }
        }
    }
}
