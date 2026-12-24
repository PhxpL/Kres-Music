import Foundation
import Testing
@testable import RushCore

struct LocalPlaybackTests {
    @Test("A song from Local Library plays its own file")
    func resolvesToTheFile() async throws {
        let file = URL(fileURLWithPath: "/tmp/kres-local-test.m4a")
        LocalFiles.register(["local:resolves": file])

        let asset = try await StreamResolver.shared.resolve(videoId: "local:resolves")

        #expect(asset.url == file)
        #expect(!asset.isHLS)
    }

    @Test("A file that is no longer in the library is an error, not a search on YouTube")
    func unknownFileFails() async {
        await #expect(throws: (any Error).self) {
            try await StreamResolver.shared.resolve(videoId: "local:gone")
        }
    }

    @Test("A file is read directly, not through the proxy")
    func fileSkipsTheProxy() async throws {
        let file = URL(fileURLWithPath: "/tmp/kres-local-proxy.m4a")
        LocalFiles.register(["local:proxy": file])
        let asset = try await StreamResolver.shared.resolve(videoId: "local:proxy")

        #expect(await RangeProxyServer.shared.proxiedURL(for: asset) == file)
    }

    @Test("YouTube is not asked what follows a local file")
    func noRadioForAFile() async throws {
        let (tracks, lyrics) = try await InnerTubeClient.shared.nextQueue(videoId: "local:radio")

        #expect(tracks.isEmpty)
        #expect(lyrics == nil)
    }
}
