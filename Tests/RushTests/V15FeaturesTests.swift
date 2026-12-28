import Foundation
import Testing
@testable import RushCore

@Suite("SponsorBlockClient")
struct SponsorBlockClientTests {
    @Test("Skips local and Subsonic tracks without calling network")
    func skipsNonYouTubeTracks() async {
        actor Counter { var calls = 0; func inc() { calls += 1 } }
        let counter = Counter()
        let client = SponsorBlockClient { _ in
            await counter.inc()
            throw URLError(.badURL)
        }
        #expect(await client.segments(for: "local:abc").isEmpty)
        #expect(await client.segments(for: "subsonic:srv:1").isEmpty)
        #expect(await client.segments(for: "").isEmpty)
        #expect(await counter.calls == 0)
    }

    @Test("Decodes segments, sorts by start time, and caches per videoID")
    func decodesAndCaches() async {
        actor Counter { var calls = 0; func inc() { calls += 1 } }
        let counter = Counter()
        let payload = """
        [
          {"UUID":"b","category":"outro","segment":[100.0,120.0]},
          {"UUID":"a","category":"intro","segment":[0.0,12.5]}
        ]
        """.data(using: .utf8)!
        let client = SponsorBlockClient { request in
            await counter.inc()
            let resp = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (payload, resp)
        }
        let first = await client.segments(for: "dQw4w9WgXcQ")
        let second = await client.segments(for: "dQw4w9WgXcQ")
        #expect(first.count == 2)
        #expect(first[0].uuid == "a")
        #expect(first[1].uuid == "b")
        #expect(first == second)
        #expect(await counter.calls == 1)
        #expect(first[0].contains(5.0))
        #expect(!first[0].contains(12.5))
    }

    @Test("Caches 404 as empty array")
    func handles404() async {
        actor Counter { var calls = 0; func inc() { calls += 1 } }
        let counter = Counter()
        let client = SponsorBlockClient { request in
            await counter.inc()
            let r = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (Data(), r)
        }
        #expect(await client.segments(for: "missing123").isEmpty)
        #expect(await client.segments(for: "missing123").isEmpty)
        #expect(await counter.calls == 1)
    }
}

@Suite("SubsonicOfflineCache")
struct SubsonicOfflineCacheTests {
    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-subsonic-cache-\(UUID().uuidString)", isDirectory: true)
    }

    private let config = SubsonicServerConfig(
        id: "srv1",
        name: "Home",
        baseURL: "https://music.example.com",
        username: "u",
        password: "p"
    )

    @Test("Rejects HTTP 200 XML/JSON error payloads so cache is never poisoned")
    func rejectsErrorPayloads() async {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let xmlCache = SubsonicOfflineCache(directory: dir) { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/xml; charset=utf-8"]
            )!
            return (Data("<subsonic-response status=\"failed\"/>".utf8), resp)
        }
        do {
            _ = try await xmlCache.download(config: config, songId: "42")
            Issue.record("Expected unexpectedContentType error")
        } catch SubsonicOfflineCache.CacheError.unexpectedContentType {
            // expected
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await xmlCache.cachedFileURL(for: SubsonicFiles.trackId(serverId: "srv1", songId: "42")) == nil)
    }

    @Test("Stores audio bytes and evicts oldest entries when exceeding maxBytes")
    func storesAndEvictsLRU() async throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let cache = SubsonicOfflineCache(directory: dir, maxBytes: 12) { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "audio/mpeg"]
            )!
            return (Data(repeating: 0xAB, count: 8), resp)
        }
        _ = try await cache.download(config: config, songId: "1")
        try await Task.sleep(for: .milliseconds(25))
        _ = try await cache.download(config: config, songId: "2")

        #expect(await cache.totalCachedBytes() <= 12)
        #expect(await cache.cachedFileURL(for: SubsonicFiles.trackId(serverId: "srv1", songId: "2")) != nil)
    }
}

@Suite("YouTubeCookieRetry")
struct YouTubeCookieRetryTests {
    private let stale = YouTubeSession(cookie: "SAPISID=old")
    private let fresh = YouTubeSession(cookie: "SAPISID=new")

    @Test("Retries once on 401 when refresh returns a fresh session")
    func retriesOnceAndSucceeds() async throws {
        actor Counter { var calls = 0; func inc() -> Int { calls += 1; return calls } }
        let counter = Counter()
        let expected = YouTubeAccountMenu(
            account: YouTubeAccountHeader(name: "User", handle: "@u"),
            channels: []
        )
        let result = try await YouTubeAuthManager.fetchAccountMenuWithRetry(
            session: stale,
            load: { session in
                _ = await counter.inc()
                if session.cookie == "SAPISID=old" {
                    throw InnerTubeError.httpError(401, "Expired")
                }
                return expected
            },
            refresh: { fresh }
        )
        #expect(result.account?.name == "User")
        #expect(await counter.calls == 2)
    }

    @Test("Throws sessionExpired without looping when retry also returns 401")
    func throwsSessionExpiredAfterSingleRetry() async {
        actor Counter { var calls = 0; func inc() { calls += 1 } }
        let counter = Counter()
        do {
            _ = try await YouTubeAuthManager.fetchAccountMenuWithRetry(
                session: stale,
                load: { _ in
                    await counter.inc()
                    throw InnerTubeError.httpError(401, "Still expired")
                },
                refresh: { fresh }
            )
            Issue.record("Expected sessionExpired")
        } catch YouTubeAuthError.sessionExpired {
            // expected
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await counter.calls == 2)
    }
}
