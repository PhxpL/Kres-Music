import RushCore
import SwiftUI

/// Lyrics across the whole window, with the singer turned down.
struct KaraokeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var sysReduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.colorSchemeContrast) private var contrast
    /// Renders its own full-bleed backdrop when shown outside `PartyStage`.
    var showsBackdrop: Bool = true
    /// Set on the big screen of a party, which has its own window.
    var onLeaveStage: (() -> Void)?
    @State private var activeIndex: Int?
    @State private var showsControls = true
    @State private var lastMove = Date()

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }
    private var reduceTransparency: Bool { sysReduceTransparency || appState.reduceTransparencyOverride }

    var body: some View {
        let engine = appState.engine
        ZStack {
            if showsBackdrop {
                ArtworkMeshBackdrop(palette: appState.palette, isPlaying: engine.isPlaying)
                Color.black.opacity(0.35).ignoresSafeArea()
            }

            GeometryReader { proxy in
                lyrics(width: proxy.size.width)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }

            // VoiceOver cannot reach what is faded out, and has no pointer to bring it back with.
            let isShown = showsControls || !engine.isPlaying || isVoiceOverOn
            VStack {
                heading(isShown: isShown)
                Spacer()
                controlDock(engine: engine)
                    .opacity(isShown ? 1 : 0)
            }
            .padding(.horizontal, 32)
            .padding(.top, 44)
            .padding(.bottom, 26)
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
                if AppFeature.karaokeScore.isAvailable(), appState.extras.karaokeDuet {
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
        let bgFontSize = max(16, (isActive ? fontSize * 0.42 : fontSize * 0.34).rounded())
        VStack(alignment: .center, spacing: line.isBackgroundOnly ? 0 : max(2, fontSize * 0.08)) {
            if !line.isBackgroundOnly {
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
                        .foregroundStyle(.white.opacity(contrast == .increased ? 0.75 : 0.56))
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                        .multilineTextAlignment(.center)
                }
            }

            if let bg = line.displayBackgroundText {
                // Same small, thin, parenthesis-free backing vocal system used in the main lyrics view.
                Text(verbatim: bg)
                    .font(.system(size: bgFontSize, weight: isActive ? .regular : .light))
                    .foregroundStyle(.white.opacity(
                        isActive
                            ? (contrast == .increased ? 0.88 : 0.70)
                            : (contrast == .increased ? 0.68 : 0.44)
                    ))
                    .shadow(color: .black.opacity(0.30), radius: 4, y: 1)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func heading(isShown: Bool) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                ArtworkImage(url: appState.engine.currentTrack?.mediumArtworkURL, cornerRadius: 10, targetSize: 44)
                    .frame(width: 44, height: 44)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.white.opacity(0.14), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: appState.engine.currentTrack?.title ?? "")
                        .font(.kres(17, weight: .bold))
                    Text(verbatim: appState.engine.currentTrack?.artistDisplay ?? "")
                        .font(.kres(13, weight: .medium))
                        .opacity(0.72)
                }
            }
            .foregroundStyle(.white)
            .lineLimit(SystemDevice.isTouch ? 2 : 1)
            .opacity(isShown ? 1 : 0)
            Spacer()
            Button {
                if let onLeaveStage { return onLeaveStage() }
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) { appState.stopKaraoke() }
            } label: {
                Label("Leave Karaoke", systemImage: "xmark")
                    .font(.kres(13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.12), in: Capsule())
                    .overlay {
                        Capsule().stroke(.white.opacity(0.16), lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .help("Leave Karaoke")
            // The way out is always there on a touch screen.
            .opacity(isShown || SystemDevice.isTouch ? 1 : 0)
        }
    }

    private func controlDock(engine: DualDeckAudioEngine) -> some View {
        VStack(spacing: 12) {
            if AppFeature.karaokeScore.isAvailable() {
                SingingControls()
                Divider().overlay(.white.opacity(0.12))
            }
            controls(engine: engine)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .fixedSize(horizontal: false, vertical: true)
        .rustGlassMaterial(
            .regular,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous),
            tint: appState.palette.subtleGlassTint,
            interactive: false,
            reduceTransparency: reduceTransparency,
            castsShadow: true
        )
    }

    private func controls(engine: DualDeckAudioEngine) -> some View {
        @Bindable var engine = engine
        let buttons = HStack(spacing: 12) {
            Button("Previous", systemImage: "backward.fill") { engine.previous() }
                .labelStyle(.iconOnly)
                .buttonStyle(.rushIcon)
                .controlSize(.large)
            Button {
                engine.togglePlayPause()
            } label: {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 42, height: 42)
                    .background(.white, in: Circle())
                    .shadow(color: .black.opacity(0.24), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")
            Button("Next", systemImage: "forward.fill") { engine.next() }
                .labelStyle(.iconOnly)
                .buttonStyle(.rushIcon)
                .controlSize(.large)
            Button("Start Over", systemImage: "arrow.counterclockwise") { engine.seek(to: 0) }
                .labelStyle(.iconOnly)
                .buttonStyle(.rushIcon)
                .controlSize(.large)
        }
        let vocals = Toggle("Quieter Vocals", isOn: $engine.dspSettings.reducesVocals)
            .toggleStyle(.switch)
            .labelStyle(.titleAndIcon)
            .fixedSize()
            .font(.kres(13, weight: .medium))
            .foregroundStyle(.white)
            .accessibilityLabel("Quieter Vocals")
            .help("Turns down what is in the middle of the mix. How well it works depends on the song.")
        // One row where it fits, and the switch on its own row on a phone.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                buttons
                vocals.padding(.leading, 8)
            }
            VStack(spacing: 12) {
                buttons
                vocals
            }
        }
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
