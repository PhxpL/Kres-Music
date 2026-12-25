import Foundation
import Testing
@testable import RushCore

private func songs(_ ids: String) -> [Track] {
    ids.split(separator: " ").map { Track(id: String($0), title: String($0), durationSeconds: 100) }
}

private func spot(_ id: String?, at index: Int, position: TimeInterval = 30, shuffled: Bool = false, repeats: RepeatMode = .off) -> SavedSpot {
    SavedSpot(trackId: id, index: index, position: position, isShuffled: shuffled, repeatMode: repeats)
}

@Suite("The queue is kept for the next launch")
struct PlaybackStoreTests {
    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("queue-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    @Test("What was saved comes back, and only this user can read it")
    func roundTrip() async throws {
        try await withFolder { folder in
            let queue = SavedQueue(tracks: songs("b a"), unshuffled: songs("a b"))
            let place = spot("a", at: 1, shuffled: true, repeats: .all)
            await PlaybackStore(folder: folder).save(queue: queue, revision: 1, spot: place)

            let last = try #require(await PlaybackStore(folder: folder).load())
            #expect(last.queue == queue)
            #expect(last.spot == place)
            for name in ["queue.json", "queue-spot.json"] {
                let path = folder.appendingPathComponent(name).path
                let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber
                #expect(mode?.intValue == 0o600)
            }
        }
    }

    @Test("A new spot leaves the songs alone, and a late save about an older queue is dropped")
    func order() async throws {
        try await withFolder { folder in
            let store = PlaybackStore(folder: folder)
            await store.save(queue: SavedQueue(tracks: songs("a b")), revision: 2, spot: spot("a", at: 0))
            await store.save(queue: nil, revision: 2, spot: spot("b", at: 1))
            await store.save(queue: SavedQueue(tracks: songs("old")), revision: 1, spot: spot("old", at: 0))
            let last = try #require(await store.load())
            #expect(last.queue.tracks.map(\.id) == ["a", "b"])
            #expect(last.spot.trackId == "b")
        }
    }

    @Test("Nothing saved, or a damaged file, means an empty player")
    func nothingUsable() async throws {
        try await withFolder { folder in
            let store = PlaybackStore(folder: folder)
            #expect(await store.load()?.queue == nil)
            await store.save(queue: SavedQueue(tracks: songs("a")), revision: 1, spot: spot("a", at: 0))
            try Data("{".utf8).write(to: folder.appendingPathComponent("queue.json"))
            #expect(await store.load()?.queue == nil)
        }
    }

    @Test("The song is found again even when its number no longer fits")
    func findingThePlace() throws {
        let queue = songs("a b c")
        let moved = try #require(spot("c", at: 0).place(in: queue))
        #expect(moved.index == 2 && moved.position == 30)
        let gone = try #require(spot("x", at: 9).place(in: queue))
        #expect(gone.index == 0 && gone.position == 0)
        let ended = try #require(spot("b", at: 1, position: 98).place(in: queue))
        #expect(ended.index == 1 && ended.position == 0)
        #expect(spot(nil, at: 0).place(in: [])?.index == nil)
    }
}

/// In the engine suite, so these never run while another test changes the player's saved settings.
extension EngineRegressionTests {
    @Test("The last queue comes back paused, and play goes on from the same second")
    func restoring() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: ["b": silence]))
        defer { engine.stop() }
        // The file lasts ten seconds.
        let queue = ["a", "b", "c"].map { Track(id: $0, title: $0) }
        #expect(engine.restore(SavedQueue(tracks: queue), at: spot("b", at: 1, position: 4, repeats: .all)))
        #expect(engine.currentTrack?.id == "b")
        #expect(!engine.isPlaying && !engine.isLoading)
        #expect(engine.activeDeck.currentItem == nil)
        #expect(engine.position == 4)
        #expect(engine.repeatMode == .all)

        engine.resume()
        try await wait("it plays") { engine.isPlaying && !engine.isLoading && engine.position > 4 }
        #expect(engine.position < 7)
    }

    @Test("A song that came without its length still shows it after a relaunch")
    func restoringLength() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        let saved = SavedSpot(trackId: "a", index: 0, position: 11, duration: 200, isShuffled: false, repeatMode: .off)
        engine.restore(SavedQueue(tracks: [Track(id: "a", title: "a")]), at: saved)
        #expect(engine.duration == 200)
        #expect(engine.position == 11)
        #expect(engine.savedSpot == saved)
    }

    @Test("Turning shuffle off after a relaunch brings back the first order")
    func restoringShuffle() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.restore(SavedQueue(tracks: songs("c a b"), unshuffled: songs("a b c")), at: spot("c", at: 0, shuffled: true))
        #expect(engine.isShuffleEnabled)
        #expect(engine.savedQueue.unshuffled?.map(\.id) == ["a", "b", "c"])
        engine.toggleShuffle()
        #expect(engine.queue.map(\.id) == ["a", "b", "c"])
        #expect(engine.currentIndex == 2)
    }

    @Test("A song started before the last queue is back is not replaced")
    func restoringTooLate() {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.play(track: songs("x")[0])
        #expect(!engine.restore(SavedQueue(tracks: songs("a b")), at: spot("a", at: 0)))
        #expect(engine.queue.map(\.id) == ["x"])
    }

    // MARK: - Songs that will not play

    private func quickEngine(files: [String: URL], broken: Set<String> = []) -> DualDeckAudioEngine {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: files, broken: broken))
        engine.failedSongPause = .milliseconds(20)
        return engine
    }

    @Test("A song that will not play is passed over and the music goes on", arguments: [true, false])
    func passingOver(failsToLoad: Bool) async throws {
        let dead = URL(fileURLWithPath: "/nonexistent/dead.wav")
        let engine = quickEngine(files: failsToLoad ? ["c": silence] : ["b": dead, "c": silence], broken: failsToLoad ? ["b"] : [])
        defer { engine.stop() }
        engine.play(track: songs("b")[0], inQueue: songs("a b c"))
        try await wait("c plays") { engine.currentTrack?.id == "c" && engine.isPlaying && !engine.isLoading }
        #expect(engine.errorMessage == nil)
    }

    @Test("When nothing plays, it stops after three songs instead of running through the queue")
    func givingUp() async throws {
        let engine = quickEngine(files: [:], broken: ["a", "b", "c", "d", "e"])
        engine.play(track: songs("a")[0], inQueue: songs("a b c d e"))
        try await wait("it gives up") { engine.currentTrack?.id == "c" && engine.errorMessage != nil }
        try await Task.sleep(for: .milliseconds(100))
        #expect(engine.currentTrack?.id == "c")
        #expect(!engine.isPlaying)
    }

    @Test("Pausing on the failed song keeps it there")
    func pausingInstead() async throws {
        let engine = quickEngine(files: ["b": silence], broken: ["a"])
        engine.failedSongPause = .milliseconds(100)
        engine.play(track: songs("a")[0], inQueue: songs("a b"))
        try await wait("a fails") { engine.errorMessage != nil }
        engine.pause()
        try await Task.sleep(for: .milliseconds(250))
        #expect(engine.currentTrack?.id == "a")
    }

    @Test("A lost connection is not the song's fault")
    func connectionLoss() {
        #expect(DualDeckAudioEngine.isConnectionLoss(URLError(.notConnectedToInternet)))
        #expect(!DualDeckAudioEngine.isConnectionLoss(URLError(.resourceUnavailable)))
        #expect(!DualDeckAudioEngine.isConnectionLoss(InnerTubeError.unplayable("Video unavailable")))
    }
}
