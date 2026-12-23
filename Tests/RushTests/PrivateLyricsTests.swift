import Foundation
import os
import Testing
@testable import RushCore

@Suite("Lyrics in a strict Private Session", .serialized)
struct PrivateLyricsTests {
    private let track = Track(id: "vid12345678", title: "Song", artists: [ArtistRef(name: "Artist")], durationSeconds: 60)

    private func repository(native: String?) -> LyricsRepository {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CountingStub.self]
        CountingStub.hosts.withLock { $0 = [] }
        return LyricsRepository(session: URLSession(configuration: config)) { _ in native }
    }

    @Test("No lyrics site is told the song, and YouTube Music's own lyrics are used")
    func testPrivate() async {
        let doc = await repository(native: "first line\nsecond line").fetchLyrics(for: track, asksLyricsSites: false)
        #expect(CountingStub.hosts.withLock { $0 }.isEmpty)
        #expect(doc?.source == .youtubeMusic)
        #expect(doc?.lines.map(\.text) == ["first line", "second line"])
    }

    @Test("Afterwards the sites are asked again, so better lyrics are not missed")
    func testAfterwards() async {
        let repository = repository(native: "first line")
        _ = await repository.fetchLyrics(for: track, asksLyricsSites: false)
        _ = await repository.fetchLyrics(for: track)
        #expect(!CountingStub.hosts.withLock { $0 }.isEmpty)
    }
}

private final class CountingStub: URLProtocol, @unchecked Sendable {
    static let hosts = OSAllocatedUnfairLock<[String]>(initialState: [])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        Self.hosts.withLock { $0.append(url.host() ?? "") }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
