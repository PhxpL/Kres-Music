import Foundation
import Observation
import RushCore
import SwiftUI

/// Points, two singers, another key and the recording of the voice, while karaoke is on.
@MainActor
@Observable
final class SingingSession {
    enum Microphone { case off, on, refused, missing }

    private(set) var microphone = Microphone.off
    private(set) var score = SingingScore()
    private(set) var level: Float = 0
    /// 0 or 1 for each line of the lyrics.
    private(set) var singers: [Int] = []
    private(set) var isRecording = false
    /// A finished recording that has not been saved yet.
    private(set) var recording: URL?

    @ObservationIgnored private var voice: VoiceListener?
    /// False again when karaoke ends while the system still asks for permission.
    @ObservationIgnored private var wantsMicrophone = false
    @ObservationIgnored private var songId: String?
    @ObservationIgnored private var songTitle = ""
    @ObservationIgnored private var micRestartAttempts = 0
    @ObservationIgnored private var lastMicRestart: Date = .distantPast
    /// Follows every note; `score` changes only when a line is done, so the screen is not drawn for each.
    @ObservationIgnored private var live = SingingScore()

    /// How the song before went, until `forgetResult`.
    private(set) var result: Result?

    struct Result: Equatable {
        let title: String
        let points: Int
        /// Only for two singers.
        let each: [Int]
        /// The guest whose song it was, at a party.
        let guest: String?
    }

    /// The best songs of a party, best first.
    private(set) var board: [Result] = []
    @ObservationIgnored private var songGuest: String?

    func clearBoard() { board = [] }

    var isScoring: Bool { microphone == .on }

    func startMicrophone() async {
        guard microphone != .on, !wantsMicrophone else { return }
        wantsMicrophone = true
        let isAllowed = await VoiceListener.askForPermission()
        guard wantsMicrophone else { return }
        guard isAllowed else {
            wantsMicrophone = false
            return microphone = .refused
        }
        let voice = VoiceListener()
        do {
            try voice.start()
            self.voice = voice
            microphone = .on
        } catch {
            wantsMicrophone = false
            microphone = .missing
        }
    }

    /// Plugging in headphones stops the microphone, since its format may be another one from then on.
    private func restart(_ voice: VoiceListener) {
        let now = Date()
        guard now.timeIntervalSince(lastMicRestart) >= 0.75 else { return }
        lastMicRestart = now
        if micRestartAttempts >= 3 {
            stopMicrophone()
            microphone = .missing
            return
        }
        micRestartAttempts += 1
        if isRecording { stopRecording() }
        do {
            try voice.start()
            micRestartAttempts = 0
        } catch {
            stopMicrophone()
            microphone = .missing
        }
    }

    func stopMicrophone() {
        wantsMicrophone = false
        micRestartAttempts = 0
        if isRecording { stopRecording() }
        voice?.stop()
        voice = nil
        microphone = .off
        level = 0
    }

    func begin(_ track: Track?, lyrics: LyricDocument?, isDuet: Bool, guest: String? = nil) {
        singers = DuetParts.singers(for: lyrics?.lines ?? [])
        guard track?.id != songId else { return }
        live.finishLine()
        if isScoring, live.lines.count >= 4, let points = live.total() {
            let done = Result(
                title: songTitle, points: points, each: isDuet ? (0...1).compactMap { live.total(singer: $0) } : [], guest: songGuest
            )
            result = done
            board = Array((board + [done]).sorted { $0.points > $1.points }.prefix(5))
        }
        songId = track?.id
        songTitle = track?.title ?? ""
        songGuest = guest
        startOver()
    }

    func startOver() {
        live = SingingScore()
        score = live
    }

    func forgetResult() { result = nil }

    func end() {
        stopMicrophone()
        startOver()
        result = nil
        songId = nil
    }

    /// Called about twenty times a second while karaoke is on screen.
    func listen(at time: TimeInterval, line index: Int?, in doc: LyricDocument, isPlaying: Bool) {
        guard let voice else { return }
        if !voice.isRunning { restart(voice) }
        let (note, level) = voice.hear()
        if abs(self.level - level) > 0.02 { self.level = level }
        guard isPlaying else { return }
        let line = index.flatMap { doc.lines.indices.contains($0) ? doc.lines[$0] : nil }
        live.hear(note: note, at: time, line: line, index: index, singer: singer(of: index))
        if live.lines != score.lines { score = live }
    }

    func singer(of line: Int?) -> Int {
        guard let line, singers.indices.contains(line) else { return 0 }
        return singers[line]
    }

    // MARK: - Recording

    func startRecording() {
        guard let voice, !isRecording else { return }
        discardRecording()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        guard (try? voice.startRecording(to: file)) != nil else { return }
        isRecording = true
    }

    func stopRecording() {
        recording = voice?.stopRecording()
        isRecording = false
    }

    /// Moves the recording to where the person wants it. False when they cancel.
    @discardableResult
    func saveRecording(named name: String) -> Bool {
        guard let recording, let target = CardExport.askWhere(name: name, type: .mpeg4Audio) else { return false }
        do {
            if FileManager.default.fileExists(atPath: target.path) {
                _ = try FileManager.default.replaceItemAt(target, withItemAt: recording)
            } else {
                try FileManager.default.moveItem(at: recording, to: target)
            }
            self.recording = nil
            return true
        } catch {
            FilePanel.show(error)
            return false
        }
    }

    func discardRecording() {
        if let recording { try? FileManager.default.removeItem(at: recording) }
        recording = nil
    }
}
