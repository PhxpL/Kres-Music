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
        let payload = Data("""
        [
          {"UUID":"b","category":"outro","segment":[100.0,120.0]},
          {"UUID":"a","category":"intro","segment":[0.0,12.5]}
        ]
        """.utf8)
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
        let latest = await cache.cachedFileURL(for: SubsonicFiles.trackId(serverId: "srv1", songId: "2"))
        #expect(latest != nil)
        if let latest {
            let excluded = try latest.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
            #expect(excluded == true)
        }
        #expect(SubsonicServerConfig(baseURL: "http://172.18.0.5:4533", username: "u", password: "p").isValid)
        #expect(!SubsonicServerConfig(baseURL: "http://172.32.0.5:4533", username: "u", password: "p").isValid)
        #expect(!SubsonicServerConfig(baseURL: "http://music.example.com", username: "u", password: "p").isValid)
        #expect(SubsonicServerConfig(baseURL: "https://music.example.com", username: "u", password: "p").isValid)
    }

    @Test("Rejects text/plain error payloads and single files larger than maxBytes")
    func rejectsTextPlainAndOversizedFiles() async {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let plainCache = SubsonicOfflineCache(directory: dir) { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/plain"]
            )!
            return (Data("error".utf8), resp)
        }
        do {
            _ = try await plainCache.download(config: config, songId: "99")
            Issue.record("Expected unexpectedContentType for text/plain")
        } catch SubsonicOfflineCache.CacheError.unexpectedContentType {
            // expected
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let smallCache = SubsonicOfflineCache(directory: dir, maxBytes: 8) { req in
            let resp = HTTPURLResponse(
                url: req.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "audio/mpeg"]
            )!
            return (Data(repeating: 0x11, count: 16), resp)
        }
        do {
            _ = try await smallCache.download(config: config, songId: "100")
            Issue.record("Expected payloadTooLarge error")
        } catch SubsonicOfflineCache.CacheError.payloadTooLarge(let bytes) {
            #expect(bytes == 16)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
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

@Suite("SongRecognizer callback hygiene")
struct SongRecognizerCallbackTests {
    @Test("Caps kresmusic:// callback query length to maxCallbackQueryLength")
    func capsCallbackQueryLength() throws {
        let longQuery = String(repeating: "a", count: SongRecognizer.maxCallbackQueryLength + 120)
        let url = try #require(URL(string: "kresmusic://recognize?q=\(longQuery)"))
        let parsed = SongRecognizer.parseCallbackQuery(url)
        #expect(parsed?.count == SongRecognizer.maxCallbackQueryLength)
    }

    @Test("TTMLParser rejects DOCTYPE/ENTITY and oversized payloads")
    func ttmlRejectsUnsafePayloads() {
        let xxe = """
        <?xml version="1.0"?>
        <!DOCTYPE tt [<!ENTITY lol "lol">]>
        <tt><body><div><p begin="0:01.0" end="0:02.0">&lol;</p></div></body></tt>
        """
        #expect(TTMLParser.parse(xxe).isEmpty)
        let huge = String(repeating: " ", count: TTMLParser.maxPayloadBytes + 1)
        #expect(TTMLParser.parse(huge).isEmpty)
    }

    @Test("parsePlayerCommand clamps volume/rate and rejects negative indices/seek")
    func remoteCommandBounds() {
        #expect(RemoteControlServer.parsePlayerCommand(action: "seek", json: ["time": -5.0]) == nil)
        #expect(RemoteControlServer.parsePlayerCommand(action: "play-queue-index", json: ["index": -1]) == nil)
        #expect(RemoteControlServer.parsePlayerCommand(action: "queue-remove", json: ["index": -2]) == nil)
        #expect(RemoteControlServer.parsePlayerCommand(action: "queue-move", json: ["from": -1, "to": 2]) == nil)
        if case .setVolume(let vol) = RemoteControlServer.parsePlayerCommand(action: "volume", json: ["volume": 9.0]) {
            #expect(vol == 1.0)
        } else {
            Issue.record("Expected clamped setVolume")
        }
        if case .setPlaybackRate(let rate) = RemoteControlServer.parsePlayerCommand(action: "rate", json: ["rate": 0.1]) {
            #expect(rate == 0.5)
        } else {
            Issue.record("Expected clamped setPlaybackRate")
        }
    }

    @Test("SingingScore ignores zero, negative, and non-finite frequencies")
    func singingScoreIgnoresInvalidNotes() {
        var score = SingingScore()
        let line = LyricLine(id: 0, startMs: 0, endMs: 5_000, text: "Test")
        score.hear(note: 0, at: 0.1, line: line, index: 0, singer: 0)
        score.hear(note: -440, at: 0.2, line: line, index: 0, singer: 0)
        score.hear(note: .nan, at: 0.3, line: line, index: 0, singer: 0)
        score.hear(note: 440, at: 0.4, line: line, index: 0, singer: 0)
        score.hear(note: 440, at: 0.5, line: line, index: 0, singer: 0)
        score.finishLine()
        if let total = score.total(singer: 0) {
            #expect((0...100).contains(total))
        } else {
            Issue.record("Expected valid line score in 0...100")
        }
    }

    @Test("YouTubeAuthManager.parseCookies strips bare carriage returns")
    func cookieStripsBareCR() {
        let jar = YouTubeAuthManager.parseCookies(from: "SAPISID=abc\rX-Evil=1\nSID=xyz")
        #expect(jar["SAPISID"] == "abc")
        #expect(jar["SID"] == "xyz")
    }
}
