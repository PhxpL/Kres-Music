import Observation
import os
@testable import RushCore
import SwiftUI
import Testing
@testable import KresUI

@Suite("Performance and stability optimizations", .serialized)
struct PerformanceAndStabilityTests {

    private static func track(
        _ id: String,
        title: String,
        artist: String,
        duration: TimeInterval
    ) -> Track {
        Track(id: id, title: title, artists: [ArtistRef(name: artist)], durationSeconds: duration)
    }

    // MARK: - ArtworkPalette

    @Test("ArtworkPalette precomputes onAccent and accentFill in public init and preserves Equatable")
    func artworkPaletteInitAndEquatable() {
        let darkAccent = Color(red: 0.12, green: 0.24, blue: 0.62)
        let secondary = Color(red: 0.40, green: 0.20, blue: 0.65)
        let mesh = [Color.black, Color.blue, Color.purple]

        let first = ArtworkPalette(accent: darkAccent, secondaryAccent: secondary, meshColors: mesh)
        let second = ArtworkPalette(accent: darkAccent, secondaryAccent: secondary, meshColors: mesh)
        let different = ArtworkPalette(
            accent: Color(red: 0.98, green: 0.94, blue: 0.55),
            secondaryAccent: secondary,
            meshColors: mesh
        )

        #expect(first == second)
        #expect(first != different)
        #expect(first.accent == darkAccent)
        #expect(first.secondaryAccent == secondary)
        #expect(first.meshColors == mesh)
        #expect(first.onAccent == .white)
        #expect(first.accentFill == darkAccent)
    }

    @Test("ArtworkPalette precomputed onAccent and accentFill maintain contrast across light and dark accents")
    func artworkPaletteLuminanceContrast() {
        let lightYellow = Color(red: 1.0, green: 0.95, blue: 0.60)
        let lightPalette = ArtworkPalette(accent: lightYellow, secondaryAccent: lightYellow, meshColors: [])
        #expect(lightPalette.onAccent == .black.opacity(0.86))
        #expect(lightPalette.accentFill == lightYellow)

        let brightOrange = Color(red: 1.0, green: 0.42, blue: 0.35)
        let orangePalette = ArtworkPalette(accent: brightOrange, secondaryAccent: brightOrange, meshColors: [])
        #expect(orangePalette.onAccent == .black.opacity(0.86))
        #expect(orangePalette.accentFill == brightOrange)

        let midRed = Color(red: 0.84, green: 0.26, blue: 0.35)
        let midPalette = ArtworkPalette(accent: midRed, secondaryAccent: midRed, meshColors: [])
        #expect(midPalette.onAccent == .white)
        let fillLuminance = Double(ArtworkPalette.luminance(of: midPalette.accentFill))
        #expect(1.05 / (fillLuminance + 0.05) >= 4.5)

        let deepBlack = Color.black
        let darkPalette = ArtworkPalette(accent: deepBlack, secondaryAccent: deepBlack, meshColors: [])
        #expect(darkPalette.onAccent == .white)
        #expect(darkPalette.accentFill == deepBlack)
    }

    // MARK: - PlaylistTrackEntry

    @Test("PlaylistTrackEntry assigns distinct stable identities for duplicate track IDs")
    func playlistTrackEntryDuplicateIdentities() {
        let tracks = [
            Self.track("dup", title: "Alpha", artist: "Artist B", duration: 210),
            Self.track("mid", title: "Beta", artist: "Artist A", duration: 180),
            Self.track("dup", title: "Alpha", artist: "Artist B", duration: 210),
            Self.track("tail", title: "Gamma", artist: "Artist C", duration: 120)
        ]

        let entries = PlaylistTrackEntry.makeEntries(from: tracks)
        #expect(entries.count == 4)
        #expect(Set(entries.map(\.id)).count == 4)
        #expect(entries.map(\.id) == ["dup#0", "mid#0", "dup#1", "tail#0"])
        #expect(entries.map(\.displayNumber) == [1, 2, 3, 4])
    }

    @Test("PlaylistTrackEntry preserves per-occurrence IDs and display numbers across filtering and sorting")
    func playlistTrackEntryFilterAndSortPreservesIdentity() {
        let tracks = [
            Self.track("dup", title: "Alpha Repeat", artist: "Zeta", duration: 300),
            Self.track("other", title: "Breeze", artist: "Alpha", duration: 150),
            Self.track("dup", title: "Alpha Repeat", artist: "Zeta", duration: 200),
            Self.track("another", title: "Delta", artist: "Beta", duration: 100)
        ]

        let entries = PlaylistTrackEntry.makeEntries(from: tracks)

        let filtered = PlaylistTrackEntry.filterAndSort(entries, query: "Alpha", sortMode: .defaultOrder)
        #expect(filtered.map(\.id) == ["dup#0", "other#0", "dup#1"])
        #expect(filtered.map(\.displayNumber) == [1, 2, 3])

        let sortedByDuration = PlaylistTrackEntry.filterAndSort(filtered, query: "Alpha", sortMode: .duration)
        #expect(sortedByDuration.map(\.id) == ["other#0", "dup#1", "dup#0"])
        #expect(sortedByDuration.map(\.displayNumber) == [2, 3, 1])

        let sortedAllByTitle = PlaylistTrackEntry.filterAndSort(entries, query: "", sortMode: .title)
        #expect(sortedAllByTitle.map(\.id) == ["dup#0", "dup#1", "other#0", "another#0"])
    }

    // MARK: - ActiveLineTracker.SyncKey

    @Test("ActiveLineTracker.SyncKey is invariant across non-seek position ticks and changes on seekRevision or lyric state")
    @MainActor
    func activeLineTrackerSyncKeyInvariance() {
        let savedRate = UserDefaults.standard.object(forKey: "rush.playbackRate")
        let state = AppState()
        let originalRate = state.engine.playbackRate
        let originalOffset = state.lyricsOffsetSeconds
        let originalPosition = state.engine.position
        defer {
            state.engine.playbackRate = originalRate
            state.lyricsOffsetSeconds = originalOffset
            state.engine.position = originalPosition
            UserDefaults.standard.set(savedRate, forKey: "rush.playbackRate")
        }

        let docA = LyricDocument(source: .lrclib, lines: [
            LyricLine(id: 0, startMs: 1000, endMs: 4000, text: "Line 1"),
            LyricLine(id: 1, startMs: 5000, endMs: 9000, text: "Line 2")
        ])
        let docB = LyricDocument(source: .lrclib, lines: [
            LyricLine(id: 0, startMs: 1000, endMs: 4000, text: "Different 1"),
            LyricLine(id: 1, startMs: 5000, endMs: 9000, text: "Different 2")
        ])

        let positionObserved = OSAllocatedUnfairLock(initialState: false)
        let baseline = withObservationTracking {
            ActiveLineTracker.SyncKey(doc: docA, appState: state)
        } onChange: {
            positionObserved.withLock { $0 = true }
        }

        // Advancing engine.position without seeking must neither mutate SyncKey nor trigger observation.
        state.engine.position = 1.25
        let afterTick1 = ActiveLineTracker.SyncKey(doc: docA, appState: state)
        state.engine.position = 5.75
        #expect(afterTick1 == baseline)
        #expect(ActiveLineTracker.SyncKey(doc: docA, appState: state) == baseline)
        #expect(!positionObserved.withLock { $0 })

        // Discontinuous seek increments seekRevision and changes SyncKey.
        state.engine.seek(to: 2.0)
        let afterSeek = ActiveLineTracker.SyncKey(doc: docA, appState: state)
        #expect(afterSeek != baseline)
        #expect(afterSeek.seekRevision == baseline.seekRevision &+ 1)

        // Changing document (even with identical line count), offset, rate, or play state changes SyncKey.
        #expect(ActiveLineTracker.SyncKey(doc: docB, appState: state) != afterSeek)
        state.lyricsOffsetSeconds = 0.4
        let afterOffset = ActiveLineTracker.SyncKey(doc: docA, appState: state)
        #expect(afterOffset != afterSeek)
        state.engine.playbackRate = 1.25
        #expect(ActiveLineTracker.SyncKey(doc: docA, appState: state) != afterOffset)

        let paused = ActiveLineTracker.SyncKey(doc: docA, isPlaying: false, offsetMs: 0, rateHundredths: 100, seekRevision: 1)
        let playing = ActiveLineTracker.SyncKey(doc: docA, isPlaying: true, offsetMs: 0, rateHundredths: 100, seekRevision: 1)
        #expect(paused != playing)
    }

    // MARK: - MovingCoverMoment

    @Test("MovingCoverMoment updates cover moments and isolates observation to readers of its properties")
    @MainActor
    func movingCoverMomentUpdatesAndIsolation() {
        let song = ArtworkPalette.default
        let moment = MovingCoverMoment()
        let frame0: [Color] = Array(repeating: .red, count: 9)
        let frame1: [Color] = Array(repeating: .blue, count: 9)
        let frame2: [Color] = Array(repeating: .green, count: 9)

        #expect(moment.coverColors.isEmpty)
        #expect(moment.coverMoment == 0)
        #expect(moment.palette(from: song, reactiveEnabled: true) == song)

        // Updating progress while empty is a safe no-op.
        moment.update(progress: 0.5)
        #expect(moment.coverMoment == 0)

        moment.setColors([frame0, frame1, frame2])
        #expect(moment.coverColors.count == 3)
        #expect(moment.coverMoment == 0)

        // Parent pass that only passes the moment object without reading its properties must not observe updates.
        let parentInvalidated = OSAllocatedUnfairLock(initialState: false)
        _ = withObservationTracking {
            ObjectIdentifier(moment)
        } onChange: {
            parentInvalidated.withLock { $0 = true }
        }

        // Backdrop pass that reads coverMoment observes updates.
        let backdropInvalidated = OSAllocatedUnfairLock(initialState: false)
        _ = withObservationTracking {
            moment.coverMoment
        } onChange: {
            backdropInvalidated.withLock { $0 = true }
        }

        moment.update(progress: 0.0) // (round(0) + 1) % 3 == 1
        #expect(moment.coverMoment == 1)
        #expect(!parentInvalidated.withLock { $0 })
        #expect(backdropInvalidated.withLock { $0 })

        let reactivePalette = moment.palette(from: song, reactiveEnabled: true)
        #expect(reactivePalette.meshColors == frame1)
        #expect(reactivePalette.accent == song.accent)
        #expect(reactivePalette.secondaryAccent == song.secondaryAccent)

        let nonReactivePalette = moment.palette(from: song, reactiveEnabled: false)
        #expect(nonReactivePalette == song)

        moment.reset()
        #expect(moment.coverColors.isEmpty)
        #expect(moment.coverMoment == 0)
    }
}
