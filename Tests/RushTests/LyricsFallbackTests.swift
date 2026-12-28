import Foundation
import os
import Testing
@testable import RushCore

@Suite("Lyrics fallback providers and User-Agent", .serialized)
struct LyricsFallbackTests {
    private let track = Track(
        id: "vidFallback1",
        title: "Midnight City",
        artists: [ArtistRef(name: "M83")],
        album: AlbumRef(name: "Hurry Up"),
        durationSeconds: 243
    )

    private func makeRepo() -> LyricsRepository {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FallbackStub.self]
        return LyricsRepository(session: URLSession(configuration: config)) { _ in nil }
    }

    @Test("SimpMusic provides synced lyrics when BetterLyrics and lrc.red miss")
    func testSimpMusicProvider() async {
        FallbackStub.reset(mode: .simpMusicHit)
        let doc = await makeRepo().fetchLyrics(for: track)
        #expect(doc?.source == .simpMusic)
        #expect(doc?.isSynced == true)
        #expect(doc?.lines.first?.text == "Waiting in a car")
    }

    @Test("LRCLIB falls back to /api/search when /api/get returns 404")
    func testLRCLibSearchFallback() async {
        FallbackStub.reset(mode: .lrclibSearchOnly)
        let doc = await makeRepo().fetchLyrics(for: track)
        #expect(doc?.source == .lrclib)
        #expect(doc?.isSynced == true)
        #expect(doc?.lines.first?.text == "Right search hit")
        let paths = FallbackStub.requestedPaths
        #expect(paths.contains("/api/get"))
        #expect(paths.contains("/api/search"))
    }

    @Test("LRCLIB search rejects instrumental and wildly wrong duration entries")
    func testLRCLibSearchFiltering() async {
        FallbackStub.reset(mode: .lrclibSearchNoMatch)
        let doc = await makeRepo().fetchLyrics(for: track)
        #expect(doc == nil)
    }

    @Test("Lyrics requests send updated KresMusic/1.3 (macOS) User-Agent")
    func testUserAgentHeader() async {
        FallbackStub.reset(mode: .allMiss)
        _ = await makeRepo().fetchLyrics(for: track)
        let agents = FallbackStub.userAgents
        #expect(!agents.isEmpty)
        #expect(agents.allSatisfy { $0 == "KresMusic/1.3 (macOS)" })
    }
}

private final class FallbackStub: URLProtocol, @unchecked Sendable {
    enum Mode: Sendable {
        case simpMusicHit
        case lrclibSearchOnly
        case lrclibSearchNoMatch
        case allMiss
    }

    private struct State: Sendable {
        var mode: Mode = .allMiss
        var paths: [String] = []
        var agents: [String] = []
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static var requestedPaths: [String] {
        state.withLock { $0.paths }
    }

    static var userAgents: [String] {
        state.withLock { $0.agents }
    }

    static func reset(mode: Mode) {
        state.withLock {
            $0 = State(mode: mode, paths: [], agents: [])
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let mode = Self.state.withLock { st -> Mode in
            st.paths.append(url.path)
            st.agents.append(request.value(forHTTPHeaderField: "User-Agent") ?? "")
            return st.mode
        }

        let host = url.host() ?? ""
        var status = 404
        var body = ""

        if host == "api-lyrics.simpmusic.org", mode == .simpMusicHit {
            status = 200
            body = #"{"data":[{"syncedLyrics":"[00:05.00]Waiting in a car"}]}"#
        } else if host == "lrclib.net", url.path == "/api/search" {
            if mode == .lrclibSearchOnly {
                status = 200
                body = """
                [
                  {"trackName":"Midnight City","artistName":"M83","duration":244,"instrumental":true,"syncedLyrics":"[00:01.00]Nope"},
                  {"trackName":"Midnight City","artistName":"M83","duration":120,"syncedLyrics":"[00:01.00]Too short"},
                  {"trackName":"Midnight City","artistName":"M83","duration":243,"plainLyrics":"Plain only"},
                  {"trackName":"Midnight City","artistName":"M83","duration":244,"syncedLyrics":"[00:10.00]Right search hit"}
                ]
                """
            } else if mode == .lrclibSearchNoMatch {
                status = 200
                body = """
                [
                  {"trackName":"Midnight City","artistName":"M83","duration":243,"instrumental":true,"syncedLyrics":"[00:01.00]Nope"},
                  {"trackName":"Midnight City","artistName":"M83","duration":390,"syncedLyrics":"[00:01.00]Wrong version"}
                ]
                """
            }
        }

        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
