import Foundation
import RushCore
import Testing
@testable import KresUI

@Suite("AppState disliked track cache", .serialized)
@MainActor
final class AppStateCacheTests {
    private let savedDisliked: Any?

    init() {
        savedDisliked = UserDefaults.standard.object(forKey: AppState.dislikedStorageKey)
        UserDefaults.standard.removeObject(forKey: AppState.dislikedStorageKey)
    }

    isolated deinit {
        UserDefaults.standard.set(savedDisliked, forKey: AppState.dislikedStorageKey)
    }

    @Test("AppState loads dislikedTrackIds into memory on init and serves O(1) lookups")
    func initLoadsCacheAndReadsFromMemory() {
        UserDefaults.standard.set(["track-b", "track-a"], forKey: AppState.dislikedStorageKey)
        let state = AppState()

        #expect(state.dislikedTrackIds == Set(["track-a", "track-b"]))
        #expect(state.isTrackDisliked("track-a"))
        #expect(state.isTrackDisliked("track-b"))
        #expect(!state.isTrackDisliked("track-c"))

        // Mutating UserDefaults externally must not affect in-memory Set lookups.
        UserDefaults.standard.set(["track-external"], forKey: AppState.dislikedStorageKey)
        #expect(state.isTrackDisliked("track-a"))
        #expect(!state.isTrackDisliked("track-external"))
    }

    @Test("toggleDislike updates both in-memory Set cache and UserDefaults persistence")
    func toggleDislikeSyncsCacheAndDefaults() {
        let state = AppState()
        let first = Track(id: "local:song-1", title: "Song 1")
        let second = Track(id: "local:song-2", title: "Song 2")

        #expect(!state.isTrackDisliked(first.id))
        state.toggleDislike(track: second)
        state.toggleDislike(track: first)

        #expect(state.dislikedTrackIds == Set([first.id, second.id]))
        #expect(state.isTrackDisliked(first.id))
        #expect(state.isTrackDisliked(second.id))
        #expect(UserDefaults.standard.stringArray(forKey: AppState.dislikedStorageKey) == [first.id, second.id])

        // Re-toggling removes from both cache and UserDefaults.
        state.toggleDislike(track: first)
        #expect(state.dislikedTrackIds == Set([second.id]))
        #expect(!state.isTrackDisliked(first.id))
        #expect(UserDefaults.standard.stringArray(forKey: AppState.dislikedStorageKey) == [second.id])

        // Fresh instance restores persisted set on init.
        let reloaded = AppState()
        #expect(reloaded.dislikedTrackIds == Set([second.id]))
        #expect(reloaded.isTrackDisliked(second.id))
        #expect(!reloaded.isTrackDisliked(first.id))
    }

    @Test("DualDeckAudioEngine isTrackDisliked closure delegates to cached AppState state")
    func engineHookUsesCachedDislikes() {
        UserDefaults.standard.set(["cached-bad"], forKey: AppState.dislikedStorageKey)
        let state = AppState()
        #expect(state.engine.isTrackDisliked?("cached-bad") == true)
        #expect(state.engine.isTrackDisliked?("cached-good") == false)
    }
}
