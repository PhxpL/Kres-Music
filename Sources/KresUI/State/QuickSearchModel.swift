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
        guard trimmed != lastTrimmedQuery else {
            if trimmed.isEmpty { resetResults() }
            return
        }
        lastTrimmedQuery = trimmed
        if errorMessage != nil { errorMessage = nil }
        searchTask?.cancel()

        let custom = appState.customization
        let maxResults = custom.quickSearchMaxResults
        guard !trimmed.isEmpty else {
            resetResults()
            return
        }

        if let link = MusicTrackLink(trimmed) {
            resolveTrackLink(link, maxResults: maxResults)
            return
        }

        let instant = custom.quickSearchIncludeLocal ? appState.songIndex.matches(trimmed, limit: min(6, maxResults)) : []
        if tracks != instant { tracks = instant }
        if selectedIndex != 0 { selectedIndex = 0 }

        startRemoteSearch(trimmed: trimmed, instant: instant, appState: appState)
    }

    private func resetResults() {
        searchTask?.cancel()
        searchTask = nil
        if !tracks.isEmpty { tracks = [] }
        if selectedIndex != 0 { selectedIndex = 0 }
        if isSearching { isSearching = false }
        if errorMessage != nil { errorMessage = nil }
    }

    private func startRemoteSearch(trimmed: String, instant: [Track], appState: AppState) {
        let custom = appState.customization
        let maxResults = custom.quickSearchMaxResults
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
                if seen.insert(track.id).inserted { merged.append(track) }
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

    private func resolveTrackLink(_ link: MusicTrackLink, maxResults: Int) {
        if !isSearching { isSearching = true }
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            do {
                let resolved = try await MusicLinkResolver.shared.resolve(link)
                guard !Task.isCancelled, let self else { return }
                self.tracks = Array(resolved.tracks.prefix(maxResults))
                self.selectedIndex = 0
                self.errorMessage = nil
                self.isSearching = false
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.tracks = []
                self.selectedIndex = 0
                self.errorMessage = error.localizedDescription
                self.isSearching = false
            }
        }
    }
}
