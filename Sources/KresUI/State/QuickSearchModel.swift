import Foundation
import Observation
import RushCore

/// Isolated search model for the Global Quick Search Overlay so typing over another app
/// never overwrites the main window's Search screen state.
@MainActor
@Observable
final class QuickSearchModel {
    var query: String = ""
    var tracks: [Track] = []
    var selectedIndex: Int = 0
    var isSearching: Bool = false
    var errorMessage: String?

    /// Optional extra provider hook (e.g. Subsonic/Navidrome in Phase 5).
    var extraSearchProvider: (@Sendable (String) async -> [Track])?

    private var searchTask: Task<Void, Never>?

    var selectedTrack: Track? {
        guard tracks.indices.contains(selectedIndex) else { return nil }
        return tracks[selectedIndex]
    }

    func reset() {
        searchTask?.cancel()
        searchTask = nil
        query = ""
        tracks = []
        selectedIndex = 0
        isSearching = false
        errorMessage = nil
    }

    func updateQuery(_ newValue: String, appState: AppState) {
        query = newValue
        errorMessage = nil
        searchTask?.cancel()

        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            tracks = Array(appState.engine.queue.prefix(6))
            selectedIndex = 0
            isSearching = false
            return
        }

        // 1. Instant local matches (0ms) from SongIndex (played, liked, downloaded) + current queue
        let instant = appState.songIndex.matches(trimmed, limit: 6)
        tracks = instant
        selectedIndex = 0
        isSearching = true

        // 2. Debounced remote YouTube Music + optional Subsonic search
        let scores = appState.songIndex.scores
        let extraProvider = extraSearchProvider
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }

            async let ytTask: [Track] = {
                do {
                    let found = try await InnerTubeClient.shared.search(query: trimmed, filter: .songs)
                    return SearchRanking.reordered(found.tracks, for: trimmed, scores: scores)
                } catch {
                    return []
                }
            }()

            async let extraTask: [Track] = {
                guard let extraProvider else { return [] }
                return await extraProvider(trimmed)
            }()

            let (ytTracks, extraTracks) = await (ytTask, extraTask)
            guard !Task.isCancelled, let self else { return }

            var merged: [Track] = []
            var seen = Set<String>()
            for track in instant + extraTracks + ytTracks {
                if seen.insert(track.id).inserted {
                    merged.append(track)
                }
                if merged.count >= 12 { break }
            }

            self.tracks = merged
            self.selectedIndex = min(self.selectedIndex, max(0, merged.count - 1))
            self.isSearching = false
        }
    }

    func moveSelection(delta: Int) {
        guard !tracks.isEmpty else {
            selectedIndex = 0
            return
        }
        let next = (selectedIndex + delta) % tracks.count
        selectedIndex = next < 0 ? next + tracks.count : next
    }
}
