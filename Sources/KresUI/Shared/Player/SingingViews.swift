import RushCore
import SwiftUI

/// The key, the microphone, two singers and the recording, above the playback buttons of karaoke.
struct SingingControls: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var engine = appState.engine
        @Bindable var pro = appState.pro
        let singing = appState.singing

        VStack(spacing: 10) {
            HStack(spacing: 18) {
                keyControl(engine: engine)
                Toggle("Score", isOn: Binding(
                    get: { singing.isScoring },
                    set: { isOn in
                        pro.karaokeScoring = isOn
                        if isOn { Task { await singing.startMicrophone() } } else { singing.stopMicrophone() }
                    }
                ))
                .help("Gives points for singing along. The sound of the microphone stays on this Mac.")
                Toggle("Two Singers", isOn: $pro.karaokeDuet)
                if singing.isScoring { recordButton(singing) }
            }
            .toggleStyle(.switch)
            .fixedSize()
            .needsPro()

            if let note { Text(note).font(.kres(12)).foregroundStyle(.white.opacity(0.8)) }
        }
        .font(.kres(13, weight: .medium))
        .foregroundStyle(.white)
        .task {
            // Asks again only for someone who has used it before.
            if pro.karaokeScoring { await singing.startMicrophone() }
        }
    }

    private var note: LocalizedStringKey? {
        switch appState.singing.microphone {
        case .on: "Use headphones, so that the microphone hears only you."
        case .refused: "KresMusic may not use the microphone. Allow it in System Settings, under Privacy & Security."
        case .missing: "No microphone was found."
        case .off: nil
        }
    }

    private func keyControl(engine: DualDeckAudioEngine) -> some View {
        let key = engine.dspSettings.keyShift
        return HStack(spacing: 8) {
            Text("Key")
            Button("Lower Key", systemImage: "minus") { engine.dspSettings.keyShift = max(key - 1, -AudioDSPSettings.maxKeyShift) }
                .disabled(key <= -AudioDSPSettings.maxKeyShift)
            Button {
                engine.dspSettings.keyShift = 0
            } label: {
                Text(verbatim: key > 0 ? "+\(key)" : "\(key)")
                    .monospacedDigit()
                    .frame(width: 26)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Original Key")
            .help("Original Key")
            Button("Higher Key", systemImage: "plus") { engine.dspSettings.keyShift = min(key + 1, AudioDSPSettings.maxKeyShift) }
                .disabled(key >= AudioDSPSettings.maxKeyShift)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.rushIcon)
        .controlSize(.small)
    }

    @ViewBuilder
    private func recordButton(_ singing: SingingSession) -> some View {
        if singing.recording != nil {
            Button("Save Recording…", systemImage: "square.and.arrow.down") {
                singing.saveRecording(named: appState.engine.currentTrack?.title ?? "KresMusic")
            }
            .buttonStyle(.rushProminent)
            .controlSize(.small)
        }
        Button(singing.isRecording ? "Stop Recording" : "Record My Voice", systemImage: singing.isRecording ? "stop.fill" : "record.circle") {
            singing.isRecording ? singing.stopRecording() : singing.startRecording()
        }
        .buttonStyle(.rush(isSelected: singing.isRecording))
        .controlSize(.small)
        .help("Records only the microphone, without the song.")
    }
}

/// The points so far, and how the last song went.
struct SingingScoreView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    let activeIndex: Int?

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let singing = appState.singing
        VStack(spacing: 10) {
            if singing.isScoring {
                HStack(spacing: 14) {
                    MicrophoneLevel(level: CGFloat(singing.level))
                    if appState.pro.karaokeDuet {
                        ForEach(0..<2, id: \.self) { singer in
                            points(singing.score.total(singer: singer), color: SingerName.color(singer, in: appState.palette))
                        }
                    } else {
                        points(singing.score.total(), color: .white)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.black.opacity(0.28), in: Capsule())
            }
            if let result = singing.result {
                resultCard(result)
                    .transition(.opacity)
                    .task(id: result) {
                        try? await Task.sleep(for: .seconds(8))
                        if !Task.isCancelled { singing.forgetResult() }
                    }
            }
        }
        .animation(RushMotion.ui(reduceMotion: reduceMotion), value: singing.result)
        .background { listening }
        .onChange(of: appState.engine.currentTrack?.id, initial: true) { begin() }
        .onChange(of: appState.currentLyrics) { begin() }
    }

    private func begin() {
        let track = appState.engine.currentTrack
        appState.singing.begin(
            track, lyrics: appState.currentLyrics, isDuet: appState.pro.karaokeDuet, guest: track.flatMap(appState.partyOwner)
        )
    }

    /// Twenty times a second, without drawing anything.
    @ViewBuilder
    private var listening: some View {
        if appState.singing.isScoring, let doc = appState.currentLyrics, doc.isSynced {
            Color.clear.task(id: ListenKey(song: appState.engine.currentTrack?.id, line: activeIndex)) {
                while !Task.isCancelled {
                    let engine = appState.engine
                    appState.singing.listen(
                        at: engine.interpolatedPosition() + appState.sungOffsetSeconds,
                        line: activeIndex, in: doc, isPlaying: engine.isPlaying
                    )
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
        }
    }

    private struct ListenKey: Equatable {
        let song: String?
        let line: Int?
    }

    private func points(_ points: Int?, color: Color) -> some View {
        Text(verbatim: points.map(String.init) ?? "–")
            .font(.kres(22, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .animation(RushMotion.ui(reduceMotion: reduceMotion), value: points)
            .accessibilityLabel("Score")
            .accessibilityValue(Text(verbatim: points.map(String.init) ?? "–"))
    }

    private func resultCard(_ result: SingingSession.Result) -> some View {
        VStack(spacing: 6) {
            Text(verbatim: result.guest.map { "\($0) · \(result.title)" } ?? result.title)
                .font(.kres(13, weight: .medium))
                .opacity(0.8)
                .lineLimit(1)
            if result.each.count == 2 {
                HStack(spacing: 24) {
                    ForEach(0..<2, id: \.self) { singer in
                        VStack(spacing: 0) {
                            Text(verbatim: "\(result.each[singer])").font(.kres(44, weight: .bold)).monospacedDigit()
                            SingerName(singer: singer)
                        }
                    }
                }
            } else {
                Text(verbatim: "\(result.points)").font(.kres(52, weight: .bold)).monospacedDigit()
            }
            Text(result.points >= 85 ? "Wonderful!" : result.points >= 60 ? "Well sung!" : "Sing it again!")
                .font(.kres(15, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .padding(.vertical, 18)
        .frame(maxWidth: 420)
        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Whose line it is, in that singer's colour.
struct SingerName: View {
    @Environment(AppState.self) private var appState
    let singer: Int

    var body: some View {
        Text(singer == 0 ? "Singer 1" : "Singer 2")
            .font(.kres(15, weight: .bold))
            .foregroundStyle(Self.color(singer, in: appState.palette))
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .background(.black.opacity(0.28), in: Capsule())
    }

    /// Light enough to read, and different from each other for every song.
    static func color(_ singer: Int, in palette: ArtworkPalette) -> Color {
        (singer == 0 ? palette.accent : palette.secondaryAccent).mix(with: .white, by: singer == 0 ? 0.2 : 0.65)
    }
}

private struct MicrophoneLevel: View {
    let level: CGFloat

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "music.microphone").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            Capsule()
                .fill(.white.opacity(0.2))
                .frame(width: 54, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(.white).frame(width: max(5, 54 * level), height: 5)
                }
        }
        .accessibilityHidden(true)
    }
}
