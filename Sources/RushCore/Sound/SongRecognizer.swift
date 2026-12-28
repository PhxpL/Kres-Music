import AVFoundation
import Foundation
import Observation
import ShazamKit

/// A song identified via Apple's native ShazamKit (`SHSession`) or optional AudD API fallback.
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

/// Captures microphone audio and matches it with Apple ShazamKit (`SHSession`).
/// If ShazamKit fails with error 202 (typical on ad-hoc signed macOS builds without the
/// ShazamKit App Service capability), seamlessly falls back to AudD when an API token is configured.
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

    /// Set this to your deployed Cloudflare Worker URL (e.g. `https://kresmusic-recognize-proxy.<subdomain>.workers.dev`)
    /// so every KresMusic user gets zero-config song recognition on ad-hoc builds without entering a token.
    public static let defaultProxyURL: String = "https://kresmusic-recognize-proxy.psph268.workers.dev"

    public private(set) var status: Status = .idle
    public private(set) var inputLevel: Float = 0

    private var audioEngine: AVAudioEngine?
    private var audioRecorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var meterTask: Task<Void, Never>?
    private var auddTask: Task<Void, Never>?
    private var session: SHSession?
    private var timeoutTask: Task<Void, Never>?
    private var pendingAuddToken: String = ""
    private var pendingProxyURL: URL?
    private var activeTimeoutSeconds: TimeInterval = 12
    private var didTryAuddFallback = false

    public override init() {
        super.init()
    }

    public func startListening(timeoutSeconds: TimeInterval = 12, auddToken: String = "", proxyURL: String? = nil) {
        stopListening()
        status = .listening
        inputLevel = 0
        pendingAuddToken = auddToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawProxy = (proxyURL ?? UserDefaults.standard.string(forKey: "rush.recognize.proxyURL") ?? Self.defaultProxyURL)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pendingProxyURL = rawProxy.isEmpty ? nil : URL(string: rawProxy)
        activeTimeoutSeconds = timeoutSeconds
        didTryAuddFallback = false

        Task { [weak self] in
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            guard let self else { return }
            guard granted else {
                self.status = .failed(String(localized: "Microphone access is required to recognize songs."))
                return
            }
            if !self.pendingAuddToken.isEmpty {
                // When user configured a personal AudD token, run AudD directly for instant reliability.
                self.beginRemoteRecognition(token: self.pendingAuddToken, proxyURL: nil, timeoutSeconds: timeoutSeconds)
            } else {
                self.beginCapture(timeoutSeconds: timeoutSeconds)
            }
        }
    }

    public func stopListening() {
        timeoutTask?.cancel()
        timeoutTask = nil
        meterTask?.cancel()
        meterTask = nil
        auddTask?.cancel()
        auddTask = nil

        if let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        audioEngine = nil

        if let audioRecorder {
            audioRecorder.stop()
        }
        audioRecorder = nil

        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
            recordingURL = nil
        }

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

    private func beginRemoteRecognition(token: String?, proxyURL: URL?, timeoutSeconds: TimeInterval) {
        didTryAuddFallback = true
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("kres_recognize_\(UUID().uuidString).m4a")
        recordingURL = tempURL

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        do {
            let recorder = try AVAudioRecorder(url: tempURL, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else {
                stopListening()
                status = .failed(String(localized: "Could not start microphone recording."))
                return
            }
            self.audioRecorder = recorder
        } catch {
            stopListening()
            status = .failed(error.localizedDescription)
            return
        }

        let recordDuration = min(max(timeoutSeconds * 0.5, 5.0), 6.5)

        meterTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled, let self, let recorder = self.audioRecorder else { break }
                recorder.updateMeters()
                let power = recorder.averagePower(forChannel: 0) // -160...0 dB
                let normalized = max(0, min(1, (power + 52) / 52))
                self.inputLevel = normalized
            }
        }

        auddTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(recordDuration))
            guard !Task.isCancelled, let self else { return }
            guard let recorder = self.audioRecorder, let url = self.recordingURL else { return }

            self.meterTask?.cancel()
            self.meterTask = nil
            recorder.stop()
            self.audioRecorder = nil
            self.inputLevel = 0.25

            do {
                let data = try Data(contentsOf: url)
                try? FileManager.default.removeItem(at: url)
                self.recordingURL = nil

                let result = try await Self.recognizeRemotely(audioData: data, token: token, proxyURL: proxyURL)
                guard !Task.isCancelled else { return }
                if let song = result {
                    self.stopListening()
                    self.status = .matched(song)
                } else {
                    self.stopListening()
                    self.status = .noMatch
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.stopListening()
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    private func handleShazamError(_ error: any Error) {
        let nsError = error as NSError
        let isEntitlementError = nsError.domain == SHError.errorDomain
            && nsError.code == SHError.Code.matchAttemptFailed.rawValue

        if isEntitlementError && !didTryAuddFallback {
            if !pendingAuddToken.isEmpty {
                let token = pendingAuddToken
                let timeout = activeTimeoutSeconds
                stopListening()
                status = .listening
                beginRemoteRecognition(token: token, proxyURL: nil, timeoutSeconds: timeout)
                return
            }
            if let proxyURL = pendingProxyURL {
                let timeout = activeTimeoutSeconds
                stopListening()
                status = .listening
                beginRemoteRecognition(token: nil, proxyURL: proxyURL, timeoutSeconds: timeout)
                return
            }
        }

        stopListening()
        if isEntitlementError {
            status = .failed(
                String(localized: "ShazamKit needs a signed Apple Developer build. Add a free AudD API token in Settings › Overlays & Tools.")
            )
        } else {
            status = .failed(error.localizedDescription)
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

    nonisolated private static func recognizeRemotely(audioData: Data, token: String?, proxyURL: URL?) async throws -> RecognizedSong? {
        let endpoint: URL
        if let proxyURL {
            endpoint = proxyURL.path.hasSuffix("/recognize") ? proxyURL : proxyURL.appendingPathComponent("recognize")
        } else if let auddURL = URL(string: "https://api.audd.io/") {
            endpoint = auddURL
        } else {
            return nil
        }

        let boundary = "KresMusicBoundary-\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 18
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        if let token, !token.isEmpty {
            appendField(name: "api_token", value: token)
            appendField(name: "return", value: "apple_music")
        }

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"sample.m4a\"\r\n".utf8))
        body.append(Data("Content-Type: audio/mp4\r\n\r\n".utf8))
        body.append(audioData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(
                domain: "KresMusic.AudD",
                code: (response as? HTTPURLResponse)?.statusCode ?? -1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "Could not reach AudD recognition service.")]
            )
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let apiStatus = json["status"] as? String, apiStatus == "error" {
            let message = (json["error"] as? [String: Any])?["error_message"] as? String
                ?? String(localized: "AudD rejected the API token.")
            throw NSError(
                domain: "KresMusic.AudD",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: message]
            )
        }

        guard let result = json["result"] as? [String: Any],
              let title = result["title"] as? String, !title.isEmpty else {
            return nil
        }

        let artist = (result["artist"] as? String) ?? ""
        let appleMusic = result["apple_music"] as? [String: Any]
        let artworkURLString: String? = {
            if let artwork = appleMusic?["artwork"] as? [String: Any],
               let rawURL = artwork["url"] as? String {
                return rawURL
                    .replacingOccurrences(of: "{w}", with: "300")
                    .replacingOccurrences(of: "{h}", with: "300")
            }
            return nil
        }()
        let appleMusicURL = (appleMusic?["url"] as? String).flatMap(URL.init(string:))
        let isrc = (appleMusic?["isrc"] as? String) ?? (result["isrc"] as? String)

        return RecognizedSong(
            id: isrc ?? UUID().uuidString,
            title: title,
            artist: artist,
            artworkURL: artworkURLString.flatMap(URL.init(string:)),
            appleMusicURL: appleMusicURL,
            isrc: isrc
        )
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
                self.handleShazamError(error)
            }
        }
    }
}
