import AVFoundation
import Foundation
import Observation
import ShazamKit

/// A song identified via Apple's native ShazamKit (`SHSession`).
public struct RecognizedSong: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let artist: String
    public let artworkURL: URL?
    public let appleMusicURL: URL?
    public let isrc: String?

    public var searchQuery: String {
        artist.isEmpty ? title : "\(title) \(artist)"
    }

    public init(
        id: String = UUID().uuidString,
        title: String,
        artist: String,
        artworkURL: URL? = nil,
        appleMusicURL: URL? = nil,
        isrc: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artworkURL = artworkURL
        self.appleMusicURL = appleMusicURL
        self.isrc = isrc
    }
}

/// Captures microphone audio and matches it in real time with `SHSession`.
@MainActor
@Observable
public final class SongRecognizer: NSObject {
    public enum Status: Equatable, Sendable {
        case idle
        case listening
        case matched(RecognizedSong)
        case noMatch
        case failed(String)
    }

    public private(set) var status: Status = .idle
    public private(set) var inputLevel: Float = 0

    private var audioEngine: AVAudioEngine?
    private var session: SHSession?
    private var timeoutTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    public func startListening(timeoutSeconds: TimeInterval = 12) {
        stopListening()
        status = .listening
        inputLevel = 0

        Task { [weak self] in
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            guard let self else { return }
            guard granted else {
                self.status = .failed(String(localized: "Microphone access is required to recognize songs."))
                return
            }
            self.beginCapture(timeoutSeconds: timeoutSeconds)
        }
    }

    public func stopListening() {
        timeoutTask?.cancel()
        timeoutTask = nil
        if let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        audioEngine = nil
        session?.delegate = nil
        session = nil
        inputLevel = 0
        if case .listening = status {
            status = .idle
        }
    }

    public func reset() {
        stopListening()
        status = .idle
    }

    private func beginCapture(timeoutSeconds: TimeInterval) {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            status = .failed(String(localized: "No audio input device available."))
            return
        }

        let shSession = SHSession()
        shSession.delegate = self
        self.session = shSession
        self.audioEngine = engine

        // ShazamKit matches streaming PCM buffers directly off the audio tap.
        // Install via a `nonisolated` helper so Swift 6 does not assert `@MainActor`
        // isolation on AVFAudio's realtime `RealtimeMessenger.mServiceQueue`.
        Self.installAudioTap(
            on: inputNode,
            format: format,
            session: shSession
        ) { [weak self] level in
            Task { @MainActor [weak self] in
                guard let self, case .listening = self.status else { return }
                self.inputLevel = level
            }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            stopListening()
            status = .failed(error.localizedDescription)
            return
        }

        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            guard !Task.isCancelled, let self else { return }
            if case .listening = self.status {
                self.stopListening()
                self.status = .noMatch
            }
        }
    }

    nonisolated private static func installAudioTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        session: SHSession,
        onLevel: @escaping @Sendable (Float) -> Void
    ) {
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak session] buffer, time in
            session?.matchStreamingBuffer(buffer, at: time)
            let rms = rmsLevel(of: buffer)
            onLevel(min(1, rms * 6))
        }
    }

    nonisolated private static func rmsLevel(of buffer: AVAudioPCMBuffer) -> Float {
        guard let channel = buffer.floatChannelData?[0] else { return 0 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameCount {
            let s = channel[i]
            sum += s * s
        }
        return sqrt(sum / Float(frameCount))
    }
}

extension SongRecognizer: SHSessionDelegate {
    nonisolated public func session(_ session: SHSession, didFind match: SHMatch) {
        guard let item = match.mediaItems.first else { return }
        let recognized = RecognizedSong(
            id: item.shazamID ?? UUID().uuidString,
            title: item.title ?? String(localized: "Unknown Song"),
            artist: item.artist ?? String(localized: "Unknown Artist"),
            artworkURL: item.artworkURL,
            appleMusicURL: item.appleMusicURL,
            isrc: item.isrc
        )
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.stopListening()
            self.status = .matched(recognized)
        }
    }

    nonisolated public func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: (any Error)?) {
        Task { @MainActor [weak self] in
            guard let self, case .listening = self.status else { return }
            if let error {
                self.stopListening()
                self.status = .failed(error.localizedDescription)
            }
        }
    }
}
