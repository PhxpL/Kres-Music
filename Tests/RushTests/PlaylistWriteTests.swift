import Foundation
import os
import Testing
@testable import RushCore

@Suite("Creating playlists")
struct PlaylistWriteTests {

    @Test("A private playlist is created with the songs, signed in as the active channel")
    func testCreate() async throws {
        let id = try await client().createPlaylist(
            title: "Abbey Road",
            description: "The Beatles",
            videoIds: ["b", "a", "b", "c"],
            session: session()
        )
        #expect(id == "PLnew")

        let sent = try #require(PlaylistStub.requests(titled: "Abbey Road").first)
        #expect(sent.path == "/youtubei/v1/playlist/create")
        #expect(sent.videoIds == ["b", "a", "c"])
        #expect(sent.description == "The Beatles")
        #expect(sent.privacy == "PRIVATE")
        #expect(sent.onBehalfOfUser == "1234567890")
        #expect(sent.isSigned)
    }

    @Test("Titles YouTube would refuse are cleaned up", arguments: [
        ("  <Deluxe> Album  ", "Deluxe Album"),
        (" <> ", "Imported album"),
        (String(repeating: "x", count: 200), String(repeating: "x", count: 150))
    ])
    func testTitle(given: String, sent: String) async throws {
        _ = try await client().createPlaylist(title: given, videoIds: ["a"], session: session())
        #expect(!PlaylistStub.requests(titled: sent).isEmpty)
    }

    @Test("Nothing is sent without songs")
    func testNoSongs() async throws {
        let client = await client()
        await #expect(throws: PlaylistWriteError.noSongs) {
            try await client.createPlaylist(title: "Empty", videoIds: [], session: session())
        }
        #expect(PlaylistStub.requests(titled: "Empty").isEmpty)
    }

    @Test("Nothing is sent when signed out")
    func testSignedOut() async throws {
        let client = await client()
        await #expect(throws: PlaylistWriteError.notSignedIn) {
            try await client.createPlaylist(title: "Signed out", videoIds: ["a"], session: YouTubeSession(cookie: "PREF=1"))
        }
        #expect(PlaylistStub.requests(titled: "Signed out").isEmpty)
    }

    @Test("An answer without a playlist is an error")
    func testNotCreated() async throws {
        let client = await client()
        await #expect(throws: PlaylistWriteError.notCreated) {
            try await client.createPlaylist(title: PlaylistStub.refusedTitle, videoIds: ["a"], session: session())
        }
    }

    // MARK: - Helpers

    /// A client that already has visitor data, so nothing is read from the Keychain.
    private func client() async -> InnerTubeClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PlaylistStub.self]
        let client = InnerTubeClient(session: URLSession(configuration: config))
        await client.adoptSessionScope(.init(loggedIn: true, visitorData: "visitor"))
        return client
    }

    private func session() -> YouTubeSession {
        YouTubeSession(cookie: "SAPISID=test-secret", dataSyncId: "1234567890||")
    }
}

private final class PlaylistStub: URLProtocol, @unchecked Sendable {
    struct Sent: Sendable {
        let path: String
        let title: String?
        let description: String?
        let privacy: String?
        let videoIds: [String]?
        let onBehalfOfUser: String?
        let isSigned: Bool
    }

    static let refusedTitle = "Refused"
    private static let sent = OSAllocatedUnfairLock<[Sent]>(initialState: [])

    static func requests(titled title: String) -> [Sent] {
        sent.withLock { $0.filter { $0.title == title } }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let body = (try? JSONSerialization.jsonObject(with: bodyData())) as? [String: Any]
        let context = body?["context"] as? [String: Any]
        let entry = Sent(
            path: url.path,
            title: body?["title"] as? String,
            description: body?["description"] as? String,
            privacy: body?["privacyStatus"] as? String,
            videoIds: body?["videoIds"] as? [String],
            onBehalfOfUser: (context?["user"] as? [String: Any])?["onBehalfOfUser"] as? String,
            isSigned: request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("SAPISIDHASH ") == true
        )
        Self.sent.withLock { $0.append(entry) }
        let answer = entry.title == Self.refusedTitle ? "{}" : #"{"playlistId":"PLnew"}"#
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession hands a protocol the body as a stream.
    private func bodyData() -> Data {
        guard let stream = request.httpBodyStream else { return request.httpBody ?? Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }
}
