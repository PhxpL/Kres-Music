import Foundation
import Testing
@testable import RushCore

@Suite("Counting plays for the listening history")
struct PlayTrackerTests {
    /// Plays a song second by second, because one step counts for at most five seconds.
    private struct Player {
        var tracker = PlayTracker()
        var now = Date(timeIntervalSince1970: 1_000_000)
        var length: TimeInterval = 200

        mutating func begin(_ id: String = "a", length: TimeInterval = 200, isPrivate: Bool = false, isParty: Bool = false) {
            self.length = length
            let track = Track(id: id, title: id, durationSeconds: length)
            tracker.begin(track, isPlaying: true, isPrivate: isPrivate, isParty: isParty, at: now)
        }

        mutating func run(_ seconds: Int, isPlaying: Bool = true, isPrivate: Bool = false, isParty: Bool = false) {
            for _ in 0..<seconds {
                now += 1
                tracker.update(duration: length, isPlaying: isPlaying, isPrivate: isPrivate, isParty: isParty, at: now)
            }
        }

        mutating func finish(isPrivate: Bool = false, isParty: Bool = false) -> PlayTracker.Play? {
            tracker.finish(isPrivate: isPrivate, isParty: isParty, at: now)
        }
    }

    @Test("A play counts after 30 seconds, or most of a short song", arguments: [
        (200.0, 40, UInt64(40_000), false), (200.0, 180, UInt64(180_000), true), (30.0, 26, UInt64(26_000), true)
    ])
    func counts(length: TimeInterval, seconds: Int, listenedMs: UInt64, completed: Bool) {
        var player = Player()
        player.begin(length: length)
        player.run(seconds)
        let play = player.finish()
        #expect(play?.listenedMs == listenedMs)
        #expect(play?.completed == completed)
        #expect(play?.track.id == "a")
    }

    @Test("A song heard for 29 seconds does not count")
    func tooShort() {
        var player = Player()
        player.begin()
        player.run(29)
        let play = player.finish()
        #expect(play == nil)
    }

    @Test("Paused time is not counted")
    func pausing() {
        var player = Player()
        player.begin()
        player.run(20)
        player.run(60, isPlaying: false)
        player.run(20)
        let play = player.finish()
        // The step that reports the pause still counts, the one that reports playing again does not.
        #expect(play?.listenedMs == 40_000)
    }

    @Test("Private at any moment keeps the whole song out")
    func privateSession() {
        var player = Player()
        player.begin()
        player.run(40)
        player.run(1, isPrivate: true)
        player.run(40)
        let play = player.finish()
        #expect(play == nil)
    }

    @Test("A song that was playing when the party started is a party song")
    func partyStartsMidSong() {
        var player = Player()
        player.begin()
        player.run(40)
        player.run(40, isParty: true)
        #expect(player.tracker.isPartySong)
        let play = player.finish(isParty: true)
        #expect(play == nil)
    }

    @Test("So is a song that plays on after the party ended")
    func partyEndsMidSong() {
        var player = Player()
        player.begin(isParty: true)
        player.run(40, isParty: true)
        player.run(40)
        #expect(player.tracker.isPartySong)
        let play = player.finish()
        #expect(play == nil)
    }

    @Test("The first song after the party counts again")
    func afterParty() {
        var player = Player()
        player.begin(isParty: true)
        player.run(40, isParty: true)
        _ = player.finish()
        player.begin("b")
        #expect(!player.tracker.isPartySong)
        player.run(40)
        let play = player.finish()
        #expect(play?.track.id == "b")
    }

    @Test("Clearing the history forgets what was heard so far")
    func restarting() {
        var player = Player()
        player.begin()
        player.run(40)
        player.tracker.restartCounting(isPlaying: true, at: player.now)
        player.run(20)
        let play = player.finish()
        #expect(play == nil)
    }
}
