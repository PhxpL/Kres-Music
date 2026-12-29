import Foundation
import Observation
import RushCore

/// Isolated search model for Quick Search driven by Settings › General › Quick Search preferences.
@MainActor
@Observable
final class QuickSearchModel {
    var query: String = ""
    var tracks: [Track] = []
    var selectedIndex: Int = 0
    var isSearching: Bool = false
    var errorMessage: String?

    /// Optional extra provider hook (e.g. Subsonic/Navidrome).
    var extraSearchProvider: (@Sendable (String) async -> [Track])?

    private var searchTask: Task<Void, Never>?
    private var lastTrimmedQuery: String = ""

    var selectedTrack: Track? {
        guard tracks.indices.contains(selectedIndex) else { return nil }
        return tracks[selectedIndex]
    }

    func reset() {
        searchTask?.cancel()
        searchTask = nil
        query = ""
        lastTrimmedQuery = ""
        tracks = []
        selectedIndex = 0
        isSearching = false
        errorMessage = nil
    }

    func updateQuery(_ newValue: String, appState: AppState) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        query = newValue
        if trimmed == lastTrimmedQuery {
            if trimmed.isEmpty {
                searchTask?.cancel()
                searchTask = nil
                if !tracks.isEmpty { tracks = [] }
                if selectedIndex != 0 { selectedIndex = 0 }
                if isSearching { isSearching = false }
                if errorMessage != nil { errorMessage = nil }
            }
            return
        }
        lastTrimmedQuery = trimmed
        if errorMessage != nil { errorMessage = nil }
        searchTask?.cancel()

        let custom = appState.customization
        let maxResults = custom.quickSearchMaxResults
        guard !trimmed.isEmpty else {
            if !tracks.isEmpty { tracks = [] }
            if selectedIndex != 0 { selectedIndex = 0 }
            if isSearching { isSearching = false }
            return
        }

        // 1. Instant local matches (0ms)
        let instant = custom.quickSearchIncludeLocal ? appState.songIndex.matches(trimmed, limit: min(6, maxResults)) : []
        if tracks != instant { tracks = instant }
        if selectedIndex != 0 { selectedIndex = 0 }

        let includeYouTube = custom.quickSearchIncludeYouTube
        let includeSubsonic = custom.quickSearchIncludeSubsonic
        guard includeYouTube || includeSubsonic else {
            if isSearching { isSearching = false }
            return
        }

        if !isSearching { isSearching = true }
        let scores = appState.songIndex.scores
        let debounceMs = custom.quickSearchDebounceMs
        let extraProvider = includeSubsonic ? extraSearchProvider : nil

        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(debounceMs))
            guard !Task.isCancelled else { return }

            async let ytTask: [Track] = {
                guard includeYouTube else { return [] }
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
                if merged.count >= maxResults { break }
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
