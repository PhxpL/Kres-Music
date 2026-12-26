import AVFoundation
import os

/// The microphone during karaoke. It gives the note being sung, and can keep the voice alone in a file.
/// Nothing is kept or sent anywhere unless the person records.
public final class VoiceListener: @unchecked Sendable {
    public enum Problem: Error { case noMicrophone }

    private struct State: @unchecked Sendable {
        var note: Double?
        var level: Float = 0
        var heardAt = Date.distantPast
    }

    private let engine = AVAudioEngine()
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    // Kept separate from `state` so disk I/O during recording never blocks `hear()` on the main thread.
    private let fileLock = OSAllocatedUnfairLock<AVAudioFile?>(uncheckedState: nil)

    public init() {}

    public static func askForPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public var isRunning: Bool { engine.isRunning }

    public func start() throws {
        guard !engine.isRunning else { return }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Problem.noMicrophone }
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.listening(state: state, fileLock: fileLock, sampleRate: format.sampleRate))
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        _ = stopRecording()
        state.withLockUnchecked { $0.note = nil; $0.level = 0 }
    }

    /// The note sung now in hertz, and how loud it is from 0 to 1.
    public func hear() -> (note: Double?, level: Float) {
        state.withLockUnchecked { state in
            Date().timeIntervalSince(state.heardAt) < 0.3 ? (state.note, state.level) : (nil, 0)
        }
    }

    // MARK: - Recording the voice alone

    public func startRecording(to url: URL) throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard engine.isRunning, format.sampleRate > 0 else { throw Problem.noMicrophone }
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: min(format.channelCount, 2),
                AVEncoderBitRateKey: 160_000
            ],
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
        fileLock.withLockUnchecked { $0 = file }
    }

    /// The finished file, or nil when nothing was recorded.
    public func stopRecording() -> URL? {
        fileLock.withLockUnchecked { file in
            defer { file = nil }
            guard let existing = file else { return nil }
            existing.close()
            return existing.url
        }
    }

    /// Runs on a thread of the audio system that may wait and allocate, unlike the one that plays sound.
    private static func listening(state: OSAllocatedUnfairLock<State>, fileLock: OSAllocatedUnfairLock<AVAudioFile?>, sampleRate: Double) -> AVAudioNodeTapBlock {
        let ear = Ear(sampleRate: sampleRate)
        return { buffer, _ in
            guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            let (note, level) = ear.hear(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            state.withLockUnchecked { state in
                state.note = note
                state.level = level
                state.heardAt = Date()
            }
            fileLock.withLockUnchecked { file in
                try? file?.write(from: buffer)
            }
        }
    }

    /// Used by one thread only.
    private final class Ear: @unchecked Sendable {
        private var smaller: VoiceDownsampler
        private var finder: VoicePitch
        private var recent: [Float] = []

        init(sampleRate: Double) {
            smaller = VoiceDownsampler(from: sampleRate)
            finder = VoicePitch(sampleRate: smaller.sampleRate)
        }

        func hear(_ samples: UnsafeBufferPointer<Float>) -> (Double?, Float) {
            smaller.add(samples, to: &recent)
            if recent.count > finder.windowSize * 2 { recent.removeFirst(recent.count - finder.windowSize * 2) }
            var power: Float = 0
            for sample in samples { power += sample * sample }
            let decibels = 10 * log10(max(power / Float(samples.count), 1e-9))
            return (finder.find(in: recent), min(max((decibels + 55) / 45, 0), 1))
        }
    }
}
