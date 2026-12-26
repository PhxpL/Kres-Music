import Foundation
import Testing
@testable import RushCore

@Suite("Waiting for a new playlist")
struct NewPlaylistWaitTests {
    private func detail(_ songs: Int) -> PlaylistDetail {
        PlaylistDetail(id: "VLPL", title: "P", tracks: (0..<songs).map { Track(id: "\($0)", title: "t") })
    }

    @Test("It waits past empty answers and failed requests until songs appear")
    func testWaits() async {
        let server = Server(songsPerCall: [0, nil, 3])
        let ready = await InnerTubeClient.waitForSongs(attempts: 5, pause: .zero) {
            detail(try await server.next())
        }
        #expect(ready)
        #expect(await server.calls == 3)
    }

    @Test("It gives up rather than waiting for ever")
    func testGivesUp() async {
        let server = Server(songsPerCall: [0])
        let ready = await InnerTubeClient.waitForSongs(attempts: 4, pause: .zero) {
            detail(try await server.next())
        }
        #expect(!ready)
        #expect(await server.calls == 4)
    }
}

/// Answers each call with the next song count, repeating the last; nil is a failed request.
private actor Server {
    private let songsPerCall: [Int?]
    private(set) var calls = 0

    init(songsPerCall: [Int?]) { self.songsPerCall = songsPerCall }

    func next() throws -> Int {
        let answer = songsPerCall[min(calls, songsPerCall.count - 1)]
        calls += 1
        guard let answer else { throw URLError(.timedOut) }
        return answer
    }
}
