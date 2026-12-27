#if os(macOS)
import AppKit
import RushCore
import SwiftUI

/// Floating HUD pill for ShazamKit song recognition — fully configurable via Settings › General › Song Recognition.
@MainActor
final class SongRecognitionWindowController {
    static let shared = SongRecognitionWindowController()

    private var panel: NSPanel?
    private let recognizer = SongRecognizer()
    private weak var appState: AppState?
    private var wasPlayingBeforeListen = false

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    func toggle(appState: AppState) {
        if isVisible {
            hide()
        } else {
            showAndListen(appState: appState)
        }
    }

    func showAndListen(appState: AppState) {
        self.appState = appState
        let custom = appState.customization

        if custom.recognitionPauseMusic && appState.engine.isPlaying {
            wasPlayingBeforeListen = true
            appState.engine.togglePlayPause()
        } else {
            wasPlayingBeforeListen = false
        }

        let panel = self.panel ?? makePanel(appState: appState)
        self.panel = panel
        position(panel, placement: custom.recognitionHUDPlacement)
        panel.orderFrontRegardless()
        appState.isSongRecognitionVisible = true
        recognizer.startListening(timeoutSeconds: custom.recognitionTimeoutSeconds)
    }

    func hide(resumePreviousPlayback: Bool = false) {
        recognizer.stopListening()
        panel?.orderOut(nil)
        appState?.isSongRecognitionVisible = false
        let shouldResume = resumePreviousPlayback
            && wasPlayingBeforeListen
            && (appState?.customization.recognitionResumeOnNoMatch ?? true)
        if shouldResume, let appState, !appState.engine.isPlaying {
            appState.engine.togglePlayPause()
        }
        wasPlayingBeforeListen = false
    }

    private func makePanel(appState: AppState) -> NSPanel {
        let contentView = SongRecognitionHUDView(
            recognizer: recognizer,
            onDismiss: { [weak self] resume in self?.hide(resumePreviousPlayback: resume) }
        )
        .environment(appState)
        .preferredColorScheme(.dark)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 150),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.contentView = NSHostingView(rootView: contentView)
        return panel
    }

    private func position(_ panel: NSPanel, placement: SongRecognitionHUDPlacement) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let width: CGFloat = min(390, max(280, visible.width - 32))
        let height: CGFloat = 150
        let x: CGFloat
        let y: CGFloat
        switch placement {
        case .topCenter:
            x = visible.midX - width / 2
            y = max(visible.minY + 16, visible.maxY - height - 56)
        case .topRight:
            x = max(visible.minX + 16, visible.maxX - width - 24)
            y = max(visible.minY + 16, visible.maxY - height - 56)
        case .center:
            x = visible.midX - width / 2
            y = visible.midY - height / 2
        }
        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }
}

private struct SongRecognitionHUDView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Bindable var recognizer: SongRecognizer
    let onDismiss: (Bool) -> Void

    @State private var resolvedTrack: Track?
    @State private var isResolvingTrack = false

    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        VStack(alignment: .leading, spacing: 12) {
            switch recognizer.status {
            case .idle, .listening:
                listeningBody
            case .matched(let song):
                matchedBody(song)
            case .noMatch:
                statusMessageBody(
                    icon: "waveform.slash",
                    title: "Couldn't recognize song",
                    subtitle: "Try holding your Mac closer to the audio source."
                )
            case .failed(let message):
                statusMessageBody(
                    icon: "exclamationmark.triangle.fill",
                    title: "Recognition Unavailable",
                    subtitle: message
                )
            }
        }
        .padding(16)
        .frame(maxWidth: 374)
        .rustGlassMaterial(
            .regular,
            in: shape,
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: recognizer.status) { _, newStatus in
            if case .matched(let song) = newStatus {
                if appState.customization.recognitionAutoCopy {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(song.title) — \(song.artist)", forType: .string)
                }
                resolveTrack(for: song)
            } else {
                resolvedTrack = nil
                isResolvingTrack = false
            }
        }
    }

    private var listeningBody: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(appState.accent.opacity(0.22))
                    .frame(width: 44 + CGFloat(recognizer.inputLevel) * 14, height: 44 + CGFloat(recognizer.inputLevel) * 14)
                    .animation(.easeOut(duration: 0.12), value: recognizer.inputLevel)
                Image(systemName: "shazam.logo.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(appState.accent)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text("Listening…")
                    .font(.kres(15, weight: .bold))
                    .foregroundStyle(.white)
                Text("Identifying song via ShazamKit")
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.68))
            }

            Spacer()

            Button("Cancel") {
                onDismiss(true)
            }
            .buttonStyle(.rush)
            .controlSize(.small)
        }
    }

    private func matchedBody(_ song: RecognizedSong) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ArtworkImage(url: song.artworkURL ?? resolvedTrack?.mediumArtworkURL, cornerRadius: 10, targetSize: 48)
                    .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.kres(14.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.kres(12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    onDismiss(false)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.74))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }

            HStack(spacing: 8) {
                Button {
                    if let track = resolvedTrack {
                        appState.engine.play(track: track)
                        onDismiss(false)
                    } else {
                        appState.updateSearchQuery(song.searchQuery)
                        appState.navigate(to: .search)
                        MainWindow.show()
                        onDismiss(false)
                    }
                } label: {
                    if isResolvingTrack {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Play in KresMusic", systemImage: "play.fill")
                    }
                }
                .buttonStyle(.rushProminent)
                .controlSize(.small)
                .disabled(isResolvingTrack)

                if let track = resolvedTrack {
                    Button {
                        appState.playNext(track)
                        onDismiss(false)
                    } label: {
                        Label("Up Next", systemImage: "text.insert")
                    }
                    .buttonStyle(.rush)
                    .controlSize(.small)
                }

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(song.title) — \(song.artist)", forType: .string)
                    appState.actionNotice = ActionNotice(kind: .copied, songTitle: song.title)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.rush)
                .controlSize(.small)
                .help("Copy Title & Artist")
                .accessibilityLabel("Copy Title & Artist")
            }
        }
    }

    private func statusMessageBody(icon: String, title: LocalizedStringKey, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(.white.opacity(0.78))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.kres(14, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.kres(12))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(2)
            }

            Spacer()

            Button("Try Again") {
                recognizer.startListening(timeoutSeconds: appState.customization.recognitionTimeoutSeconds)
            }
            .buttonStyle(.rushProminent)
            .controlSize(.small)

            Button {
                onDismiss(true)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.74))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    private func resolveTrack(for song: RecognizedSong) {
        isResolvingTrack = true
        resolvedTrack = nil
        let query = song.searchQuery
        let scores = appState.songIndex.scores
        let matchBehavior = appState.customization.recognitionOnMatch
        Task {
            defer { isResolvingTrack = false }
            do {
                let results = try await InnerTubeClient.shared.search(query: query, filter: .songs)
                let ranked = SearchRanking.reordered(results.tracks, for: query, scores: scores)
                resolvedTrack = ranked.first
                if let best = ranked.first {
                    switch matchBehavior {
                    case .showCard:
                        break
                    case .autoPlay:
                        appState.engine.play(track: best)
                        onDismiss(false)
                    case .addToUpNext:
                        appState.playNext(best)
                        onDismiss(false)
                    }
                }
            } catch {
                resolvedTrack = nil
            }
        }
    }
}
#endif
