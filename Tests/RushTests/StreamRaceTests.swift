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
        #expect(!processed.isLive)

        let (_, plain) = try await StreamResolver.raceClients(
            clients, videoId: "both", visitorData: nil, quality: .high, preferProgressiveMP4: false, session: session
        )
        #expect(plain.isHLS)
        #expect(!plain.isLive)
    }

    @Test("A song that only has HLS still plays")
    func hlsIsTheFallback() async throws {
        let (_, asset) = try await StreamResolver.raceClients(
            [.ios, .visionOS], videoId: "hlsOnly", visitorData: nil, quality: .high,
            preferProgressiveMP4: true, session: StreamStub.session()
        )
        #expect(asset.isHLS)
        #expect(!asset.isLive)
    }

    @Test("A live station picks HLS even when progressive MP4 is preferred")
    func liveStationUsesHLS() async throws {
        let (clientName, asset) = try await StreamResolver.raceClients(
            [.ios, .visionOS, .tvHtml5], videoId: "liveStation", visitorData: nil, quality: .high,
            preferProgressiveMP4: true, session: StreamStub.session()
        )
        #expect(asset.isHLS)
        #expect(asset.isLive)
        #expect(clientName == PlayerClient.visionOS.clientName)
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

    @Test("Unauthenticated player resolution ignores a signed-in session-bound visitor token")
    func anonymousVisitorIgnoresSessionBoundToken() async {
        let client = InnerTubeClient(session: VisitorStub.session())
        await client.adoptSessionScope(.init(loggedIn: true, visitorData: "signed-in-bound-token"))
        let token = await client.anonymousVisitorData(replacing: nil)
        #expect(token == "anon-visitor-token")
        #expect(token != "signed-in-bound-token")
        let replaced = await client.anonymousVisitorData(replacing: "anon-visitor-token")
        #expect(replaced == "anon-visitor-token")
    }
}

private final class VisitorStub: URLProtocol, @unchecked Sendable {
    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [VisitorStub.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let body = #"{"responseContext":{"visitorData":"anon-visitor-token"}}"#
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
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
        guard url.path.hasSuffix("/player") else {
            if url.query?.contains("live=1") == true {
                return send(status: 500, body: "")
            }
            return send(status: 206, body: "")
        }
        if request.value(forHTTPHeaderField: "X-Goog-Visitor-Id") == "stale" {
            return send(status: 200, body: #"{"playabilityStatus":{"status":"UNPLAYABLE","reason":"The page needs to be reloaded."}}"#)
        }
        let vid = videoId()
        let clientId = request.value(forHTTPHeaderField: "X-YouTube-Client-Name")
        if vid == "liveStation" {
            if clientId == PlayerClient.ios.clientId {
                return send(status: 200, body: #"{"playabilityStatus":{"status":"OK"},"videoDetails":{"isLive":true},"streamingData":{"adaptiveFormats":[{"mimeType":"audio/mp4","bitrate":144000}]}}"#)
            }
            if clientId == PlayerClient.visionOS.clientId {
                return send(status: 200, body: #"{"playabilityStatus":{"status":"OK"},"videoDetails":{"isLive":true},"streamingData":{"hlsManifestUrl":"https://stub.test/live.m3u8","adaptiveFormats":[{"mimeType":"audio/mp4","bitrate":144000,"url":"https://stub.test/videoplayback?live=1&hang=1&noclen=1"}]}}"#)
            }
            return send(status: 200, body: #"{"playabilityStatus":{"status":"UNPLAYABLE","reason":"The page needs to be reloaded."}}"#)
        }
        if clientId == PlayerClient.ios.clientId {
            return send(status: 200, body: #"{"playabilityStatus":{"status":"OK"},"streamingData":{"hlsManifestUrl":"https://stub.test/a.m3u8"}}"#)
        }
        Thread.sleep(forTimeInterval: 0.3)
        if vid == "hlsOnly" {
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
