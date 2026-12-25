import RushCore
import SwiftUI

/// Lyrics across the whole window, with the singer turned down.
struct KaraokeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.colorSchemeContrast) private var contrast
    /// Set on the big screen of a party, which has its own window.
    var onLeaveStage: (() -> Void)?
    @State private var activeIndex: Int?
    @State private var showsControls = true
    @State private var lastMove = Date()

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

            // VoiceOver cannot reach what is faded out, and has no pointer to bring it back with.
            let isShown = showsControls || !engine.isPlaying || isVoiceOverOn
            VStack {
                heading(isShown: isShown)
                Spacer()
                VStack(spacing: 16) {
                    if AppFeature.karaokeScore.isAvailable() { SingingControls() }
                    controls(engine: engine)
                }
                .opacity(isShown ? 1 : 0)
            }
            .padding(.horizontal, 32)
            .padding(.top, 44)
            .padding(.bottom, 32)
            .animation(RushMotion.ui(reduceMotion: reduceMotion), value: isShown)
        }
        .overlay(alignment: .top) {
            if AppFeature.karaokeScore.isAvailable() {
                SingingScoreView(activeIndex: activeIndex)
                    .padding(.top, 44)
            }
        }
        // A touch screen has no pointer to move, so a tap brings the controls back.
        .contentShape(Rectangle())
        .onTapGesture {
            lastMove = Date()
            showsControls = true
        }
        .onContinuousHover { _ in
            lastMove = Date()
            showsControls = true
        }
        .task(id: lastMove) {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { showsControls = false }
        }
        .modifier(OwnScreen(isStage: onLeaveStage != nil))
    }

    @ViewBuilder
    private func lyrics(width: CGFloat) -> some View {
        if let doc = appState.currentLyrics, doc.isSynced {
            let fontSize = min(84, max(34, width / 17))
            VStack(spacing: fontSize * 0.5) {
                if AppFeature.karaokeScore.isAvailable(), appState.pro.karaokeDuet {
                    SingerName(singer: appState.singing.singer(of: activeIndex ?? 0))
                }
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
            .readableNotice()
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
                offsetSeconds: appState.sungOffsetSeconds,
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
                .foregroundStyle(.white.opacity(contrast == .increased ? 0.7 : 0.5))
                .multilineTextAlignment(.center)
        }
    }

    private func heading(isShown: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: appState.engine.currentTrack?.title ?? "")
                    .font(.kres(17, weight: .bold))
                Text(verbatim: appState.engine.currentTrack?.artistDisplay ?? "")
                    .font(.kres(13, weight: .medium))
                    .opacity(0.72)
            }
            .foregroundStyle(.white)
            .lineLimit(SystemDevice.isTouch ? 2 : 1)
            .opacity(isShown ? 1 : 0)
            Spacer()
            Button("Leave Karaoke", systemImage: "xmark") {
                if let onLeaveStage { return onLeaveStage() }
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.stopKaraoke() }
            }
            .buttonStyle(.rush)
            .help("Leave Karaoke")
            // The way out is always there on a touch screen.
            .opacity(isShown || SystemDevice.isTouch ? 1 : 0)
        }
    }

    private func controls(engine: DualDeckAudioEngine) -> some View {
        @Bindable var engine = engine
        let buttons = Group {
            Button("Previous", systemImage: "backward.fill") { engine.previous() }
            Button(engine.isPlaying ? "Pause" : "Play", systemImage: engine.isPlaying ? "pause.fill" : "play.fill") {
                engine.togglePlayPause()
            }
            Button("Next", systemImage: "forward.fill") { engine.next() }
            Button("Start Over", systemImage: "arrow.counterclockwise") { engine.seek(to: 0) }
        }
        let vocals = Toggle("Quieter Vocals", isOn: $engine.dspSettings.reducesVocals)
            .toggleStyle(.switch)
            .labelStyle(.titleAndIcon)
            .fixedSize()
            .foregroundStyle(.white)
            .accessibilityLabel("Quieter Vocals")
            .help("Turns down what is in the middle of the mix. How well it works depends on the song.")
        // One row where it fits, and the switch on its own row on a phone.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                buttons
                vocals.padding(.leading, 10)
            }
            VStack(spacing: 14) {
                HStack(spacing: 14) { buttons }
                vocals
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.rushIcon)
        .controlSize(.large)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The window of a stage fills its screen by itself.
private struct OwnScreen: ViewModifier {
    let isStage: Bool

    func body(content: Content) -> some View {
        if isStage { content } else { content.fillsScreenWhileShown() }
    }
}
