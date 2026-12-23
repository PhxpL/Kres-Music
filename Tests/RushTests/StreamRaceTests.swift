import Foundation
import Testing
@testable import RushCore

@Suite("Choosing a stream")
struct StreamRaceTests {
    /// The iPhone client answers first with HLS only; the slower one has a file the sound tools can work on.
    @Test("The sound tools get a file, even when an HLS stream answers first")
    func fileBeatsFasterHLS() async throws {
        let session = StreamStub.session()
        let clients: [PlayerClient] = [.ios, .visionOS]

        let (_, processed) = try await StreamResolver.raceClients(
            clients, videoId: "both", visitorData: nil, quality: .high, preferProgressiveMP4: true, session: session
        )
        #expect(!processed.isHLS)

        let (_, plain) = try await StreamResolver.raceClients(
            clients, videoId: "both", visitorData: nil, quality: .high, preferProgressiveMP4: false, session: session
        )
        #expect(plain.isHLS)
    }

    @Test("A song that only has HLS still plays")
    func hlsIsTheFallback() async throws {
        let (_, asset) = try await StreamResolver.raceClients(
            [.ios, .visionOS], videoId: "hlsOnly", visitorData: nil, quality: .high,
            preferProgressiveMP4: true, session: StreamStub.session()
        )
        #expect(asset.isHLS)
    }

    @Test("A visitor token that YouTube refuses is replaced once, and the song plays")
    func refusedTokenIsReplaced() async throws {
        let resolver = StreamResolver(session: StreamStub.session(), visitorData: { $0 == nil ? "stale" : "fresh" })
        #expect(try await resolver.resolve(videoId: "both").videoId == "both")
    }

    @Test("A song that stays refused fails instead of asking forever")
    func refusedTwiceFails() async {
        let resolver = StreamResolver(session: StreamStub.session(), visitorData: { _ in "stale" })
        await #expect(throws: InnerTubeError.self) { try await resolver.resolve(videoId: "both") }
    }
}

private final class StreamStub: URLProtocol, @unchecked Sendable {
    static func session() -> ProxiedSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StreamStub.self]
        return ProxiedSession(fixed: URLSession(configuration: config))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        guard url.path.hasSuffix("/player") else { return send(status: 206, body: "") }
        if request.value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "stale" {
            return send(status: 200, body: #"{"playabilityStatus":{"status":"UNPLAYABLE","reason":"The page needs to be reloaded."}}"#)
        }
        if request.value(forHTTPHeaderField: "X-YouTube-Client-Name") == PlayerClient.ios.clientId {
            return send(status: 200, body: #"{"playabilityStatus":{"status":"OK"},"streamingData":{"hlsManifestUrl":"https://stub.test/a.m3u8"}}"#)
        }
        Thread.sleep(forTimeInterval: 0.3)
        if videoId() == "hlsOnly" {
            return send(status: 200, body: #"{"playabilityStatus":{"status":"UNPLAYABLE"}}"#)
        }
        send(status: 200, body: #"{"playabilityStatus":{"status":"OK"},"streamingData":{"adaptiveFormats":[{"mimeType":"audio/mp4","bitrate":128000,"url":"https://stub.test/videoplayback?clen=1000"}]}}"#)
    }

    private func videoId() -> String? {
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        let body = try? JSONSerialization.jsonObject(with: stream) as? [String: Any]
        return body?["videoId"] as? String
    }

    private func send(status: Int, body: String) {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
