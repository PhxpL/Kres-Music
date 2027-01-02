import Foundation
import Network
import Testing
@testable import RushCore

@Suite("Pass 3 Web Remote A-B loop & security regressions")
struct Pass3SecurityAndRemoteTests {
    // MARK: - Web Remote A-B Loop & Output Device Badge

    @Test("RemoteCommandParser decodes A-B practice loop actions")
    func parsesABLoopCommands() {
        let cases: [(String, RemoteCommand)] = [
            ("ab-loop-set-a", .setABLoopStart),
            ("ab-loop-set-b", .setABLoopEnd),
            ("ab-loop-toggle", .toggleABLoop),
            ("ab-loop-clear", .clearABLoop)
        ]
        for (action, expected) in cases {
            let parsed = RemoteControlServer.parsePlayerCommand(action: action, json: ["action": action])
            #expect(parsed != nil)
            switch (parsed, expected) {
            case (.setABLoopStart, .setABLoopStart),
                 (.setABLoopEnd, .setABLoopEnd),
                 (.toggleABLoop, .toggleABLoop),
                 (.clearABLoop, .clearABLoop):
                break
            default:
                Issue.record("Unexpected command for \(action)")
            }
        }
    }

    @Test("A-B loop actions are owner-only and denied for guests (even DJ) and TV stage")
    func abLoopAccessControl() {
        let actions = ["ab-loop-set-a", "ab-loop-set-b", "ab-loop-toggle", "ab-loop-clear"]
        let guest = RemotePairing.Access.guest(UUID())
        for action in actions {
            #expect(!RemoteControlServer.isAllowed(action, for: nil))
            #expect(!RemoteControlServer.isAllowed(action, for: guest, guestCanControl: false))
            #expect(!RemoteControlServer.isAllowed(action, for: guest, guestCanControl: true))
            #expect(!RemoteControlServer.isAllowed(action, for: .tvStage))
            for owner in [RemotePairing.Access.pin, .phone(UUID()), .thisMac] {
                #expect(RemoteControlServer.isAllowed(action, for: owner))
            }
        }
    }

    @Test("Guest envelope redacts A-B loop, output device, and unsafe artwork URLs")
    func guestEnvelopeRedactsOwnerMetadata() throws {
        let ab = RemoteABLoopSnapshot(startSeconds: 12.5, endSeconds: 34.0, isActive: true, completedLoops: 3)
        let dev = RemoteOutputDeviceSnapshot(name: "AirPods Pro 2", transportLabel: "Bluetooth", symbol: "headphones")
        let snap = RemotePlaybackSnapshot(
            trackId: "t1", title: "Song", artist: "Artist", album: "Album",
            artworkURL: "https://nav.example/rest/getCoverArt?id=1&p=secret",
            isPlaying: true, position: 15, duration: 180, volume: 0.7, playbackRate: 1.0,
            isShuffle: false, repeatMode: "off", isPrivateSession: false, isLiked: true,
            abLoop: ab, outputDevice: dev
        )
        let ownerJSON = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(RemoteStateEnvelope(data: snap))
        ) as? [String: Any]
        let ownerData = try #require(ownerJSON?["data"] as? [String: Any])
        #expect(ownerData["abLoop"] != nil)
        #expect(ownerData["outputDevice"] != nil)

        let guestJSON = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(RemoteGuestStateEnvelope(snap))
        ) as? [String: Any]
        let guestData = try #require(guestJSON?["data"] as? [String: Any])
        #expect(guestData["abLoop"] == nil)
        #expect(guestData["outputDevice"] == nil)
        #expect(guestData["artworkURL"] == nil)

        var jsArt = snap
        jsArt.artworkURL = "javascript:alert(1)"
        let jsGuest = RemoteGuestStateEnvelope(jsArt)
        #expect(jsGuest.data.artworkURL == nil)

        var malformedArt = snap
        malformedArt.artworkURL = "not a valid url ?u=admin&t=tok"
        let malformedGuest = RemoteGuestStateEnvelope(malformedArt)
        #expect(malformedGuest.data.artworkURL == nil)
    }

    @Test("Legacy RemotePlaybackSnapshot JSON decodes cleanly without new optional fields")
    func legacySnapshotBackwardsCompatible() throws {
        let json = """
        {
          "trackId": "t1", "title": "Track", "artist": "Art", "album": null, "artworkURL": null,
          "isPlaying": false, "position": 0, "duration": 100, "volume": 0.5, "playbackRate": 1,
          "isShuffle": false, "repeatMode": "off", "isPrivateSession": false, "isLiked": false
        }
        """
        let decoded = try JSONDecoder().decode(RemotePlaybackSnapshot.self, from: Data(json.utf8))
        #expect(decoded.abLoop == nil)
        #expect(decoded.outputDevice == nil)
    }

    // MARK: - HTTP Header, Host, Origin, and Route Hardening

    @Test("RemoteHTTPCodec rejects duplicate headers, bad origins, and malformed IPv6 hosts")
    func remoteHTTPCodecHardening() {
        let dupOrigin = "GET /api/state HTTP/1.1\r\nHost: 127.0.0.1:26369\r\nOrigin: https://evil.example\r\nOrigin: http://127.0.0.1:26369"
        #expect(RemoteHTTPCodec.parseRequest(dupOrigin) == nil)
        let dupHost = "GET / HTTP/1.1\r\nHost: evil.example\r\nHost: 127.0.0.1:26369"
        #expect(RemoteHTTPCodec.parseRequest(dupHost) == nil)
        let dupToken = "GET /api/state HTTP/1.1\r\nHost: 127.0.0.1:26369\r\nX-KresMusic-Token: a\r\nX-KresMusic-Token: b"
        #expect(RemoteHTTPCodec.parseRequest(dupToken) == nil)

        #expect(!RemoteHTTPCodec.isValidPath("//evil.example/ws"))
        #expect(!RemoteHTTPCodec.isTrustedRequest(host: "[::1]evil.com:26369", origin: nil))
        #expect(!RemoteHTTPCodec.isTrustedRequest(host: "127.0.0.1:99999", origin: nil))
        #expect(!RemoteHTTPCodec.isTrustedRequest(host: "127.0.0.1:26369", origin: "ftp://127.0.0.1:26369"))
        #expect(!RemoteHTTPCodec.isTrustedRequest(host: "127.0.0.1:26369", origin: "http://127.0.0.1:26369/path"))
        #expect(!RemoteHTTPCodec.isTrustedRequest(host: "127.0.0.1:26369", origin: "http://user@127.0.0.1:26369"))

        let badState = RemoteHTTPRequest(method: "GET", rawPath: "/api/statefoo", headers: [:])
        #expect(RemoteHTTPCodec.classifyRoute(for: badState) == .notFound)
        let goodState = RemoteHTTPRequest(method: "GET", rawPath: "/api/state?v=1", headers: [:])
        #expect(RemoteHTTPCodec.classifyRoute(for: goodState) == .state)
    }

    @Test("RangeProxyHTTP blocks duplicate headers, strict path tricks, Range override, and bad lengths")
    func rangeProxyHTTPHardening() throws {
        let hex32 = "0123456789abcdef0123456789abcdef"
        let validRaw = "GET /stream/\(hex32).m4a HTTP/1.1\r\nHost: 127.0.0.1:50000\r\nConnection: not-keep-alive"
        let valid = try #require(RangeProxyHTTP.parseRequest(validRaw))
        #expect(valid.isValidStreamPath)
        #expect(valid.streamId == hex32)
        #expect(!valid.keepAlive)

        let nestedPath = "GET /stream//stream/\(hex32).m4a HTTP/1.1\r\nHost: 127.0.0.1:50000"
        #expect(RangeProxyHTTP.parseRequest(nestedPath)?.isValidStreamPath == false)

        let dupOrigin = "GET /stream/\(hex32).m4a HTTP/1.1\r\nHost: 127.0.0.1:50000\r\nOrigin: https://evil.example\r\nOrigin: "
        #expect(RangeProxyHTTP.parseRequest(dupOrigin) == nil)
        #expect(!RangeProxyHTTP.isTrustedLocalRequest(host: "[::1]evil.com:50000", origin: nil))

        let asset = StreamAsset(
            videoId: "vid",
            url: try #require(URL(string: "https://example.com/a.m4a")),
            mimeType: "audio/mp4",
            bitrateKbps: 128,
            loudnessDb: nil,
            clientName: "WEB_REMIX",
            mediaHeaders: ["range": "bytes=0-1", "User-Agent": "Test"],
            expiresAt: .distantFuture
        )
        let req = RangeProxyHTTP.makeWindowRequest(asset: asset, start: 100, end: 200)
        #expect(req.value(forHTTPHeaderField: "Range") == "bytes=100-200")
        #expect(req.value(forHTTPHeaderField: "User-Agent") == "Test")

        let badRangeURL = try #require(URL(string: "https://example.com/a.m4a"))
        let badResp = try #require(HTTPURLResponse(
            url: badRangeURL, statusCode: 206, httpVersion: nil,
            headerFields: ["Content-Range": "bytes 0-3/-5"]
        ))
        let bounds = RangeProxyHTTP.WindowBounds(start: 0, end: 3, knownTotal: nil, maxUnrangedBodyBytes: 10)
        let parsed206 = try RangeProxyHTTP.parseWindowResponse(data: Data([1, 2, 3, 4]), response: badResp, bounds: bounds)
        #expect(parsed206.totalLength == 4)

        let lyingResp = try #require(HTTPURLResponse(
            url: badRangeURL, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": "4"]
        ))
        #expect(throws: InnerTubeError.self) {
            try RangeProxyHTTP.parseWindowResponse(data: Data(repeating: 0, count: 20), response: lyingResp, bounds: bounds)
        }
    }

    @Test("RangeProxyServer enforces 403, 405, and 404 over loopback NWConnection")
    func rangeProxyLoopbackResponses() async throws {
        let port = try await RangeProxyServer.shared.ensureStarted()

        let crossOrigin = try await rawLoopbackRequest(
            port: port,
            payload: "GET /stream/0123456789abcdef0123456789abcdef.m4a HTTP/1.1\r\n"
                + "Host: 127.0.0.1:\(port)\r\nOrigin: https://evil.example\r\nConnection: close\r\n\r\n"
        )
        #expect(crossOrigin.hasPrefix("HTTP/1.1 403 Forbidden"))

        let badHost = try await rawLoopbackRequest(
            port: port,
            payload: "GET /stream/0123456789abcdef0123456789abcdef.m4a HTTP/1.1\r\n"
                + "Host: evil.example:\(port)\r\nConnection: close\r\n\r\n"
        )
        #expect(badHost.hasPrefix("HTTP/1.1 403 Forbidden"))

        let postResp = try await rawLoopbackRequest(
            port: port,
            payload: "POST /stream/0123456789abcdef0123456789abcdef.m4a HTTP/1.1\r\n"
                + "Host: 127.0.0.1:\(port)\r\nConnection: close\r\n\r\n"
        )
        #expect(postResp.hasPrefix("HTTP/1.1 405 Method Not Allowed"))

        let missing = try await rawLoopbackRequest(
            port: port,
            payload: "GET /stream/0123456789abcdef0123456789abcdef.m4a HTTP/1.1\r\n"
                + "Host: 127.0.0.1:\(port)\r\nConnection: close\r\n\r\n"
        )
        #expect(missing.hasPrefix("HTTP/1.1 404 Not Found"))
    }

    // MARK: - Subsonic, Discord, Cookies, Parsers, AudioDeviceProfileManager

    @Test("Subsonic private host check rejects spoofed prefixes")
    func subsonicPrivateHostValidation() {
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("127.0.0.1"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("10.0.0.5"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("172.16.5.2"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("192.168.1.10"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("169.254.1.2"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("[::1]"))
        #expect(SubsonicServerConfig.isPrivateOrLocalHost("nas.local"))
        #expect(!SubsonicServerConfig.isPrivateOrLocalHost("10.attacker.com"))
        #expect(!SubsonicServerConfig.isPrivateOrLocalHost("192.168.evil.com"))
        #expect(!SubsonicServerConfig.isPrivateOrLocalHost("172.16.evil.com"))
        #expect(!SubsonicServerConfig.isPrivateOrLocalHost("172.32.0.1"))
    }

    @Test("DiscordIPCClient strictly percent-encodes query delimiters in track ID")
    func discordQueryEncoding() throws {
        let track = Track(id: "abc&list=evil#frag+1", title: "T", artists: [ArtistRef(name: "A")])
        let dict = DiscordIPCClient.buildActivityDictionary(track: track, startMs: 0, endMs: nil)
        let url = try #require(dict["details_url"] as? String)
        #expect(url == "https://music.youtube.com/watch?v=abc%26list%3Devil%23frag%2B1")
    }

    @Test("Cookie parser drops entries containing ASCII control characters")
    func cookieControlScalarRejection() {
        let raw = "SAPISID=good123; BAD\u{0007}=x; EVIL=val\u{007F}; OTHER=ok"
        let jar = YouTubeAuthManager.parseCookies(from: raw)
        #expect(jar["SAPISID"] == "good123")
        #expect(jar["OTHER"] == "ok")
        #expect(jar.count == 2)
        let normalized = YouTubeAuthManager.normalizeCookieHeader(raw)
        #expect(normalized == "SAPISID=good123; OTHER=ok")
    }

    @Test("Playlist parsers reject non-finite/huge durations and deep XSPF nesting")
    func playlistParserBounds() throws {
        let csv = "Track Name,Duration (s)\nGood,120\nInf,inf\nHuge,9e999\n"
        let csvAlbum = try PlaylistFileParser.parseCSV(csv)
        #expect(csvAlbum.tracks.count == 3)
        #expect(csvAlbum.tracks[0].durationSeconds == 120)
        #expect(csvAlbum.tracks[1].durationSeconds == nil)
        #expect(csvAlbum.tracks[2].durationSeconds == nil)

        let deepOpen = String(repeating: "<a>", count: 70)
        let deepClose = String(repeating: "</a>", count: 70)
        let deepXSPF = "<playlist><trackList>\(deepOpen)<track><title>T</title></track>\(deepClose)</trackList></playlist>"
        #expect(throws: PlaylistFileImportError.malformedXML) {
            try PlaylistFileParser.parseXSPF(deepXSPF)
        }

        let infXSPF = "<playlist><trackList><track><title>T</title><duration>9e999</duration></track></trackList></playlist>"
        let parsedXSPF = try PlaylistFileParser.parseXSPF(infXSPF)
        #expect(parsedXSPF.tracks.first?.durationSeconds == nil)
    }

    @Test("LRCParser extracts all timestamps on multi-tag chorus lines")
    func lrcMultiTagParsing() {
        let lines = LRCParser.parse("[00:01.00][00:05.50]Repeated Chorus")
        #expect(lines.count == 2)
        #expect(lines[0].startMs == 1_000)
        #expect(lines[1].startMs == 5_500)
        #expect(lines[0].text == "Repeated Chorus")
        #expect(lines[1].text == "Repeated Chorus")
    }

    @Test("AudioDeviceProfileManager preserves maxVolume and preampDb across DSP edits and reset")
    @MainActor
    func safetyLimitsSurviveSettingsEditsAndReset() throws {
        let suite = "Pass3.safety.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let manager = AudioDeviceProfileManager(store: defaults, startMonitoring: false)
        let iem = AudioOutputDevice(id: "iem-pass3", name: "Sensitive IEM", transport: .usb)
        _ = manager.applyDeviceChange(iem, currentSettings: AudioDSPSettings())
        manager.setSafetyLimits(maxVolume: 0.55, preampDb: -4.5, for: iem.id)

        var tweaked = AudioDSPSettings()
        tweaked.isEQEnabled = true
        tweaked.bandGains[0] = 2.0
        manager.recordSettingsChange(tweaked)
        #expect(manager.profiles[iem.id]?.maxVolume == 0.55)
        #expect(manager.profiles[iem.id]?.preampDb == -4.5)

        _ = manager.resetActiveDeviceProfile(currentSettings: tweaked)
        #expect(manager.profiles[iem.id]?.maxVolume == 0.55)
        #expect(manager.profiles[iem.id]?.preampDb == -4.5)
    }

    // MARK: - Loopback Helper

    private func rawLoopbackRequest(port: UInt16, payload: String) async throws -> String {
        let nwPort = try #require(NWEndpoint.Port(rawValue: port))
        let connection = NWConnection(host: "127.0.0.1", port: nwPort, using: .tcp)
        let queue = DispatchQueue(label: "com.kresmusic.test.loopback")
        defer { connection.cancel() }

        return try await withCheckedThrowingContinuation { continuation in
            final class Box: @unchecked Sendable {
                var done = false
                let lock = NSLock()
                func finish(_ body: () -> Void) {
                    lock.lock()
                    defer { lock.unlock() }
                    guard !done else { return }
                    done = true
                    body()
                }
            }
            let box = Box()
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(content: Data(payload.utf8), completion: .contentProcessed { sendErr in
                        if let sendErr {
                            box.finish { continuation.resume(throwing: sendErr) }
                            return
                        }
                        connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { data, _, _, recvErr in
                            if let data, !data.isEmpty {
                                let text = String(data: data, encoding: .utf8) ?? ""
                                box.finish { continuation.resume(returning: text) }
                            } else if let recvErr {
                                box.finish { continuation.resume(throwing: recvErr) }
                            } else {
                                box.finish { continuation.resume(returning: "") }
                            }
                        }
                    })
                case .failed(let err):
                    box.finish { continuation.resume(throwing: err) }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }
}
