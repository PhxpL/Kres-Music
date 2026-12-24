import AVFoundation
import Foundation
import Testing
@testable import RushCore

@Suite("Paging, queue and remote regressions")
struct PagingAndQueueRegressionTests {

    private func track(_ id: String) -> Track { Track(id: id, title: id) }

    // MARK: - Paging

    @Test("All pages of a long playlist are collected in order")
    func testCollectsEveryPage() async {
        let first = PlaylistDetail(id: "VLx", title: "Long", tracks: [track("1")], continuation: "p2")
        let detail = await InnerTubeClient.collectPages(first: first) { token in
            token == "p2" ? ([self.track("2")], "p3") : ([self.track("3")], nil)
        }
        #expect(detail.tracks.map(\.id) == ["1", "2", "3"])
        #expect(detail.continuation == nil)
        #expect(detail.title == "Long")
    }

    @Test("A page that fails keeps the loaded tracks and stays marked incomplete")
    func testFailedPageKeepsTracks() async {
        let first = PlaylistDetail(id: "VLx", title: "Long", tracks: [track("1")], continuation: "p2")
        let detail = await InnerTubeClient.collectPages(first: first) { token in
            if token == "p2" { return ([self.track("2")], "p3") }
            throw URLError(.timedOut)
        }
        #expect(detail.tracks.map(\.id) == ["1", "2"])
        #expect(detail.continuation == "p3")
    }

    @Test("A server that repeats a page token cannot loop forever")
    func testRepeatedTokenStops() async {
        let first = PlaylistDetail(id: "VLx", title: "Loop", tracks: [], continuation: "same")
        let detail = await InnerTubeClient.collectPages(first: first) { _ in ([self.track("x")], "same") }
        #expect(detail.tracks.count == 1)
    }

    @Test("Follow-up pages parse in both response formats")
    func testContinuationPageFormats() {
        let modern = InnerTubeParser.parsePlaylistContinuation(["onResponseReceivedActions": [
            ["appendContinuationItemsAction": ["continuationItems": [
                row(id: "v1", columns: [["A"], ["B"]]), continuationEntry("NEXT")
            ]]]
        ]])
        #expect(modern.tracks.map(\.id) == ["v1"])
        #expect(modern.continuation == "NEXT")

        let legacy = InnerTubeParser.parsePlaylistContinuation(["continuationContents": ["musicPlaylistShelfContinuation": [
            "contents": [row(id: "v2", columns: [["A"], ["B"]])],
            "continuations": [["nextContinuationData": ["continuation": "OLD"]]]
        ]]])
        #expect(legacy.tracks.map(\.id) == ["v2"])
        #expect(legacy.continuation == "OLD")
    }

    @Test("The playlist grid reports its next page")
    func testGridContinuation() {
        let page: [String: Any] = ["contents": ["sectionListRenderer": ["contents": [["gridRenderer": [
            "items": [], "continuations": [["nextContinuationData": ["continuation": "GRID"]]]
        ]]]]]]
        #expect(InnerTubeParser.parseGridContinuationToken(page) == "GRID")
        #expect(InnerTubeParser.parseGridContinuationToken([:]) == nil)
    }

    // MARK: - Likes

    @Test("Likes survive a partial load and changes made while loading")
    func testLikedMerge() {
        #expect(LikedSongs.merge(loaded: ["a"], isComplete: true, previous: ["old"], changedWhileLoading: [:]) == ["a"])
        #expect(LikedSongs.merge(loaded: ["a"], isComplete: false, previous: ["old"], changedWhileLoading: [:]) == ["a", "old"])
        #expect(LikedSongs.merge(
            loaded: ["a", "b"], isComplete: true, previous: [], changedWhileLoading: ["b": false, "c": true]
        ) == ["a", "c"])
    }

    // MARK: - Crossfade queue

    @Test("Play Next during a crossfade plays right after the incoming song")
    func testPlayNextDuringCrossfade() {
        let queue = ["a", "b", "c"].map(track)
        let inserted = DualDeckAudioEngine.insertingPlayNext(track("new"), queue: queue, currentIndex: 0, incoming: track("b"))
        #expect(inserted.queue.map(\.id) == ["a", "b", "new", "c"])
        let after = DualDeckAudioEngine.advancingCrossfade(to: track("b"), queue: inserted.queue, currentIndex: inserted.currentIndex, repeatAll: false)
        #expect(after.queue[after.currentIndex + 1].id == "new")
    }

    @Test("Play Next while repeat-all wraps to the first song plays after it")
    func testPlayNextDuringWrappingCrossfade() {
        let queue = ["a", "b"].map(track)
        let inserted = DualDeckAudioEngine.insertingPlayNext(track("new"), queue: queue, currentIndex: 1, incoming: track("a"))
        #expect(inserted.queue.map(\.id) == ["a", "new", "b"])
        #expect(inserted.queue[inserted.currentIndex].id == "b")
        let after = DualDeckAudioEngine.advancingCrossfade(to: track("a"), queue: inserted.queue, currentIndex: inserted.currentIndex, repeatAll: true)
        #expect(after.currentIndex == 0)
    }

    @Test("Moving a song ahead of the incoming one during a crossfade does not skip it")
    func testReorderDuringCrossfade() {
        let reordered = ["a", "c", "b"].map(track) // "b" was already fading in when "c" moved up.
        let after = DualDeckAudioEngine.advancingCrossfade(to: track("b"), queue: reordered, currentIndex: 0, repeatAll: false)
        #expect(after.queue.map(\.id) == ["a", "b", "c"])
        #expect(after.currentIndex == 1)
    }

    // MARK: - Remote, lyrics and quality

    @Test("Web Remote rejects numbers that do not fit an index", arguments: [1e300, -1e300, .infinity, .nan])
    func testRemoteRejectsHugeIndex(value: Double) {
        #expect(RemoteControlServer.jsonInt(value) == nil)
    }

    @Test("Web Remote still reads ordinary indexes")
    func testRemoteReadsIndex() {
        #expect(RemoteControlServer.jsonInt(3) == 3)
        #expect(RemoteControlServer.jsonInt(3.0) == 3)
    }

    @Test("Tapping a lyric line seeks to where that line is highlighted")
    func testLyricSeekHonoursOffset() {
        let line = LyricLine(id: 0, startMs: 10_000, endMs: 12_000, text: "x")
        #expect(line.seekTime(offsetSeconds: 0) == 10)
        #expect(line.seekTime(offsetSeconds: 1.5) == 8.5)
        #expect(line.seekTime(offsetSeconds: -1) == 11)
        #expect(line.seekTime(offsetSeconds: 60) == 0)
    }

    @Test("Dropping one song's stream keeps the others cached")
    func testStreamInvalidation() async {
        let resolver = StreamResolver(session: .shared)
        for id in ["dead", "dead2"] {
            await resolver.storeCachedAsset(asset(id, url: URL(string: "https://example.invalid/\(id)")!), videoId: id, quality: .high, preferProgressiveMP4: false)
        }
        await resolver.invalidate(videoId: "dead")
        #expect(await resolver.cachedAsset(videoId: "dead", quality: .high, preferProgressiveMP4: false) == nil)
        #expect(await resolver.cachedAsset(videoId: "dead2", quality: .high, preferProgressiveMP4: false) != nil)
    }
}

private func asset(_ id: String, url: URL) -> StreamAsset {
    // Marked HLS so the engine opens the file directly instead of going through the local proxy.
    StreamAsset(videoId: id, url: url, mimeType: "audio/wav", bitrateKbps: 128, loudnessDb: nil, clientName: "TEST", mediaHeaders: [:], isHLS: true)
}

/// Serves local files; an ID without a file never finishes resolving.
actor StubStreams: StreamResolving {
    private let files: [String: URL]
    private let broken: Set<String>
    private(set) var invalidated: [String] = []

    /// Songs in `broken` fail at once; songs in neither list keep loading.
    init(files: [String: URL], broken: Set<String> = []) {
        self.files = files
        self.broken = broken
    }

    func resolve(videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) async throws -> StreamAsset {
        if broken.contains(videoId) { throw URLError(.resourceUnavailable) }
        guard let url = files[videoId] else {
            try await Task.sleep(for: .seconds(60))
            throw CancellationError()
        }
        return asset(videoId, url: url)
    }

    func prefetch(videoIds: [String], quality: AudioQuality, preferProgressiveMP4: Bool) {}
    func invalidate(videoId: String) { invalidated.append(videoId) }
    func clearCache() {}
}

@Suite("Playback engine regressions", .serialized)
@MainActor
final class EngineRegressionTests {
    private let defaultsKeys = ["rush.volume", "rush.audioQuality", "rush.autoPlayEnabled", "rush.crossfadeSeconds"]
    private let savedDefaults: [String: Any]
    let silence: URL

    init() throws {
        savedDefaults = defaultsKeys.reduce(into: [:]) { $0[$1] = UserDefaults.standard.object(forKey: $1) }
        defaultsKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        UserDefaults.standard.set(false, forKey: "rush.autoPlayEnabled") // Keeps the tests off the network.

        silence = FileManager.default.temporaryDirectory.appendingPathComponent("silence-\(UUID().uuidString).wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 10))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: silence, settings: format.settings).write(from: buffer)
    }

    isolated deinit {
        for key in defaultsKeys { UserDefaults.standard.set(savedDefaults[key], forKey: key) }
        try? FileManager.default.removeItem(at: silence)
    }

    func wait(_ what: Comment, until condition: () async -> Bool) async throws {
        for _ in 0..<300 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(Bool(false), what)
    }

    func playing(_ engine: DualDeckAudioEngine, _ id: String) async throws {
        engine.play(track: Track(id: id, title: id))
        try await wait("\(id) loads") { engine.currentTrack?.id == id && !engine.isLoading }
    }

    @Test("The lyrics clock stops while the player is stalled")
    func testClockDuringStall() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["a": silence]))
        try await playing(engine, "a")
        try await wait("playback advances") { engine.position > 0.2 }
        engine.activeDeck.pause() // The player stops while the app still means to play, as when buffering.
        #expect(engine.isPlaying)
        #expect(engine.interpolatedPosition(at: Date() + 5) == engine.position)
        engine.stop()
    }

    @Test("The lyrics clock never runs far past the last reported position")
    func testClockIsBounded() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["a": silence]))
        try await playing(engine, "a")
        try await wait("playback advances") {
            engine.position > 0.2 && engine.activeDeck.timeControlStatus == .playing
        }
        #expect(engine.interpolatedPosition(at: Date() + 5) <= engine.position + 0.5)
        engine.stop()
    }

    @Test("Changing volume while the next song loads keeps the old song silent")
    func testVolumeChangeDuringLoad() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["old": silence]))
        try await playing(engine, "old")
        engine.play(track: Track(id: "slow", title: "slow"))
        try await wait("old song fades out") { engine.isLoading && engine.activeDeck.volume < 0.01 }
        engine.volume = 0.5
        #expect(engine.activeDeck.volume < 0.01)
        engine.loudnessNormalization.toggle()
        engine.loudnessNormalization.toggle()
        #expect(engine.activeDeck.volume < 0.01)
        engine.stop()
    }

    @Test("A song whose stream fails is dropped from the stream cache")
    func testFailedStreamInvalidated() async throws {
        let streams = StubStreams(files: ["dead": URL(fileURLWithPath: "/nonexistent/dead.wav")])
        let engine = DualDeckAudioEngine(streams: streams)
        engine.play(track: Track(id: "dead", title: "dead"))
        try await wait("failure is reported") { engine.errorMessage != nil }
        try await wait("stream is dropped") { await streams.invalidated.contains("dead") }
    }

    /// AVPlayer reads some YouTube files as twice their length and plays silence for the second half.
    @Test("A song ends when YouTube says it does, not when the file claims to")
    func testSongLengthComesFromYouTube() async throws {
        let long = try #require(URL(string: silence.absoluteString + "?dur=1.5"))
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["a": long, "b": silence]))
        let songs = ["a", "b"].map { Track(id: $0, title: $0) }
        engine.play(track: songs[0], inQueue: songs)
        try await wait("length is known") { engine.duration > 0 }
        #expect(abs(engine.duration - 1.5) < 0.01)
        try await wait("next song starts") { engine.currentTrack?.id == "b" }
        engine.stop()
    }

    @Test("Unmuting restores the volume from before the mute")
    func testUnmuteRestoresVolume() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.volume = 0.2
        engine.toggleMute()
        #expect(engine.volume == 0)
        engine.toggleMute()
        #expect(engine.volume == 0.2)
    }

    @Test("Volume is remembered, but the app never reopens muted")
    func testVolumePersists() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.volume = 0.4
        #expect(DualDeckAudioEngine(streams: StubStreams(files: [:])).volume == 0.4)
        engine.toggleMute()
        #expect(DualDeckAudioEngine(streams: StubStreams(files: [:])).volume == 0.4)
    }

    @Test("The sleep-timer fade lowers the output without touching the saved volume")
    func testSleepFade() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.volume = 0.8
        engine.sleepFadeGain = 0.5
        #expect(abs(engine.activeDeck.volume - 0.4) < 0.001)
        #expect(engine.volume == 0.8)
        #expect(DualDeckAudioEngine(streams: StubStreams(files: [:])).volume == 0.8)
    }

    @Test("Audio Quality limits the stream that is already playing and the next one")
    func testAudioQualityCapsHLS() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["a": silence, "b": silence]))
        try await playing(engine, "a")
        #expect(engine.activeDeck.currentItem?.preferredPeakBitRate == 0) // 0 = no limit
        engine.audioQuality = .low
        #expect(engine.activeDeck.currentItem?.preferredPeakBitRate == AudioQuality.low.hlsPeakBitRate)
        try await playing(engine, "b")
        #expect(engine.activeDeck.currentItem?.preferredPeakBitRate == AudioQuality.low.hlsPeakBitRate)
        engine.stop()
    }

    @Test("Seeking to a lyric line never stops just short of it")
    func testSeekIsMillisecondExact() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["a": silence]))
        try await playing(engine, "a")
        engine.pause()
        engine.seek(to: 5.294)
        try await wait("seek finishes") { engine.activeDeck.currentTime().seconds > 5 }
        #expect(Int((engine.activeDeck.currentTime().seconds * 1000).rounded()) == 5294)
        engine.stop()
    }

    @Test("An absurd seek cannot leave the engine at an impossible position")
    func testHugeSeekClamped() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.seek(to: 1e300)
        #expect(engine.position <= 7 * 86_400)
    }
}
