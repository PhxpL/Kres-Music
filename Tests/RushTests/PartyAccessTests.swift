import Foundation
import Testing
@testable import RushCore

@Suite("What a party guest may do")
struct PartyAccessTests {
    private let guest = RemotePairing.Access.guest(UUID())

    @Test("Guests can search, add, take back and read, and nothing else")
    func guestAllowlist() {
        let allowed = ["party-search", "party-add", "party-remove", "get-queue", "get-lyrics", "get-status", "get-currentmediaitem"]
        let refused = [
            "play", "pause", "playpause", "next", "previous", "seek", "volume", "shuffle", "repeat", "like",
            "toggle-like", "private", "toggle-private", "rate", "playback-rate", "play-queue-index", "anything-new"
        ]
        #expect(allowed.allSatisfy { RemoteControlServer.isAllowed($0, for: guest) })
        #expect(!refused.contains { RemoteControlServer.isAllowed($0, for: guest) })
    }

    @Test("A connection nobody let in may do nothing")
    func noRecordNoAccess() {
        #expect(!RemoteControlServer.isAllowed("play", for: nil))
        #expect(!RemoteControlServer.isAllowed("get-queue", for: nil))
    }

    @Test("TV stage is strictly read-only")
    func tvStageAllowlist() {
        let allowed = ["get-queue", "get-lyrics", "get-status", "get-currentmediaitem"]
        let refused = [
            "play", "pause", "playpause", "next", "previous", "seek", "volume",
            "party-search", "party-add", "party-remove", "party-cheer", "queue-move", "queue-remove"
        ]
        #expect(allowed.allSatisfy { RemoteControlServer.isAllowed($0, for: .tvStage) })
        #expect(!refused.contains { RemoteControlServer.isAllowed($0, for: .tvStage) })
    }

    @Test("Paired phones, the PIN and this Mac control the player but are not guests")
    func controllers() {
        for access in [RemotePairing.Access.pin, .phone(UUID()), .thisMac] {
            #expect(RemoteControlServer.isAllowed("play", for: access))
            #expect(!RemoteControlServer.isAllowed("party-add", for: access))
        }
    }

    @Test("A party opens the network for guests only")
    func partyOnlyNetwork() {
        let partyOnly = RemoteControlConfig(isEnabled: false, allowLAN: true, isParty: true)
        #expect(partyOnly.listens && partyOnly.opensLAN)
        #expect(!partyOnly.acceptsPhones && !partyOnly.acceptsThisMac)
        let macOnly = RemoteControlConfig(isEnabled: true, allowLAN: false, isParty: true)
        #expect(macOnly.opensLAN && macOnly.acceptsThisMac && !macOnly.acceptsPhones)
        let off = RemoteControlConfig(isEnabled: false, allowLAN: true)
        #expect(!off.listens && !off.opensLAN)
    }

    @Test("Only complete requests are passed on")
    func requests() {
        let read = RemoteControlServer.guestRequest(from:)
        #expect(read(["action": "party-search", "query": " abba "]) == .search("abba"))
        #expect(read(["action": "party-add", "id": "x"]) == .add("x"))
        #expect(read(["action": "party-remove", "id": "x"]) == .remove("x"))
        #expect(read(["action": "party-cheer", "cheer": "🔥"]) == .cheer(.fire))
        #expect(read(["action": "party-cheer", "cheer": "<b>hi</b>"]) == nil)
        #expect(read(["action": "party-search"]) == nil)
        #expect(read(["action": "party-search", "query": "  "]) == nil)
        #expect(read(["action": "party-add", "id": 5]) == nil)
        #expect(read(["action": "party-remove", "id": ""]) == nil)
        #expect(read(["action": "play"]) == nil)
        let long = String(repeating: "a", count: 500)
        #expect(read(["action": "party-search", "query": long]) == .search(String(repeating: "a", count: 100)))
    }

    @Test("Each guest sees who added what, and which songs are theirs")
    func queueForViewer() {
        let mia = PartyGuest(id: UUID(), name: "Mia"), leo = PartyGuest(id: UUID(), name: "Leo")
        let tracks = ["old", "h", "m", "l"].map { Track(id: $0, title: $0) }
        let owners = ["m": mia, "l": leo]
        let forMia = RemoteControlServer.queuePayload(tracks, currentIndex: 1, owners: owners, viewer: mia.id)
        #expect(forMia.compactMap { $0["id"] as? String } == ["h", "m", "l"])
        #expect(forMia.map { $0["addedBy"] as? String } == [nil, "Mia", "Leo"])
        #expect(forMia.map { $0["isMine"] as? Bool } == [false, true, false])
        #expect(forMia.map { $0["index"] as? Int } == [1, 2, 3])

        let forHost = RemoteControlServer.queuePayload(tracks, currentIndex: 1, owners: owners, viewer: nil)
        #expect(forHost.count == 4)
        #expect(forHost.allSatisfy { $0["isMine"] == nil })
        #expect(forHost[2]["addedBy"] as? String == "Mia")
    }

    @Test("Guests are sent only the start of a very long queue")
    func longQueue() {
        let tracks = (0..<5_000).map { Track(id: "\($0)", title: "\($0)") }
        #expect(RemoteControlServer.queuePayload(tracks, currentIndex: 10, owners: [:], viewer: UUID()).count == 100)
        #expect(RemoteControlServer.queuePayload(tracks, currentIndex: 10, owners: [:], viewer: nil).count == 5_000)
    }
}

/// A real server on this Mac, and a guest who tries things.
@Suite("A party over the network", .serialized)
struct PartyServerTests {
    private actor Log {
        private(set) var commands = 0
        private(set) var requests: [GuestRequest] = []
        func command() { commands += 1 }
        func request(_ request: GuestRequest) { requests.append(request) }
    }

    private let server = RemoteControlServer()
    private let log = Log()
    /// Below the ports macOS hands out to other programs.
    private let port = UInt16.random(in: 30_000...49_000)
    private let pin = "482913"

    private func configure(isEnabled: Bool = false, allowLAN: Bool = false, isParty: Bool) async {
        let log = log
        await server.setPairing(pin: pin, phones: []) { _ in }
        let config = RemoteControlConfig(isEnabled: isEnabled, allowLAN: allowLAN, port: port, isParty: isParty)
        await server.configure(config: config, webRemoteHTML: nil) { _ in await log.command() }
    }

    private func startParty() async -> String {
        let log = log
        return await server.startParty(onGuestsChanged: { _ in }) { _, request in
            await log.request(request)
            if case .search = request { return .results([Track(id: "s", title: "<Song>")]) }
            return .refused(.unknownSong)
        }
    }

    private func call(_ path: String, _ method: String = "GET", _ headers: [String: String] = [:]) async throws -> (status: Int, json: [String: Any]) {
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(port)\(path)")))
        request.httpMethod = method
        request.timeoutInterval = 3
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        for attempt in 1... { // The listener needs a moment to open.
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                return ((response as? HTTPURLResponse)?.statusCode ?? 0, json ?? [:])
            } catch where attempt < 20 {
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        return (0, [:])
    }

    private func join(_ code: String, _ name: String) async throws -> (status: Int, json: [String: Any]) {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return try await call("/api/party/join", "POST", ["X-KresMusic-Party": code, "X-KresMusic-Name": encoded])
    }

    private func socket(_ token: String?) throws -> URLSessionWebSocketTask {
        let query = token.map { "?token=\($0)" } ?? ""
        let task = URLSession.shared.webSocketTask(with: try #require(URL(string: "ws://127.0.0.1:\(port)/ws\(query)")))
        task.resume()
        return task
    }

    /// Reads messages until one of this type arrives.
    private func next(_ type: String, from socket: URLSessionWebSocketTask) async throws -> [String: Any] {
        let watchdog = Task { try await Task.sleep(for: .seconds(5)); socket.cancel() }
        defer { watchdog.cancel() }
        while true {
            guard case .string(let text) = try await socket.receive(),
                  let json = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { continue }
            if json["type"] as? String == type { return json }
        }
    }

    private func snapshot() -> RemotePlaybackSnapshot {
        RemotePlaybackSnapshot(
            trackId: "h", title: "Host song", artist: "A", album: nil, artworkURL: nil, isPlaying: true, position: 1,
            duration: 2, volume: 0.3, playbackRate: 1, isShuffle: false, repeatMode: "off", isPrivateSession: true, isLiked: true
        )
    }

    @Test("With the remote switched off, only guests get in, and only as guests")
    func guestsOnly() async throws {
        await configure(isParty: true)
        let code = await startParty()
        await server.broadcastState(snapshot())

        #expect(try await call("/api/state").status == 401)
        #expect(try await call("/api/state", "GET", ["X-KresMusic-Token": pin]).status == 401)
        #expect(try await call("/api/pair", "POST", ["X-KresMusic-Pair": pin]).status == 401)
        #expect(try await join("wrong", "Mia").json["error"] as? String == "wrongCode")
        #expect(try await join(code, " ").status == 409)

        let joined = try await join(code, "มีอา 🎉")
        #expect(joined.json["name"] as? String == "มีอา 🎉")
        let key = try #require(joined.json["key"] as? String)
        #expect(try await call("/api/state", "GET", ["X-KresMusic-Token": key]).status == 401)
        #expect(try await call("/api/party/me", "GET", ["X-KresMusic-Token": key]).status == 200)

        let phone = try socket(key)
        let state = try await next("playbackStateUpdate", from: phone)["data"] as? [String: Any]
        #expect(Set((state ?? [:]).keys) == ["title", "artist", "isPlaying", "position", "duration"])
        try await phone.send(.string(#"{"action":"next"}"#))
        try await phone.send(.string(#"{"action":"volume","volume":1}"#))
        try await phone.send(.string(#"{"action":"party-search","query":"abba"}"#))
        let results = try await next("party-results", from: phone)["data"] as? [[String: Any]]
        #expect(results?.first?["title"] as? String == "<Song>")
        try await phone.send(.string(#"{"action":"party-add","id":"zzz"}"#))
        #expect(try await next("party-refused", from: phone)["data"] as? String == "unknownSong")
        #expect(await log.commands == 0)
        #expect(await log.requests == [.search("abba"), .add("zzz")])
        await server.stop()
    }

    @Test("A removed guest is told, loses the key and cannot use the old code")
    func removing() async throws {
        await configure(isParty: true)
        let code = await startParty()
        let key = try #require(try await join(code, "Mia").json["key"] as? String)
        let phone = try socket(key)
        _ = try await next("queue", from: phone)
        let mia = try #require(await server.guestsAtParty.first)
        let newCode = await server.removeGuest(mia.id)
        #expect(newCode != nil && newCode != code)
        _ = try await next("party-kicked", from: phone)
        #expect(try await call("/api/party/me", "GET", ["X-KresMusic-Token": key]).status == 401)
        #expect(try await join(code, "Mia").status == 401)
        await server.stop()
    }

    @Test("Ending the party tells the guests and closes the port, or leaves the remote as it was")
    func ending() async throws {
        await configure(isEnabled: true, isParty: false)
        #expect(try await call("/api/state").status == 200)
        await configure(isEnabled: true, isParty: true)
        let code = await startParty()
        let key = try #require(try await join(code, "Mia").json["key"] as? String)
        let phone = try socket(key)
        _ = try await next("queue", from: phone)
        await server.endParty()
        await configure(isEnabled: true, isParty: false)
        _ = try await next("party-over", from: phone)
        #expect(try await call("/api/party/me", "GET", ["X-KresMusic-Token": key]).status == 401)
        #expect(try await call("/api/state").status == 200)

        await configure(isEnabled: false, isParty: false)
        await #expect(throws: (any Error).self) { try await call("/api/state") }
    }

    @Test("A guest cannot use their own key to go on guessing the PIN", arguments: ["alternating", "together", "rejoining"])
    func guessingThePIN(how: String) async throws {
        await configure(isEnabled: true, allowLAN: true, isParty: true)
        let code = await startParty()
        let key = try #require(try await join(code, "Mia").json["key"] as? String)
        for guess in 100_000..<100_012 {
            if how == "together" {
                _ = try await call("/api/state?token=\(key)", "GET", ["X-KresMusic-Token": "\(guess)"])
                continue
            }
            _ = try await call("/api/pair", "POST", ["X-KresMusic-Pair": "\(guess)"])
            if how == "rejoining" { _ = try await join(code, "Mia") }
            else { _ = try await call("/api/party/me", "GET", ["X-KresMusic-Token": key]) }
        }
        #expect(try await call("/api/pair", "POST", ["X-KresMusic-Pair": pin]).status == 401)
        await server.stop()
    }

    @Test("After the host's phone was asleep, guests come back with the same key")
    func reopening() async throws {
        await configure(isParty: true)
        let code = await startParty()
        let key = try #require(try await join(code, "Mia").json["key"] as? String)
        await server.reopen()
        #expect(try await call("/api/party/me", "GET", ["X-KresMusic-Token": key]).status == 200)

        await configure(isParty: false)
        await server.reopen()
        await #expect(throws: (any Error).self) { try await call("/") }
    }

    @Test("A party opens the network when the remote was on for this computer only")
    func widening() async throws {
        await configure(isEnabled: true, isParty: false)
        #expect(try await call("/").status == 200)
        await configure(isEnabled: true, isParty: true)
        #expect(try await call("/").status == 200)
        await server.stop()
    }

    @Test("A guest who guesses codes is locked out")
    func guessing() async throws {
        await configure(isParty: true)
        let code = await startParty()
        for number in 1...10 { _ = try await join("guess-\(number)", "Mia") }
        #expect(try await join(code, "Mia").status == 401)
        await server.stop()
    }

    @Test("TV stage page and QR PNG endpoints follow party state")
    func tvStageEndpoints() async throws {
        await configure(isEnabled: true, isParty: false)
        #expect(try await call("/tv").status == 200)
        #expect(try await call("/api/party/qr.png").status == 404)

        await configure(isEnabled: true, isParty: true)
        _ = await startParty()
        await server.updatePartyTVInfo(joinLink: "http://127.0.0.1/party", guestCount: 2, qrPNG: Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(try await call("/tv").status == 200)
        #expect(try await call("/api/party/qr.png").status == 200)
        await server.endParty()
        #expect(try await call("/api/party/qr.png").status == 404)
        await server.stop()
    }
}
