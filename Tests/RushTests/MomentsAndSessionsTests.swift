import Foundation
import Testing
@testable import RushCore

@Suite("Track Moments & Queue Snapshots")
struct MomentsAndSessionsTests {
    private func makeTempDir(_ name: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-tests-\(name)-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("TrackMomentsStore validates timestamps, sanitizes notes, sorts, enforces bounds, and persists securely")
    func momentsLifecycleAndHygiene() async throws {
        let dir = makeTempDir(#function)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TrackMomentsStore(directory: dir)
        #expect(await store.add(trackId: "   ", at: 10) == nil)
        #expect(await store.add(trackId: "abc", at: -5) == nil)
        #expect(await store.add(trackId: "abc", at: .nan) == nil)

        let longNote = String(repeating: "a", count: 220)
        let added = await store.add(trackId: "abc", at: 95.5, note: "  drop\r\n\(longNote)  ", lyricSnippet: "  Chorus line  ")
        #expect(added != nil)
        #expect(added?.note.count == TrackMomentsStore.maxNoteLength)
        #expect(added?.note.contains("\r") == false)
        #expect(added?.lyricSnippet == "Chorus line")

        _ = await store.add(trackId: "abc", at: 12.0, note: "intro")
        let sorted = await store.moments(for: "abc")
        #expect(sorted.map(\.timestampSeconds) == [12.0, 95.5])

        // Enforce 0700 dir / 0600 file / excluded from backup
        let fileURL = dir.appendingPathComponent("track-moments.json")
        let dirPerms = (try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? NSNumber)?.intValue
        let filePerms = (try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber)?.intValue
        #expect(dirPerms == 0o700)
        #expect(filePerms == 0o600)
        #expect(try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        // Reload from disk
        let reloaded = TrackMomentsStore(directory: dir)
        #expect(await reloaded.moments(for: "abc").count == 2)

        // Max moments per track
        for i in 0..<30 {
            _ = await store.add(trackId: "cap", at: Double(i), note: "m\(i)")
        }
        #expect(await store.moments(for: "cap").count == TrackMomentsStore.maxMomentsPerTrack)

        // Wipe removes file & memory
        await store.wipeAll()
        #expect(await store.moments(for: "abc").isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test("QueueSnapshotStore enforces bounds, clamps indices/positions, persists securely, and wipes cleanly")
    func snapshotsLifecycleAndHygiene() async throws {
        let dir = makeTempDir(#function)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = QueueSnapshotStore(directory: dir)
        #expect(await store.save(name: "Empty", tracks: [], currentIndex: 0, positionSeconds: 0, isShuffleEnabled: false, repeatMode: .off) == nil)

        let tracks = (0..<210).map { Track(id: "t\($0)", title: "Song \($0)") }
        let saved = await store.save(
            name: "  Late\nNight  ",
            tracks: tracks,
            currentIndex: 999,
            positionSeconds: -10,
            isShuffleEnabled: true,
            repeatMode: .all
        )
        #expect(saved != nil)
        #expect(saved?.name == "LateNight")
        #expect(saved?.tracks.count == QueueSnapshotStore.maxTracksPerSession)
        #expect(saved?.currentIndex == QueueSnapshotStore.maxTracksPerSession - 1)
        #expect(saved?.positionSeconds == 0)

        let fileURL = dir.appendingPathComponent("queue-snapshots.json")
        let dirPerms = (try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as? NSNumber)?.intValue
        let filePerms = (try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber)?.intValue
        #expect(dirPerms == 0o700)
        #expect(filePerms == 0o600)
        #expect(try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)

        // Max sessions cap
        let oneTrack = [Track(id: "x", title: "X")]
        for i in 0..<25 {
            _ = await store.save(name: "S\(i)", tracks: oneTrack, currentIndex: 0, positionSeconds: 5, isShuffleEnabled: false, repeatMode: .off)
        }
        #expect(await store.list().count == QueueSnapshotStore.maxSessions)

        // Reload & wipe
        let reloaded = QueueSnapshotStore(directory: dir)
        #expect(await reloaded.list().count == QueueSnapshotStore.maxSessions)
        await reloaded.wipeAll()
        #expect(await reloaded.list().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
    }
}
