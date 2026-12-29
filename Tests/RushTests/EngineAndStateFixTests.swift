import AVFoundation
import Foundation
import os
import Testing
@testable import RushCore

private func makeTrack(_ id: String, duration: TimeInterval? = 10) -> Track {
    Track(id: id, title: id, durationSeconds: duration)
}

private actor LocalStubStreams: StreamResolving {
    private let files: [String: URL]
    private let supportsProgressiveToggle: Bool

    init(files: [String: URL], supportsProgressiveToggle: Bool = false) {
        self.files = files
        self.supportsProgressiveToggle = supportsProgressiveToggle
    }

    func resolve(videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) async throws -> StreamAsset {
        guard let url = files[videoId] else {
            throw URLError(.resourceUnavailable)
        }
        return StreamAsset(
            videoId: videoId,
            url: url,
            mimeType: "audio/wav",
            bitrateKbps: 128,
            loudnessDb: nil,
            clientName: "TEST",
            mediaHeaders: [:],
            isHLS: supportsProgressiveToggle ? !preferProgressiveMP4 : true
        )
    }

    func prefetch(videoIds: [String], quality: AudioQuality, preferProgressiveMP4: Bool) {}
    func invalidate(videoId: String) {}
    func clearCache() {}
}

@Suite("Engine, DSP, and matching fixes", .serialized)
@MainActor
final class EngineAndStateFixTests {
    private let defaultsKeys = [
        "rush.volume", "rush.audioQuality", "rush.autoPlayEnabled",
        "rush.crossfadeSeconds", "rush.sponsorBlock", "rush.audioDSPSettings"
    ]
    private let savedDefaults: [String: Any]
    private let silenceURL: URL
    private let longIRURL: URL

    init() throws {
        savedDefaults = defaultsKeys.reduce(into: [:]) { $0[$1] = UserDefaults.standard.object(forKey: $1) }
        defaultsKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        UserDefaults.standard.set(false, forKey: "rush.autoPlayEnabled")

        let tempDir = FileManager.default.temporaryDirectory
        silenceURL = tempDir.appendingPathComponent("engine-fix-silence-\(UUID().uuidString).wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 6))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: silenceURL, settings: format.settings).write(from: buffer)

        // 4096-frame IR: gentle energy in 0..<1024, loud spike at frame 2500 (past maxIRTaps = 1024).
        longIRURL = tempDir.appendingPathComponent("engine-fix-ir-\(UUID().uuidString).wav")
        let irFormat = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let irBuffer = try #require(AVAudioPCMBuffer(pcmFormat: irFormat, frameCapacity: 4096))
        irBuffer.frameLength = 4096
        let channels = try #require(irBuffer.floatChannelData)
        for idx in 0..<1024 {
            let sample: Float = idx == 0 ? 0.25 : 0.0
            channels[0][idx] = sample
            channels[1][idx] = sample
        }
        for idx in 1024..<4096 {
            let sample: Float = idx == 2500 ? 10.0 : 0.0
            channels[0][idx] = sample
            channels[1][idx] = sample
        }
        try AVAudioFile(forWriting: longIRURL, settings: irFormat.settings).write(from: irBuffer)
    }

    isolated deinit {
        for key in defaultsKeys { UserDefaults.standard.set(savedDefaults[key], forKey: key) }
        try? FileManager.default.removeItem(at: silenceURL)
        try? FileManager.default.removeItem(at: longIRURL)
    }

    private func waitUntil(_ description: Comment, until condition: () async -> Bool) async throws {
        for _ in 0..<300 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(Bool(false), description)
    }

    @Test("seekRevision increments on loadAndPlay, seek, DSP reload, crossfade promote, and restore")
    func seekRevisionIncrementsOnDiscontinuousJumps() async throws {
        let engine = DualDeckAudioEngine(
            streams: LocalStubStreams(files: ["a": silenceURL, "b": silenceURL], supportsProgressiveToggle: true)
        )
        engine.dspSettings = AudioDSPSettings()
        defer { engine.stop() }

        let initialRev = engine.seekRevision
        engine.play(track: makeTrack("a"), inQueue: [makeTrack("a"), makeTrack("b")])
        try await waitUntil("track a loads") { engine.currentTrack?.id == "a" && !engine.isLoading }
        let afterLoadRev = engine.seekRevision
        #expect(afterLoadRev > initialRev)

        engine.seek(to: 2.0)
        let afterSeekRev = engine.seekRevision
        #expect(afterSeekRev > afterLoadRev)

        // Enabling DSP while playing an HLS stream triggers reloadCurrentTrackForDSP.
        engine.dspSettings.keepsSound = true
        try await waitUntil("DSP reload switches to progressive asset") { engine.currentAsset?.isHLS == false }
        let afterDSPReloadRev = engine.seekRevision
        #expect(afterDSPReloadRev > afterSeekRev)

        // Promoting standby via crossfade increments seekRevision and cancels micro-fades.
        engine.dspSettings.keepsSound = false
        engine.crossfadeSeconds = 3
        engine.seek(to: 4.5)
        let beforePromoteRev = engine.seekRevision
        try await waitUntil("track b promoted") { engine.currentTrack?.id == "b" && !engine.isLoading }
        #expect(engine.seekRevision > beforePromoteRev)

        // Restoring saved state on a fresh engine increments seekRevision.
        let restoredEngine = DualDeckAudioEngine(streams: LocalStubStreams(files: [:]))
        let revBeforeRestore = restoredEngine.seekRevision
        let savedQueue = SavedQueue(tracks: [makeTrack("a"), makeTrack("b")], unshuffled: nil)
        let spot = SavedSpot(trackId: "b", index: 1, position: 1.5, duration: 10, isShuffled: false, repeatMode: .off)
        #expect(restoredEngine.restore(savedQueue, at: spot))
        #expect(restoredEngine.seekRevision > revBeforeRestore)
    }

    @Test("previous() preserves waiting held guest songs on wrap-around and retreat and releases finished guest song")
    func previousPreservesHeldSongsAndReleasesCurrent() async throws {
        let engine = DualDeckAudioEngine(streams: LocalStubStreams(files: ["a": silenceURL, "b": silenceURL, "m": silenceURL]))
        defer { engine.stop() }

        let queue = [makeTrack("a"), makeTrack("b")]
        engine.play(track: queue[0], inQueue: queue)
        try await waitUntil("a loads") { engine.currentTrack?.id == "a" && !engine.isLoading }
        engine.insertHeld(makeTrack("m"), at: 0)
        #expect(engine.queue.map(\.id) == ["a", "m", "b"])

        // Wrap around from index 0 with repeatMode == .all: "m" should stay right after "b".
        engine.repeatMode = .all
        engine.seek(to: 0)
        engine.previous()
        try await waitUntil("wrapped to b") { engine.currentTrack?.id == "b" && !engine.isLoading }
        #expect(engine.queue.map(\.id) == ["a", "b", "m"])
        #expect(engine.upcomingHeld.map(\.id) == ["m"])

        // Retreat from a held song "m" back to "b": "m" has had its turn and must be released.
        engine.playQueueItem(at: 2)
        try await waitUntil("playing held m") { engine.currentTrack?.id == "m" && !engine.isLoading }
        engine.seek(to: 0)
        engine.previous()
        try await waitUntil("retreated to b") { engine.currentTrack?.id == "b" && !engine.isLoading }
        #expect(!engine.heldTrackIds.contains("m"))
        #expect(engine.upcomingHeld.isEmpty)
    }

    @Test("Custom IR RMS normalization caps to 1024 taps before computing energy")
    func customIRNormalizationCapsBeforeRMS() {
        var left = [Float](repeating: 0, count: 4096)
        var right = [Float](repeating: 0, count: 4096)
        left[0] = 0.25
        right[0] = 0.25
        // Large impulse beyond maxIRTaps (1024) must not attenuate the first 1024 taps.
        left[2000] = 25.0
        right[2000] = 25.0

        let normalized = AudioDSPProcessor.normalizeIR(left: left, right: right)
        #expect(normalized.left.count == 1024)
        #expect(normalized.right.count == 1024)
        #expect(abs(normalized.left[0] - 0.25) < 1e-5)
        #expect(abs(normalized.right[0] - 0.25) < 1e-5)

        // When energy within 0..<1024 exceeds 0.85 RMS, it scales down properly.
        var loudPrefix = [Float](repeating: 0, count: 2048)
        loudPrefix[0] = 2.0
        let scaled = AudioDSPProcessor.normalizeIR(left: loudPrefix, right: loudPrefix)
        #expect(scaled.left.count == 1024)
        #expect(abs(scaled.left[0] - 0.85) < 1e-5)
    }

    @Test("loadCustomIRInternal loads .wav capped to 1024 taps without mutating shared processor")
    func loadCustomIRFromLongWavFile() throws {
        var settings = AudioDSPSettings()
        settings.isSpatialEnabled = true
        settings.spatialPreset = .customIR
        settings.customIRPath = longIRURL.path

        let isolatedProcessor = AudioDSPProcessor(initialSettings: settings)
        isolatedProcessor.loadCustomIRInternal(fromPath: longIRURL.path, expectedPath: longIRURL.path)

        let loaded = isolatedProcessor.customIRBuffersForTesting()
        #expect(loaded.left.count == 1024)
        #expect(loaded.right.count == 1024)
        // Frame 2500 had amplitude 10.0 beyond the 1024-tap cap; frame 0 (0.25) must remain unattenuated.
        #expect(abs(loaded.left[0] - 0.25) < 1e-4)
        #expect(abs(loaded.right[0] - 0.25) < 1e-4)

        // Verify loud energy inside 0..<1024 in a .wav file scales RMS down to 0.85.
        let loudIRURL = FileManager.default.temporaryDirectory.appendingPathComponent("engine-fix-loud-ir-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: loudIRURL) }
        let irFormat = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let irBuffer = try #require(AVAudioPCMBuffer(pcmFormat: irFormat, frameCapacity: 2048))
        irBuffer.frameLength = 2048
        let channels = try #require(irBuffer.floatChannelData)
        channels[0][0] = 0.9
        channels[1][0] = 0.9
        channels[0][10] = 0.9
        channels[1][10] = 0.9
        try AVAudioFile(forWriting: loudIRURL, settings: irFormat.settings).write(from: irBuffer)

        var loudSettings = AudioDSPSettings()
        loudSettings.isSpatialEnabled = true
        loudSettings.spatialPreset = .customIR
        loudSettings.customIRPath = loudIRURL.path
        let loudProcessor = AudioDSPProcessor(initialSettings: loudSettings)
        loudProcessor.loadCustomIRInternal(fromPath: loudIRURL.path, expectedPath: loudIRURL.path)
        let loudLoaded = loudProcessor.customIRBuffersForTesting()
        #expect(loudLoaded.left.count == 1024)
        let energy = loudLoaded.left.reduce(Float(0)) { $0 + $1 * $1 }
        #expect(abs(sqrt(energy) - 0.85) < 1e-3)
    }

    @Test("TrackMatcher MatchRank preserves exact album, explicit, and duration tie-breaking")
    func trackMatcherParity() {
        let source = ImportedTrack(
            title: "Nightcall",
            artist: "Kavinsky",
            album: "OutRun",
            durationSeconds: 258,
            isExplicit: true
        )
        let wrongAlbum = Track(
            id: "wrongAlbum",
            title: "Nightcall",
            artists: [ArtistRef(name: "Kavinsky")],
            album: AlbumRef(name: "Drive"),
            durationSeconds: 258,
            isExplicit: true
        )
        let exact = Track(
            id: "exact",
            title: "Nightcall",
            artists: [ArtistRef(name: "Kavinsky")],
            album: AlbumRef(name: "OutRun"),
            durationSeconds: 258,
            isExplicit: true
        )
        let match = TrackMatcher.match(source, in: [wrongAlbum, exact])
        #expect(match == .matched(exact))
    }

    @Test("LyricsRepository LRCLibHitScore ranks synced exact hits over plain or mismatched ones")
    func lyricsRepositoryLRCLibParity() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ParityLyricsStub.self]
        let repo = LyricsRepository(session: URLSession(configuration: config)) { _ in nil }
        let track = Track(
            id: "parityTrack1",
            title: "Resonance",
            artists: [ArtistRef(name: "HOME")],
            durationSeconds: 212
        )
        let doc = await repo.fetchLyrics(for: track)
        #expect(doc?.source == .lrclib)
        #expect(doc?.isSynced == true)
        #expect(doc?.lines.first?.text == "Synced exact hit")
    }
}

private final class ParityLyricsStub: URLProtocol, @unchecked Sendable {
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let payload: (Int, Data)
        if url.host == "lrclib.net", url.path == "/api/search" {
            let items: [[String: Any]] = [
                [
                    "trackName": "Resonance (Slowed)",
                    "artistName": "HOME",
                    "duration": 212,
                    "plainLyrics": "Wrong remix",
                    "instrumental": false
                ],
                [
                    "trackName": "Resonance",
                    "artistName": "HOME",
                    "duration": 212,
                    "syncedLyrics": "[00:05.00]Synced exact hit",
                    "instrumental": false
                ]
            ]
            let data = (try? JSONSerialization.data(withJSONObject: items)) ?? Data()
            payload = (200, data)
        } else {
            payload = (404, Data())
        }
        let response = HTTPURLResponse(url: url, statusCode: payload.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: payload.1)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
