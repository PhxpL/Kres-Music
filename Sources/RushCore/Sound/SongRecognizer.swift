import AVFoundation
import Foundation
import Observation
import os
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
        pendingProxyURL = Self.validatedProxyURL(rawProxy)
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
        stopListening(resetStatus: true)
    }

    private func stopListening(resetStatus: Bool) {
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
        if resetStatus, case .listening = status {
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
                stopListening(resetStatus: false)
                beginRemoteRecognition(token: token, proxyURL: nil, timeoutSeconds: timeout)
                return
            }
            if let proxyURL = pendingProxyURL {
                let timeout = activeTimeoutSeconds
                stopListening(resetStatus: false)
                beginRemoteRecognition(token: nil, proxyURL: proxyURL, timeoutSeconds: timeout)
                return
            }
        }

        stopListening()
        if isEntitlementError {
            status = .failed(
                String(localized: "ShazamKit needs a signed Apple Developer build. Add a free AudD API token in Settings › Quick Search.")
            )
        } else {
            status = .failed(error.localizedDescription)
        }
    }

    /// Allows `https://` proxy URLs anywhere, and `http://` only for loopback hosts.
    nonisolated static func validatedProxyURL(_ raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let rawHost = components.host?.lowercased(),
              !rawHost.isEmpty else {
            return nil
        }
        let host = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if scheme == "https" {
            return components.url
        }
        if scheme == "http" && (host == "127.0.0.1" || host == "localhost" || host == "::1") {
            return components.url
        }
        return nil
    }

    nonisolated private static let levelReportInterval: CFAbsoluteTime = 1.0 / 15.0

    nonisolated private static func installAudioTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        session: SHSession,
        onLevel: @escaping @Sendable (Float) -> Void
    ) {
        let lastReport = OSAllocatedUnfairLock<CFAbsoluteTime>(initialState: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak session] buffer, time in
            session?.matchStreamingBuffer(buffer, at: time)
            let now = CFAbsoluteTimeGetCurrent()
            let shouldReport = lastReport.withLock { prev in
                guard now - prev >= levelReportInterval else { return false }
                prev = now
                return true
            }
            guard shouldReport else { return }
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
            guard let validProxy = Self.validatedProxyURL(proxyURL.absoluteString) else {
                throw NSError(
                    domain: "KresMusic.AudD",
                    code: -1,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "Invalid recognition proxy URL. Use HTTPS (or HTTP on localhost).")]
                )
            }
            endpoint = validProxy.path.hasSuffix("/recognize") ? validProxy : validProxy.appendingPathComponent("recognize")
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

        let (data, response) = try await ProxiedSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
        let usingProxy = proxyURL != nil

        if let errorMessage = Self.parseRemoteError(data: data, statusCode: statusCode, usingProxy: usingProxy) {
            throw NSError(
                domain: "KresMusic.AudD",
                code: statusCode,
                userInfo: [NSLocalizedDescriptionKey: errorMessage]
            )
        }

        guard (200...299).contains(statusCode),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(
                domain: "KresMusic.AudD",
                code: statusCode,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "Could not reach song recognition service.")]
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

    nonisolated static func parseRemoteError(data: Data, statusCode: Int, usingProxy: Bool) -> String? {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let apiStatus = json?["status"] as? String
        let isErrorStatus = !(200...299).contains(statusCode) || apiStatus == "error"
        guard isErrorStatus else { return nil }

        let errorObj = json?["error"] as? [String: Any]
        let errorCode = errorObj?["error_code"] as? Int
        let rawMessage = (errorObj?["error_message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lower = rawMessage.lowercased()

        if errorCode == 900 || lower.contains("api_token") || lower.contains("authorization failed") {
            if usingProxy {
                return String(localized: "Recognition service needs a valid API token. Add yours in Settings › Quick Search.")
            } else {
                return String(localized: "Your AudD API token is invalid or expired. Update or clear it in Settings › Quick Search.")
            }
        }

        if statusCode == 413 {
            return rawMessage.isEmpty
                ? String(localized: "Audio sample too large (max 2 MB).")
                : rawMessage
        }

        if errorCode == 901 || statusCode == 429
            || lower.contains("rate limit")
            || lower.contains("limit reached")
            || lower.contains("daily limit")
            || lower.contains("monthly limit") {
            return String(localized: "Recognition limit reached. Try again later or add your own AudD token in Settings.")
        }

        if !rawMessage.isEmpty {
            return rawMessage
        }

        return String(localized: "Could not reach song recognition service.")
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
