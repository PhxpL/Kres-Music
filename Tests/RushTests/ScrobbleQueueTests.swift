import Foundation
import os
import Testing
@testable import RushCore

@Suite("ScrobbleService offline retry queue", .serialized)
struct ScrobbleQueueTests {
    private final class Clock: @unchecked Sendable {
        private let lock = OSAllocatedUnfairLock<Date>(initialState: Date(timeIntervalSince1970: 1_700_000_000))
        func now() -> Date { lock.withLock { $0 } }
        func advance(by seconds: TimeInterval) { lock.withLock { $0 = $0.addingTimeInterval(seconds) } }
    }

    private func makeService(queueURL: URL, clock: Clock) -> ScrobbleService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ScrobbleStub.self]
        return ScrobbleService(
            session: URLSession(configuration: config),
            queueFileURL: queueURL,
            now: { clock.now() }
        )
    }

    private func tempQueueURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("kres-scrobble-test-\(UUID().uuidString)")
            .appendingPathComponent("pending-scrobbles.json")
    }

    private func triggerScrobble(
        service: ScrobbleService,
        clock: Clock,
        trackId: String = "t1",
        duration: TimeInterval = 40,
        listenBrainz: Bool = true,
        lastFm: Bool = false
    ) async {
        let track = Track(
            id: trackId,
            title: "Song \(trackId)",
            artists: [ArtistRef(name: "Artist")],
            album: AlbumRef(name: "Album"),
            durationSeconds: duration
        )
        await service.onPlaybackStateChanged(
            track: track, isPlaying: true, duration: duration,
            listenBrainzEnabled: listenBrainz, listenBrainzToken: "lb-tok",
            lastFmEnabled: lastFm, lastFmApiKey: "key", lastFmApiSecret: "sec", lastFmSessionKey: "sk"
        )
        clock.advance(by: 10)
        await service.onPlaybackStateChanged(
            track: track, isPlaying: true, duration: duration,
            listenBrainzEnabled: listenBrainz, listenBrainzToken: "lb-tok",
            lastFmEnabled: lastFm, lastFmApiKey: "key", lastFmApiSecret: "sec", lastFmSessionKey: "sk"
        )
        clock.advance(by: 10)
        await service.onPlaybackStateChanged(
            track: track, isPlaying: true, duration: duration,
            listenBrainzEnabled: listenBrainz, listenBrainzToken: "lb-tok",
            lastFmEnabled: lastFm, lastFmApiKey: "key", lastFmApiSecret: "sec", lastFmSessionKey: "sk"
        )
    }

    @Test("Failed scrobbles persist to disk with 0600 perms and flush after backoff")
    func testPersistAndFlushWithBackoff() async throws {
        let url = tempQueueURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let clock = Clock()
        ScrobbleStub.setStatus(503)

        let service1 = makeService(queueURL: url, clock: clock)
        await triggerScrobble(service: service1, clock: clock)

        #expect(await service1.pendingScrobbleCount() == 1)
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue
        #expect(perms == 0o600)
        let resourceValues = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(resourceValues.isExcludedFromBackup == true)

        // Fresh instance reads persisted queue.
        let service2 = makeService(queueURL: url, clock: clock)
        #expect(await service2.pendingScrobbleCount() == 1)

        // Before backoff elapses, flush does not send.
        ScrobbleStub.setStatus(200)
        ScrobbleStub.clearRequests()
        await service2.flushPendingScrobbles(listenBrainzToken: "lb-tok")
        #expect(ScrobbleStub.requestCount() == 0)
        #expect(await service2.pendingScrobbleCount() == 1)

        // After backoff elapses, flush drains and removes queue file.
        clock.advance(by: ScrobbleService.retryDelay(forAttempt: 1) + 1)
        await service2.flushPendingScrobbles(listenBrainzToken: "lb-tok")
        #expect(ScrobbleStub.requestCount() == 1)
        #expect(await service2.pendingScrobbleCount() == 0)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("Permanent client error (HTTP 401) is dropped instead of queued")
    func testPermanentErrorNotQueued() async {
        let url = tempQueueURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let clock = Clock()
        ScrobbleStub.setStatus(401)

        let service = makeService(queueURL: url, clock: clock)
        await triggerScrobble(service: service, clock: clock)
        #expect(await service.pendingScrobbleCount() == 0)
    }

    @Test("Last.fm retryable JSON error 16 enqueues, non-retryable error 9 drops")
    func testLastFmJsonErrors() async {
        let url = tempQueueURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let clock = Clock()
        let service = makeService(queueURL: url, clock: clock)

        ScrobbleStub.setStatus(200, body: #"{"error":16,"message":"Temporarily unavailable"}"#)
        await triggerScrobble(service: service, clock: clock, trackId: "lf1", listenBrainz: false, lastFm: true)
        #expect(await service.pendingScrobbleCount() == 1)

        ScrobbleStub.setStatus(200, body: #"{"error":9,"message":"Invalid session key"}"#)
        await triggerScrobble(service: service, clock: clock, trackId: "lf2", listenBrainz: false, lastFm: true)
        #expect(await service.pendingScrobbleCount() == 1)
    }

    @Test("Queue caps at 200 items by dropping oldest entries")
    func testQueueBoundedCap() async {
        let url = tempQueueURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let clock = Clock()
        ScrobbleStub.setStatus(500)
        let service = makeService(queueURL: url, clock: clock)

        for i in 0..<(ScrobbleService.maxQueueSize + 5) {
            await triggerScrobble(service: service, clock: clock, trackId: "cap-\(i)")
        }

        let items = await service.pendingScrobbles()
        #expect(items.count == ScrobbleService.maxQueueSize)
        #expect(items.first?.track == "Song cap-5")
        #expect(items.last?.track == "Song cap-\(ScrobbleService.maxQueueSize + 4)")
    }
}

private final class ScrobbleStub: URLProtocol, @unchecked Sendable {
    private struct State: Sendable {
        var status: Int = 200
        var body: String = "{}"
        var requests: Int = 0
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func setStatus(_ status: Int, body: String = "{}") {
        state.withLock {
            $0.status = status
            $0.body = body
        }
    }

    static func clearRequests() {
        state.withLock { $0.requests = 0 }
    }

    static func requestCount() -> Int {
        state.withLock { $0.requests }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let snapshot = Self.state.withLock { st -> (Int, String) in
            st.requests += 1
            return (st.status, st.body)
        }
        let response = HTTPURLResponse(url: url, statusCode: snapshot.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(snapshot.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
