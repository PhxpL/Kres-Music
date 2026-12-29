import Foundation
import Testing
@testable import RushCore

@Suite("HomeFeedCache isolation, permissions, and hygiene")
struct ScreenCacheTests {
    private func withTempDir(_ body: (URL) async throws -> Void) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("home-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try await body(dir)
    }

    private func sampleSections() -> [HomeSection] {
        [
            HomeSection(
                id: "sec-1",
                title: "Quick picks",
                items: [
                    .track(
                        Track(
                            id: "dQw4w9WgXcQ",
                            title: "Sample Track",
                            artists: [ArtistRef(id: "UC123", name: "Sample Artist")],
                            album: AlbumRef(id: "MPREb1", name: "Sample Album"),
                            durationSeconds: 213,
                            artworkURL: URL(string: "https://lh3.googleusercontent.com/cover=w120-h120")
                        )
                    ),
                    .playlist(
                        PlaylistSummary(
                            id: "PL123",
                            title: "Focus Mix",
                            subtitle: "YouTube Music",
                            artworkURL: URL(string: "https://lh3.googleusercontent.com/mix=w240-h240"),
                            isAlbum: false,
                            browseId: "VLPL123"
                        )
                    )
                ]
            )
        ]
    }

    @Test("Round-trips Home sections and isolates by accountId and authGeneration")
    func accountAndGenerationIsolation() async throws {
        try await withTempDir { dir in
            let sections = sampleSections()
            let now = Date(timeIntervalSince1970: 1_750_000_000)
            let cache = HomeFeedCache(directory: dir)

            await cache.save(sections: sections, accountId: "acctA/ch1", authGeneration: 3, now: now)

            let hit = await cache.load(accountId: "acctA/ch1", authGeneration: 3, now: now.addingTimeInterval(60))
            #expect(hit == sections)

            // Different account, channel, signed-out state, or auth generation must never hit.
            #expect(await cache.load(accountId: "acctB/ch1", authGeneration: 3, now: now) == nil)
            #expect(await cache.load(accountId: "acctA/ch2", authGeneration: 3, now: now) == nil)
            #expect(await cache.load(accountId: nil, authGeneration: 3, now: now) == nil)
            #expect(await cache.load(accountId: "acctA/ch1", authGeneration: 4, now: now) == nil)

            // Reloading from disk with a fresh actor preserves isolation.
            let reloaded = HomeFeedCache(directory: dir)
            #expect(await reloaded.load(accountId: "acctA/ch1", authGeneration: 3, now: now) == sections)
            #expect(await reloaded.load(accountId: "acctB/ch1", authGeneration: 3, now: now) == nil)
        }
    }

    @Test("Wipe removes both in-memory and on-disk cache immediately")
    func wipeClearsImmediately() async throws {
        try await withTempDir { dir in
            let cache = HomeFeedCache(directory: dir)
            await cache.save(sections: sampleSections(), accountId: "acctA/ch1", authGeneration: 1)
            #expect(FileManager.default.fileExists(atPath: cache.fileURL.path))

            await cache.wipe()

            #expect(!FileManager.default.fileExists(atPath: cache.fileURL.path))
            #expect(await cache.load(accountId: "acctA/ch1", authGeneration: 1) == nil)
        }
    }

    @Test("Enforces 0700 directory, 0600 file permissions, and backup exclusion")
    func permissionsAndBackupExclusion() async throws {
        try await withTempDir { dir in
            let cache = HomeFeedCache(directory: dir)
            await cache.save(sections: sampleSections(), accountId: "acctA/ch1", authGeneration: 1)

            let dirAttrs = try FileManager.default.attributesOfItem(atPath: cache.directoryURL.path)
            let dirMode = (dirAttrs[.posixPermissions] as? NSNumber)?.intValue
            #expect(dirMode == 0o700)

            let fileAttrs = try FileManager.default.attributesOfItem(atPath: cache.fileURL.path)
            let fileMode = (fileAttrs[.posixPermissions] as? NSNumber)?.intValue
            #expect(fileMode == 0o600)

            let dirValues = try cache.directoryURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(dirValues.isExcludedFromBackup == true)

            let fileValues = try cache.fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(fileValues.isExcludedFromBackup == true)
        }
    }

    @Test("Persisted JSON contains only non-secret Home fields")
    func containsNoSecretFields() async throws {
        try await withTempDir { dir in
            let cache = HomeFeedCache(directory: dir)
            await cache.save(sections: sampleSections(), accountId: "acctA/ch1", authGeneration: 2)

            let data = try Data(contentsOf: cache.fileURL)
            let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(Set(raw.keys) == ["accountId", "authGeneration", "savedAt", "sections"])

            let text = try #require(String(bytes: data, encoding: .utf8)).lowercased()
            for forbidden in ["cookie", "sapisid", "password", "token", "authorization", "email", "secret"] {
                #expect(!text.contains(forbidden))
            }
        }
    }

    @Test("Expired entries return nil and delete the file on disk")
    func expiredEntryIsEvicted() async throws {
        try await withTempDir { dir in
            let start = Date(timeIntervalSince1970: 1_750_000_000)
            let cache = HomeFeedCache(directory: dir)
            await cache.save(sections: sampleSections(), accountId: "acctA/ch1", authGeneration: 1, now: start)

            let afterTTL = start.addingTimeInterval(HomeFeedCache.defaultMaxAge + 1)
            #expect(await cache.load(accountId: "acctA/ch1", authGeneration: 1, now: afterTTL) == nil)
            #expect(!FileManager.default.fileExists(atPath: cache.fileURL.path))
        }
    }
}
