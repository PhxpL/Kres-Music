import AVFoundation
import Foundation
import os
import Testing
@testable import RushCore

@Suite("Fast-Start & Playback Optimizations", .serialized)
@MainActor
final class FastStartOptimizationTests {
    private let defaultsKeys = [
        "rush.volume",
        "rush.audioQuality",
        "rush.autoPlayEnabled",
        "rush.crossfadeSeconds",
        "rush.sponsorBlock",
        "rush.audioDSPSettings",
        "rush.dolbyAtmosMode"
    ]
    private let savedDefaults: [String: Any]
    private let savedDSPSettings: AudioDSPSettings
    private let silenceURL: URL

    init() throws {
        savedDefaults = defaultsKeys.reduce(into: [:]) { $0[$1] = UserDefaults.standard.object(forKey: $1) }
        savedDSPSettings = AudioDSPProcessor.shared.currentSettings()
        defaultsKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        UserDefaults.standard.set(false, forKey: "rush.autoPlayEnabled")

        let tempDir = FileManager.default.temporaryDirectory
        silenceURL = tempDir.appendingPathComponent("fast-start-silence-\(UUID().uuidString).wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 3))
        buffer.frameLength = buffer.frameCapacity
        try AVAudioFile(forWriting: silenceURL, settings: format.settings).write(from: buffer)
    }

    isolated deinit {
        AudioDSPProcessor.shared.updateSettings(savedDSPSettings)
        for key in defaultsKeys {
            UserDefaults.standard.set(savedDefaults[key], forKey: key)
        }
        try? FileManager.default.removeItem(at: silenceURL)
    }

    private func waitUntil(_ description: Comment, until condition: () async -> Bool) async throws {
        for _ in 0..<400 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(Bool(false), description)
    }

    // MARK: - R1.1 HomeFeed Lazy Favorites

    @Test("HomeFeed.start() does not invoke lazyFavorites; more() loads them lazily once when inventRows runs")
    func homeFeedLoadsFavoritesLazily() async throws {
        let invocationCount = Counter()
        let favorite = song("fav-1", artist: "Favorite Artist")

        let feed = HomeFeed(
            source: makeHomeSource(pages: [["PageOne"], ["PageTwo"]], moods: ["Chill": ["Focus"]]),
            lazyFavorites: {
                await invocationCount.increment()
                return [favorite]
            },
            order: { $0 }
        )

        let firstPage = try await feed.start()
        #expect(firstPage.map(\.title) == ["PageOne"])
        #expect(await invocationCount.value == 0)

        // Consuming remaining remote pages still must not trigger lazyFavorites.
        let secondPage = try await feed.more()
        #expect(secondPage.map(\.title) == ["PageTwo"])
        #expect(await invocationCount.value == 0)

        // Once remote pages are exhausted, inventRows() triggers lazyFavorites exactly once.
        let inventedFirst = try await feed.more()
        #expect(await invocationCount.value == 1)
        #expect(inventedFirst.contains { $0.title.contains("fav-1") })

        // Subsequent more() calls must reuse the loaded favorites without invoking the closure again.
        _ = try await feed.more()
        #expect(await invocationCount.value == 1)
    }

    @Test("HomeFeed deduplicates concurrent more() calls so lazyFavorites runs at most once")
    func homeFeedConcurrentMoreLoadsFavoritesOnce() async throws {
        let invocationCount = Counter()
        let favorite = song("fav-concurrent", artist: "Concurrent Artist")

        let feed = HomeFeed(
            source: makeHomeSource(pages: [["OnlyPage"]], moods: ["Ambient": ["Drift", "Sleep"]]),
            lazyFavorites: {
                await invocationCount.increment()
                try? await Task.sleep(for: .milliseconds(40))
                return [favorite]
            },
            order: { $0 }
        )

        _ = try await feed.start()
        #expect(await invocationCount.value == 0)

        let rows = try await withThrowingTaskGroup(of: [HomeSection].self) { group in
            for _ in 0..<4 {
                group.addTask { try await feed.more() }
            }
            var combined: [HomeSection] = []
            for try await batch in group {
                combined.append(contentsOf: batch)
            }
            return combined
        }

        #expect(await invocationCount.value == 1)
        #expect(!rows.isEmpty)
        let allItemIds = rows.flatMap(\.items).map(\.id)
        #expect(Set(allItemIds).count == allItemIds.count)
    }

    // MARK: - R1.4 & R1.5 DualDeckAudioEngine Fast-Start & Deferred Inspection

    @Test("DualDeckAudioEngine requests preferProgressiveMP4 once on initial resolve when DSP tap is needed")
    func initialResolveUsesSingleProgressiveRequestWhenDSPEnabled() async throws {
        let resolver = RecordingStubStreams(fileURL: silenceURL, supportsProgressiveToggle: true)
        let engine = DualDeckAudioEngine(streams: resolver)
        defer { engine.stop() }

        var dsp = AudioDSPSettings()
        dsp.isEQEnabled = true
        dsp.bandGains[0] = 4.0
        #expect(dsp.needsTap)
        engine.dspSettings = dsp

        let track = Track(id: "dsp-track", title: "DSP Track", durationSeconds: 3)
        engine.play(track: track, inQueue: [track])

        try await waitUntil("track finishes loading") {
            engine.currentTrack?.id == track.id && !engine.isLoading
        }

        let calls = await resolver.calls(for: track.id)
        #expect(calls.count == 1)
        #expect(calls.first?.preferProgressiveMP4 == true)
        #expect(engine.currentAsset?.isHLS == false)
    }

    @Test("DualDeckAudioEngine uses single resolve with preferProgressiveMP4 false when DSP tap is inactive")
    func initialResolveUsesSingleNonProgressiveRequestWithoutDSP() async throws {
        let resolver = RecordingStubStreams(fileURL: silenceURL, supportsProgressiveToggle: true)
        let engine = DualDeckAudioEngine(streams: resolver)
        defer { engine.stop() }

        let dsp = AudioDSPSettings()
        #expect(!dsp.needsTap)
        engine.dspSettings = dsp

        let track = Track(id: "plain-track", title: "Plain Track", durationSeconds: 3)
        engine.play(track: track, inQueue: [track])

        try await waitUntil("plain track finishes loading") {
            engine.currentTrack?.id == track.id && !engine.isLoading
        }

        let calls = await resolver.calls(for: track.id)
        #expect(calls.count == 1)
        #expect(calls.first?.preferProgressiveMP4 == false)
        #expect(engine.currentAsset?.isHLS == true)
    }

    @Test("Playback commit does not block on LiveAudioFormat.inspect and populates liveAudioFormat asynchronously")
    func commitDoesNotBlockOnFormatInspectionAndPopulatesAsync() async throws {
        let resolver = RecordingStubStreams(fileURL: silenceURL, supportsProgressiveToggle: true)
        let engine = DualDeckAudioEngine(streams: resolver)
        defer { engine.stop() }

        var dsp = AudioDSPSettings()
        dsp.keepsSound = true
        engine.dspSettings = dsp

        let commitFormatLock = OSAllocatedUnfairLock<LiveAudioFormat?>(initialState: nil)
        let didObserveCommitLock = OSAllocatedUnfairLock(initialState: false)
        engine.onPlaybackStateChanged = { [weak engine] track, isPlaying, _, _ in
            guard let engine,
                  track?.id == "deferred-fmt",
                  !engine.isLoading,
                  engine.currentAsset != nil,
                  engine.activeDeck.currentItem != nil,
                  isPlaying else { return }
            let captured = engine.liveAudioFormat
            didObserveCommitLock.withLock { didObserved in
                if !didObserved {
                    didObserved = true
                    commitFormatLock.withLock { $0 = captured }
                }
            }
        }

        let track = Track(id: "deferred-fmt", title: "Deferred Format", durationSeconds: 3)
        engine.play(track: track, inQueue: [track])

        try await waitUntil("playback commits") {
            didObserveCommitLock.withLock { $0 }
        }
        // At commit time, liveAudioFormat must still be nil (inspection was not awaited before replaceCurrentItem).
        #expect(commitFormatLock.withLock { $0 } == nil)

        // Immediately after commit, background inspection populates liveAudioFormat and liveSampleRateHz.
        try await waitUntil("liveAudioFormat populated asynchronously") {
            engine.liveAudioFormat != nil && engine.liveSampleRateHz > 0
        }

        let liveFormat = try #require(engine.liveAudioFormat)
        #expect(liveFormat.isLossless)
        #expect(liveFormat.channelCount == 1)
        #expect(liveFormat.sampleRateHz == 44_100)
        #expect(engine.liveSampleRateHz == 44_100)
    }

    @Test("LiveAudioFormat.inspect(track:) and AudioDSPProcessor.makeAudioMix(for:) reuse a single AVAssetTrack")
    func directTrackInspectionAndAudioMixReuse() async throws {
        let avAsset = AVURLAsset(url: silenceURL)
        let tracks = try await avAsset.loadTracks(withMediaType: .audio)
        let audioTrack = try #require(tracks.first)

        let fromTrack = await LiveAudioFormat.inspect(track: audioTrack)
        let fromAsset = await LiveAudioFormat.inspect(asset: avAsset)
        let expected = try #require(fromAsset)
        #expect(fromTrack == expected)
        #expect(expected.isLossless)
        #expect(expected.channelCount == 1)
        #expect(expected.sampleRateHz == 44_100)

        let processor = AudioDSPProcessor(initialSettings: AudioDSPSettings())
        let mix = try #require(processor.makeAudioMix(for: audioTrack))
        #expect(mix.inputParameters.count == 1)
        #expect(mix.inputParameters.first?.audioTapProcessor != nil)
    }
}

// MARK: - Test Doubles & Helpers

private actor Counter {
    private(set) var value = 0
    func increment() { value += 1 }
}

private actor RecordingStubStreams: StreamResolving {
    struct ResolveCall: Sendable {
        let videoId: String
        let quality: AudioQuality
        let preferProgressiveMP4: Bool
    }

    private let fileURL: URL
    private let supportsProgressiveToggle: Bool
    private var recordedCalls: [ResolveCall] = []

    init(fileURL: URL, supportsProgressiveToggle: Bool) {
        self.fileURL = fileURL
        self.supportsProgressiveToggle = supportsProgressiveToggle
    }

    func resolve(videoId: String, quality: AudioQuality, preferProgressiveMP4: Bool) async throws -> StreamAsset {
        recordedCalls.append(ResolveCall(videoId: videoId, quality: quality, preferProgressiveMP4: preferProgressiveMP4))
        return StreamAsset(
            videoId: videoId,
            url: fileURL,
            mimeType: "audio/wav",
            bitrateKbps: 128,
            loudnessDb: nil,
            clientName: "STUB",
            mediaHeaders: [:],
            isHLS: supportsProgressiveToggle ? !preferProgressiveMP4 : false
        )
    }

    func calls(for videoId: String) -> [ResolveCall] {
        recordedCalls.filter { $0.videoId == videoId }
    }

    func prefetch(videoIds: [String], quality: AudioQuality, preferProgressiveMP4: Bool) {}
    func invalidate(videoId: String) {}
    func clearCache() {}
}

private func song(_ id: String, artist: String) -> Track {
    Track(id: id, title: id, artists: [ArtistRef(name: artist)])
}

private func trackSection(_ title: String, _ songs: [Track]) -> HomeSection {
    HomeSection(title: title, items: songs.map(HomeItem.track))
}

private func makeHomeSource(pages: [[String]], moods: [String: [String]]) -> HomeFeed.Source {
    HomeFeed.Source(
        page: { token in
            let index = token.flatMap(Int.init) ?? 0
            let rows = pages[index].map { name in
                trackSection(name, (0..<6).map { song("\(name)-\($0)", artist: "\(name)-artist-\($0)") })
            }
            return (rows, index + 1 < pages.count ? String(index + 1) : nil)
        },
        moods: {
            moods.keys.sorted().map { MoodCategory(title: $0, browseId: $0, params: nil) }
        },
        moodRows: { mood in
            (moods[mood.title] ?? []).map { name in
                HomeSection(
                    title: name,
                    items: (0..<8).map {
                        .playlist(PlaylistSummary(id: "\(name)-\($0)", title: name, subtitle: nil, artworkURL: nil, isAlbum: false))
                    }
                )
            }
        },
        mix: { seed in
            [seed] + (0..<8).map { song("common-\($0)", artist: "Common") } + (0..<10).map { song("\(seed.id)-mix-\($0)", artist: "\(seed.id)-\($0)") }
        }
    )
}
