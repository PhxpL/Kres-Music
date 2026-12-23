import AppKit
import RushCore
import SwiftUI

/// Lyrics across the whole window, with the singer turned down.
struct KaraokeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var activeIndex: Int?
    @State private var showsControls = true
    @State private var lastMove = Date()
    /// Set when karaoke made the window full screen, so leaving puts it back.
    @State private var fullScreenWindow: NSWindow?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let engine = appState.engine
        ZStack {
            ArtworkMeshBackdrop(palette: appState.palette, isPlaying: engine.isPlaying)
            Color.black.opacity(0.35).ignoresSafeArea()

            GeometryReader { proxy in
                lyrics(width: proxy.size.width)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }

            VStack {
                heading
                Spacer()
                controls(engine: engine)
            }
            .padding(.horizontal, 32)
            .padding(.top, 44)
            .padding(.bottom, 32)
            .opacity(showsControls || !engine.isPlaying ? 1 : 0)
            .animation(.easeInOut(duration: 0.3), value: showsControls)
        }
        .onContinuousHover { _ in
            lastMove = Date()
            showsControls = true
        }
        .task(id: lastMove) {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { showsControls = false }
        }
        .onAppear(perform: enterFullScreen)
        .onDisappear {
            if let window = fullScreenWindow, window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }

    private func enterFullScreen() {
        guard let window = MainWindow.current,
              !window.styleMask.contains(.fullScreen) else { return }
        fullScreenWindow = window
        window.toggleFullScreen(nil)
    }

    @ViewBuilder
    private func lyrics(width: CGFloat) -> some View {
        if let doc = appState.currentLyrics, doc.isSynced {
            let fontSize = min(84, max(34, width / 17))
            VStack(spacing: fontSize * 0.5) {
                ForEach(shownLines(in: doc), id: \.self) { index in
                    line(doc.lines[index], isActive: index == activeIndex, fontSize: fontSize)
                }
            }
            .frame(maxWidth: width * 0.84)
            .animation(RushMotion.ui(reduceMotion: reduceMotion), value: activeIndex)
            .trackingActiveLine(of: doc, appState: appState, index: $activeIndex)
        } else if appState.isLoadingLyrics {
            ProgressView("Fetching lyrics…")
        } else {
            ContentUnavailableView(
                "No Timed Lyrics",
                systemImage: "music.microphone",
                description: Text("Karaoke needs lyrics with timing, and this song has none. Try another one.")
            )
        }
    }

    /// The line before, the one being sung and the two to come.
    private func shownLines(in doc: LyricDocument) -> [Int] {
        let active = activeIndex ?? -1
        return Array((active - 1)...(active + 2)).filter(doc.lines.indices.contains)
    }

    @ViewBuilder
    private func line(_ line: LyricLine, isActive: Bool, fontSize: CGFloat) -> some View {
        if isActive {
            LiveLyricLine(
                line: line,
                engine: appState.engine,
                offsetSeconds: appState.lyricsOffsetSeconds,
                isPlaying: appState.engine.isPlaying,
                fontSize: fontSize,
                alignment: .center,
                reduceMotion: reduceMotion
            )
        } else if line.alignment == .instrumental {
            InstrumentalDotsView(startMs: line.startMs, endMs: line.endMs, currentMs: 0, isActive: false)
        } else {
            Text(verbatim: line.text)
                .font(.system(size: fontSize * 0.62, weight: .bold))
                .foregroundStyle(.white.opacity(0.4))
                .multilineTextAlignment(.center)
        }
    }

    private var heading: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: appState.engine.currentTrack?.title ?? "")
                    .font(.system(size: 17, weight: .bold))
                Text(verbatim: appState.engine.currentTrack?.artistDisplay ?? "")
                    .font(.system(size: 13, weight: .medium))
                    .opacity(0.72)
            }
            .foregroundStyle(.white)
            .lineLimit(1)
            Spacer()
            Button("Leave Karaoke", systemImage: "xmark") {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.stopKaraoke() }
            }
            .buttonStyle(.rush)
            .help("Leave Karaoke")
        }
    }

    private func controls(engine: DualDeckAudioEngine) -> some View {
        @Bindable var engine = engine
        return HStack(spacing: 14) {
            Button("Previous", systemImage: "backward.fill") { engine.previous() }
            Button(engine.isPlaying ? "Pause" : "Play", systemImage: engine.isPlaying ? "pause.fill" : "play.fill") {
                engine.togglePlayPause()
            }
            Button("Next", systemImage: "forward.fill") { engine.next() }
            Button("Start Over", systemImage: "arrow.counterclockwise") { engine.seek(to: 0) }
            Toggle("Quieter Vocals", isOn: $engine.dspSettings.reducesVocals)
                .toggleStyle(.switch)
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.white)
                .help("Turns down what is in the middle of the mix. How well it works depends on the song.")
                .padding(.leading, 10)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.rushIcon)
        .controlSize(.large)
        .environment(\.layoutDirection, .leftToRight)
    }
}
