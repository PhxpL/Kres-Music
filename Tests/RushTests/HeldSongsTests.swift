import Foundation
import Testing
@testable import RushCore

private func songs(_ ids: String) -> [Track] {
    ids.split(separator: " ").map { Track(id: String($0), title: String($0)) }
}

private func ids(_ tracks: [Track]) -> String { tracks.map(\.id).joined(separator: " ") }

@Suite("Guest songs keep their place in the queue")
struct HeldSongsTests {
    private func insert(
        _ id: String, at offset: Int, into queue: String, current: Int, held: Set<String> = [], incoming: String? = nil
    ) -> (queue: [Track], currentIndex: Int) {
        HeldSongs.inserting(
            songs(id)[0], at: offset, queue: songs(queue), currentIndex: current,
            held: held, incoming: incoming.map { songs($0)[0] }
        )
    }

    @Test("A guest song goes after the current song and the guest songs before it")
    func offsets() {
        #expect(ids(insert("m", at: 0, into: "a b c", current: 0).queue) == "a m b c")
        #expect(ids(insert("l", at: 1, into: "a m b c", current: 0, held: ["m"]).queue) == "a m l b c")
        #expect(ids(insert("l", at: 0, into: "a m b c", current: 0, held: ["m"]).queue) == "a l m b c")
    }

    @Test("Songs the host puts first do not change whose turn it is")
    func afterPlayNext() {
        #expect(ids(insert("l", at: 1, into: "a b m c", current: 0, held: ["m"]).queue) == "a b m l c")
    }

    @Test("A song already in the host's queue moves up instead of appearing twice")
    func copies() {
        let later = insert("m", at: 0, into: "a b m c", current: 0)
        #expect(ids(later.queue) == "a m b c")
        #expect(later.currentIndex == 0)
        let earlier = insert("m", at: 0, into: "m a b", current: 1)
        #expect(ids(earlier.queue) == "a m b")
        #expect(earlier.currentIndex == 0)
    }

    @Test("During a crossfade a guest song goes after the song fading in")
    func crossfade() {
        #expect(ids(insert("m", at: 0, into: "a b c", current: 0, incoming: "b").queue) == "a b m c")
        let wrapping = insert("m", at: 0, into: "a b c", current: 2, incoming: "a")
        #expect(ids(wrapping.queue) == "a m b c")
        #expect(wrapping.currentIndex == 3)
    }

    @Test("Waiting songs are put back after the new song, once")
    func placing() {
        let placed = HeldSongs.placing(songs("m l"), in: songs("x y m"), after: 0)
        #expect(ids(placed.queue) == "x m l y")
        let shifted = HeldSongs.placing(songs("m"), in: songs("a m b c"), after: 3)
        #expect(ids(shifted.queue) == "a b c m")
        #expect(shifted.currentIndex == 2)
    }

    @Test("After similar songs are fetched, the very next song plays")
    func afterAutoPlay() {
        #expect(DualDeckAudioEngine.indexAfterAutoPlay(currentIndex: 0, count: 3) == 1)
        #expect(DualDeckAudioEngine.indexAfterAutoPlay(currentIndex: 0, count: 1) == nil)
    }
}

/// In the engine suite, so these never run while another test changes the player's saved settings.
extension EngineRegressionTests {
    /// Host songs `host`, playing the one at `index`, with guest songs waiting after it.
    private func party(
        _ host: String, at index: Int = 0, guests: String, files: [String: URL] = [:], broken: Set<String> = []
    ) async throws -> DualDeckAudioEngine {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: files, broken: broken))
        let queue = songs(host)
        engine.play(track: queue[index], inQueue: queue)
        try await wait("the song is set") { engine.currentTrack?.id == queue[index].id }
        for (offset, song) in songs(guests).enumerated() { engine.insertHeld(song, at: offset) }
        return engine
    }

    @Test("Starting another album keeps the guest songs waiting")
    func replacingKeepsGuestSongs() async throws {
        let engine = try await party("a b", guests: "m")
        engine.play(track: songs("x")[0], inQueue: songs("x y"))
        #expect(ids(engine.queue) == "x m y")
        engine.play(track: songs("z")[0])
        #expect(ids(engine.queue) == "z m")
        #expect(engine.leadTrack?.id == "z")
        #expect(ids(engine.upcomingHeld) == "m")
    }

    @Test("Shuffle moves only the host's songs, and turning it off restores their order")
    func shufflingKeepsGuestSongs() async throws {
        let engine = try await party("a b c d e f", guests: "m l")
        engine.toggleShuffle()
        #expect(ids(engine.queue).hasPrefix("a m l "))
        #expect(engine.queue.count == 8)
        engine.toggleShuffle()
        #expect(ids(engine.queue) == "a m l b c d e f")
    }

    @Test("A song added while shuffle is on survives turning it off")
    func addingWhileShuffled() async throws {
        let engine = try await party("a b c", guests: "")
        engine.toggleShuffle()
        engine.insertHeld(songs("m")[0], at: 0)
        engine.toggleShuffle()
        #expect(ids(engine.queue) == "a m b c")
    }

    @Test("Jumping ahead takes the waiting guest songs along")
    func jumpingKeepsGuestSongs() async throws {
        let engine = try await party("a b c", guests: "m")
        engine.playQueueItem(at: 3)
        #expect(ids(engine.queue) == "a b c m")
        #expect(engine.queue[engine.currentIndex].id == "c")

        let other = try await party("a b", guests: "m l")
        other.playQueueItem(at: 2)
        #expect(ids(other.queue) == "a l m b")
        #expect(other.queue[other.currentIndex].id == "l")
    }

    @Test("The first song added to an empty queue starts playing")
    func addingToNothing() async throws {
        let engine = DualDeckAudioEngine(streams: StubStreams(files: [:]))
        engine.insertHeld(songs("m")[0], at: 0)
        #expect(engine.leadTrack?.id == "m")
        try await wait("it starts") { engine.currentTrack?.id == "m" }
    }

    @Test("A guest song starts by itself when the queue had run out")
    func addingAfterTheEnd() async throws {
        let engine = try await party("a", guests: "", files: ["a": silence, "m": silence])
        try await wait("a plays") { engine.isPlaying && !engine.isLoading }
        engine.next()
        #expect(!engine.isPlaying)
        engine.insertHeld(songs("m")[0], at: 0)
        try await wait("m plays") { engine.currentTrack?.id == "m" && engine.isPlaying }
        engine.stop()
    }

    @Test("A guest song does not undo the host's pause")
    func addingWhilePaused() async throws {
        let engine = try await party("a", guests: "", files: ["a": silence])
        try await wait("a plays") { engine.isPlaying && !engine.isLoading }
        engine.pause()
        engine.insertHeld(songs("m")[0], at: 0)
        try await Task.sleep(for: .milliseconds(100))
        #expect(engine.currentTrack?.id == "a")
        #expect(!engine.isPlaying)
    }

    @Test("A guest song the host drags down stays there and does not hold up the next one")
    func draggedDown() async throws {
        let engine = try await party("a b c d", guests: "m")
        engine.moveQueueItem(from: 1, to: 3)
        engine.insertHeld(songs("l")[0], at: 1)
        #expect(ids(engine.queue) == "a l b c m d")
        engine.insertHeld(songs("n")[0], at: 0)
        #expect(ids(engine.queue) == "a n l b c m d")
    }

    @Test("A guest song that has played does not wait again when the new queue holds it too")
    func playedSongInNewQueue() async throws {
        let engine = try await party("h", guests: "m")
        engine.playQueueItem(at: 1)
        engine.play(track: songs("x")[0], inQueue: songs("x a b m c"))
        #expect(engine.upcomingHeld.isEmpty)
        engine.insertHeld(songs("l")[0], at: 0)
        #expect(ids(engine.queue) == "x l a b m c")
    }

    @Test("A guest song that has played does not wait again when the queue starts over")
    func playedSongAfterWrap() async throws {
        let engine = try await party("a b", at: 1, guests: "m")
        engine.repeatMode = .all
        engine.playQueueItem(at: 2)
        engine.next()
        #expect(engine.leadTrack?.id == "a")
        #expect(engine.upcomingHeld.isEmpty)
        engine.insertHeld(songs("l")[0], at: 0)
        #expect(ids(engine.queue) == "a l b m")
    }

    @Test("While the queue fades back to its start, the song fading out is not waiting")
    func playedSongDuringWrap() async throws {
        let engine = try await party("a", guests: "m", files: ["a": silence, "m": silence])
        defer { engine.stop() }
        engine.repeatMode = .all
        engine.playQueueItem(at: 1)
        try await wait("m plays") { engine.currentTrack?.id == "m" && engine.isPlaying && !engine.isLoading && engine.duration > 0 }
        engine.crossfadeSeconds = 5
        engine.seek(to: 5.5)
        try await wait("a fades in") { engine.leadTrack?.id == "a" && engine.currentTrack?.id == "m" }
        #expect(engine.upcomingHeld.isEmpty)
        engine.insertHeld(songs("l")[0], at: 0)
        #expect(ids(engine.queue) == "a l m")
    }

    @Test("A guest song that cannot be loaded is passed over")
    func skippingBrokenSong() async throws {
        let engine = try await party("a", guests: "m l", files: ["a": silence, "l": silence], broken: ["m"])
        defer { engine.stop() }
        engine.next()
        try await wait("l plays") { engine.currentTrack?.id == "l" && engine.isPlaying }
    }

    @Test("A guest song whose file turns out unplayable is passed over")
    func skippingUnplayableFile() async throws {
        let dead = URL(fileURLWithPath: "/nonexistent/dead.wav")
        let engine = try await party("a", guests: "m l", files: ["a": silence, "m": dead, "l": silence])
        defer { engine.stop() }
        engine.next()
        try await wait("l plays") { engine.currentTrack?.id == "l" && engine.isPlaying }
    }

    @Test("After a song that failed, the next one a guest adds starts by itself")
    func addingAfterFailure() async throws {
        for host in ["a", "x"] {
            let engine = try await party(host, guests: host == "a" ? "m" : "", files: ["a": silence, "l": silence], broken: ["m", "x"])
            if host == "a" { engine.next() }
            try await wait("the song fails") { engine.errorMessage != nil && !engine.isPlaying }
            engine.insertHeld(songs("l")[0], at: 0)
            try await wait("l plays") { engine.currentTrack?.id == "l" && engine.isPlaying }
            engine.stop()
        }
    }

    @Test("Without a connection the guest songs are not all thrown away")
    func offline() async throws {
        let engine = try await party("a", guests: "m l n o p", files: ["a": silence], broken: ["m", "l", "n", "o", "p"])
        engine.next()
        try await wait("it gives up") { engine.currentTrack?.id == "n" && engine.errorMessage != nil }
        try await Task.sleep(for: .milliseconds(100))
        #expect(ids(engine.upcomingHeld) == "o p")
    }

    @Test("Clearing the queue clears guest songs too")
    func clearingRemovesGuestSongs() async throws {
        let engine = try await party("a b", guests: "m")
        engine.clearUpcomingQueue()
        #expect(ids(engine.queue) == "a")
        #expect(engine.upcomingHeld.isEmpty)
    }

    @Test("A guest song that was only fading in is not lost when the host starts an album")
    func replacingDuringCrossfade() async throws {
        let engine = try await party("a", guests: "m", files: ["a": silence, "m": silence, "x": silence])
        defer { engine.stop() }
        try await wait("a plays") { engine.isPlaying && !engine.isLoading && engine.duration > 0 }
        engine.crossfadeSeconds = 5
        engine.seek(to: 5.5)
        try await wait("m fades in") { engine.leadTrack?.id == "m" && engine.currentTrack?.id == "a" }
        engine.play(track: songs("x")[0], inQueue: songs("x y"))
        #expect(ids(engine.queue) == "x m y")
    }

    @Test("Taking out a guest's songs leaves the one playing and everyone else's")
    func removingGuestSongs() async throws {
        let engine = try await party("a b", guests: "m l n")
        engine.playQueueItem(at: 1)
        engine.removeHeld(["m", "n"])
        #expect(ids(engine.queue) == "a m l b")
        #expect(engine.queue[engine.currentIndex].id == "m")
    }
}
