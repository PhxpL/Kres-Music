import Foundation
import KresCoreBindings
import RushCore
import SwiftUI
import Testing
@testable import KresUI

@Suite("Accessibility, UI Chrome & Async Backup")
struct AccessibilityAndUITests {
    private func makeLocalTrack(
        id: String,
        title: String,
        artist: String? = "Artist",
        album: String? = "Album",
        durationMs: UInt64? = 180_000,
        codec: String? = "flac"
    ) -> FfiLocalTrack {
        FfiLocalTrack(
            id: id,
            filePath: "/Music/\(id).flac",
            title: title,
            artist: artist,
            album: album,
            durationMs: durationMs,
            codec: codec,
            sampleRate: 44_100,
            bitDepth: 16
        )
    }

    @MainActor
    @Test("Async backup export and import round-trips preferences via disk without blocking MainActor")
    func asyncBackupRoundTrip() async throws {
        let sourceSuite = "com.kresmusic.tests.asyncbackup.src.\(UUID().uuidString)"
        let targetSuite = "com.kresmusic.tests.asyncbackup.dst.\(UUID().uuidString)"
        let source = try #require(UserDefaults(suiteName: sourceSuite))
        let target = try #require(UserDefaults(suiteName: targetSuite))
        defer {
            source.removePersistentDomain(forName: sourceSuite)
            target.removePersistentDomain(forName: targetSuite)
        }

        source.set("Always On", forKey: "rush.dolbyAtmosMode")
        source.set(true, forKey: "rush.fadeOutOnPause")
        source.set(4.0, forKey: "rush.crossfadeSeconds")
        source.set("SHOULD_NOT_EXPORT", forKey: "rush.remoteToken")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-backup-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("backup.json")
        try await GeneralSettings.exportBackupAsync(to: fileURL, from: source)
        let raw = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(!raw.contains("SHOULD_NOT_EXPORT"))

        let restored = try await GeneralSettings.importBackupAsync(from: fileURL, into: target)
        #expect(restored == 3)
        #expect(target.string(forKey: "rush.dolbyAtmosMode") == "Always On")
        #expect(target.bool(forKey: "rush.fadeOutOnPause") == true)
        #expect(target.double(forKey: "rush.crossfadeSeconds") == 4.0)
        #expect(target.string(forKey: "rush.remoteToken") == nil)
    }

    @MainActor
    @Test("Queue equality helper matches identical ID sequences without array allocation")
    func queueMatchesHelper() {
        let trackA = Track(id: "a", title: "Alpha")
        let trackB = Track(id: "b", title: "Beta")
        let trackACopy = Track(id: "a", title: "Alpha Copy")

        #expect(TrackContextMenu.queueMatches([trackA, trackB], [trackACopy, trackB]))
        #expect(!TrackContextMenu.queueMatches([trackA, trackB], [trackB, trackA]))
        #expect(!TrackContextMenu.queueMatches([trackA], [trackA, trackB]))
        #expect(TrackContextMenu.queueMatches([], []))
    }

    @MainActor
    @Test("Local library filters non-music clips and maps FfiLocalTrack to playable Track")
    func localTrackFilteringAndConversion() {
        let song = makeLocalTrack(id: "song1", title: "Midnight Rain", durationMs: 215_000)
        let shortClip = makeLocalTrack(id: "clip1", title: "Notification Chime", durationMs: 4_500)
        let voiceMemo = makeLocalTrack(id: "memo1", title: "Voice Memo 12", durationMs: 120_000)
        let newRec = makeLocalTrack(id: "rec1", title: "New Recording 3", durationMs: 90_000)
        let numberedRec = makeLocalTrack(id: "rec2", title: "Recording 2026", durationMs: 90_000)

        let all = [song, shortClip, voiceMemo, newRec, numberedRec]
        #expect(LocalLibraryView.filterTracks(all, filterNonMusic: false).count == 5)
        #expect(LocalLibraryView.filterTracks(all, filterNonMusic: true).map(\.id) == ["song1"])

        let playable = LocalLibraryView.playableTrack(song)
        #expect(playable.id == "song1")
        #expect(playable.title == "Midnight Rain")
        #expect(playable.artistDisplay == "Artist")
        #expect(playable.album?.name == "Album")
        #expect(playable.durationSeconds == 215.0)
    }

    @Test("UI model helpers preserve expected invariants across split files")
    @MainActor
    func uiModelHelpers() {
        #expect(PlayerBarLayoutTier(pageWidth: 400) == .ultraCompact)
        #expect(PlayerBarLayoutTier(pageWidth: 700) == .compact)
        #expect(PlayerBarLayoutTier(pageWidth: 984) == .medium)
        #expect(PlayerBarLayoutTier(pageWidth: 1200) == .wide)

        #expect(FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 940, isTouch: false))
        #expect(!FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 939, isTouch: false))
        #expect(!FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 984, isTouch: true))

        #expect(playbackRateText(1.5) == "1.5x")
        #expect(playbackRateText(1.25) == "1.25x")

        let entries = QueueEntry.list([
            Track(id: "t1", title: "One"),
            Track(id: "t1", title: "One Again")
        ])
        #expect(entries.map(\.id) == ["t1#0", "t1#1"])

        let size = HomeCardSize(side: 160, textScale: 1.0, titleLines: 1, isTouch: false)
        #expect(size.height == 206.0)

        let paging = ShelfPaging()
        paging.update(shown: [2, 3, 4])
        #expect(paging.canGoBack)
        #expect(paging.canGoForward(count: 6))
        #expect(paging.next(count: 6) == 5)
        #expect(paging.previous() == 0)

        #expect(SettingsPage.sidebarSections(for: [.playback, .appearance]).first?.category == .listening)
        #expect(RustGlassTuning.rubberBand(500, limit: 10) < 10)
        #expect(RustGlassTuning.rubberBand(-500, limit: 10) > -10)
    }
}
