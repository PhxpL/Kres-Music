import Foundation
import Network
import Testing
@testable import RushCore

@Suite("RushCore Tests")
struct RushCoreTests {

    // MARK: - Auth, SAPISIDHASH, DataSyncId, Cookies & Account Menu

    @Test("SAPISIDHASH matches Google web auth format and cookie priority")
    func testSapisidHash() {
        let cookie = "SID=abc; SAPISID=mysecret123; __Secure-3PAPISID=fallback3p; HSID=xyz"
        #expect(YouTubeAuthManager.signingSecret(from: cookie) == "mysecret123")

        let secureOnly = "__Secure-1PAPISID=first1p; __Secure-3PAPISID=pref3p"
        #expect(YouTubeAuthManager.signingSecret(from: secureOnly) == "pref3p")

        let onePOnly = "__Secure-1PAPISID=only1p"
        #expect(YouTubeAuthManager.signingSecret(from: onePOnly) == "only1p")

        let hash = YouTubeAuthManager.sapisidHash(secret: "mysecret123", origin: "https://music.youtube.com", timestamp: 1700000000)
        #expect(hash.hasPrefix("SAPISIDHASH 1700000000_"))
        #expect(hash.count == "SAPISIDHASH 1700000000_".count + 40)
    }

    @Test("A set proxy carries the traffic and is never bypassed", arguments: [ProxySettings.Kind.http, .socks5])
    func testProxyRouting(kind: ProxySettings.Kind) async throws {
        let proxy = try RefusingProxy()
        let port = try await proxy.start()
        defer { proxy.stop() }

        let network = AppNetwork()
        network.holdUntilConfigured()
        let session = ProxiedSession(network: network, configuration: { .ephemeral })
        let request = Task { try await session.data(from: URL(string: "https://example.invalid/")!) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(proxy.received.isEmpty, "held until configured")

        let changed = network.configure(ProxySettings(kind: kind, host: "127.0.0.1", port: port))
        #expect(!changed)
        await #expect(throws: (any Error).self) { _ = try await request.value }
        let firstBytes = try #require(proxy.received.first)
        switch kind {
        case .http: #expect(String(decoding: firstBytes, as: UTF8.self).hasPrefix("CONNECT example.invalid:443"))
        case .socks5: #expect(firstBytes.first == 5)
        }
    }

    @Test("Web remote rejects foreign origins and rebound host names")
    func testRemoteRequestTrust() {
        let trusted = RemoteControlServer.isTrustedRequest
        #expect(trusted("127.0.0.1:26369", nil))
        #expect(trusted("127.0.0.1:26369", "http://127.0.0.1:26369"))
        #expect(trusted("192.168.1.20:26369", "http://192.168.1.20:26369"))
        #expect(trusted("My-Mac.local:26369", "http://my-mac.local:26369"))
        #expect(trusted("[::1]:26369", "http://[::1]:26369"))
        #expect(!trusted("127.0.0.1:26369", "https://evil.example"))
        #expect(!trusted("127.0.0.1:26369", "null"))
        #expect(!trusted("evil.example:26369", "http://evil.example:26369"))
    }

    @Test("Top search result splits its subtitle into artist and duration")
    func testSearchCardSubtitle() throws {
        let card: [String: Any] = [
            "title": ["runs": [[
                "text": "Nude",
                "navigationEndpoint": ["watchEndpoint": ["videoId": "abc123"]]
            ]]],
            "subtitle": ["runs": [["text": "Song"], ["text": " • "], ["text": "Radiohead"], ["text": " • "], ["text": "4:15"]]]
        ]
        let track = try #require(InnerTubeParser.parseSearchResults(["musicCardShelfRenderer": card]).tracks.first)
        #expect(track.artists.map(\.name) == ["Radiohead"])
        #expect(track.durationSeconds == 255)
    }

    @Test("authHeaders includes PageId only for non-blank brand channels")
    func testAuthHeadersPageId() {
        let personal = YouTubeSession(cookie: "SAPISID=sec", authUser: "2", pageId: "   ", dataSyncId: "sync1")
        let personalHeaders = YouTubeAuthManager.authHeaders(for: personal)
        #expect(personalHeaders["X-Goog-AuthUser"] == "2")
        #expect(personalHeaders["X-Origin"] == YouTubeAuthManager.musicOrigin)
        #expect(personalHeaders["X-Goog-PageId"] == nil)

        let brand = YouTubeSession(cookie: "SAPISID=sec", authUser: "0", pageId: "1029384756", dataSyncId: "sync2")
        let brandHeaders = YouTubeAuthManager.authHeaders(for: brand, origin: YouTubeAuthManager.youtubeOrigin)
        #expect(brandHeaders["X-Goog-PageId"] == "1029384756")
        #expect(brandHeaders["X-Origin"] == YouTubeAuthManager.youtubeOrigin)
    }

    @Test("normalizeDataSyncId takes the second part of a paired id, or the first")
    func testNormalizeDataSyncId() {
        #expect(YouTubeAuthManager.normalizeDataSyncId(nil) == nil)
        #expect(YouTubeAuthManager.normalizeDataSyncId("   ") == nil)
        #expect(YouTubeAuthManager.normalizeDataSyncId("singleToken123") == "singleToken123")
        #expect(YouTubeAuthManager.normalizeDataSyncId("accountPart||delegatedPart") == "delegatedPart")
        #expect(YouTubeAuthManager.normalizeDataSyncId("accountPart||") == "accountPart")
        #expect(YouTubeAuthManager.normalizeDataSyncId("||delegatedOnly") == "delegatedOnly")
        #expect(YouTubeAuthManager.normalizeDataSyncId("   ||   ") == nil)
    }

    @Test("Cookie parsing, normalization, domain priority, and authUser extraction")
    func testCookieParsingAndBuilding() throws {
        let raw = "Cookie: SID=abc==; HSID=xyz\nSAPISID=secret1; SID=newer==; empty="
        let parsed = YouTubeAuthManager.parseCookies(from: raw)
        #expect(parsed["SID"] == "newer==")
        #expect(parsed["HSID"] == "xyz")
        #expect(parsed["SAPISID"] == "secret1")
        #expect(parsed["empty"] == nil)

        let normalized = YouTubeAuthManager.normalizeCookieHeader(raw)
        #expect(normalized == "SID=newer==; HSID=xyz; SAPISID=secret1")

        let musicCookie = try #require(HTTPCookie(properties: [
            .domain: "music.youtube.com",
            .path: "/",
            .name: "SAPISID",
            .value: "musicSecret"
        ]))
        let googleCookie = try #require(HTTPCookie(properties: [
            .domain: ".google.com",
            .path: "/",
            .name: "SAPISID",
            .value: "googleSecret"
        ]))
        let unrelatedCookie = try #require(HTTPCookie(properties: [
            .domain: "example.com",
            .path: "/",
            .name: "SAPISID",
            .value: "evil"
        ]))
        let expiredCookie = try #require(HTTPCookie(properties: [
            .domain: ".youtube.com",
            .path: "/",
            .name: "OLD",
            .value: "stale",
            .expires: Date(timeIntervalSinceNow: -3600)
        ]))
        let authUserCookie = try #require(HTTPCookie(properties: [
            .domain: ".google.com",
            .path: "/",
            .name: "AUTHUSER",
            .value: "3"
        ]))

        let jarHeader = YouTubeAuthManager.buildCookieHeader(from: [
            googleCookie,
            musicCookie,
            unrelatedCookie,
            expiredCookie,
            authUserCookie
        ])
        let jarMap = YouTubeAuthManager.parseCookies(from: jarHeader)
        #expect(jarMap["SAPISID"] == "musicSecret")
        #expect(jarMap["OLD"] == nil)
        #expect(YouTubeAuthManager.extractAuthUser(from: [unrelatedCookie, authUserCookie]) == "3")
    }

    @Test("Account menu & brand channel parsing extracts header, pageId, and normalized dataSyncId")
    func testAccountMenuAndChannelParsing() {
        let json: [String: Any] = [
            "actions": [
                [
                    "openPopupAction": [
                        "popup": [
                            "multiPageMenuRenderer": [
                                "header": [
                                    "activeAccountHeaderRenderer": [
                                        "accountName": ["runs": [["text": "Rush"], ["text": " Listener"]]],
                                        "email": ["simpleText": "listener@example.com"],
                                        "channelHandle": ["simpleText": "@rushlistener"],
                                        "accountPhoto": [
                                            "thumbnails": [
                                                ["url": "//yt3.ggpht.com/small.jpg", "width": 88],
                                                ["url": "//yt3.ggpht.com/large.jpg", "width": 256]
                                            ]
                                        ]
                                    ]
                                ],
                                "sections": [
                                    [
                                        "multiPageMenuSectionRenderer": [
                                            "items": [
                                                [
                                                    "accountItem": [
                                                        "accountName": ["simpleText": "Personal Channel"],
                                                        "channelHandle": ["simpleText": "@personal"],
                                                        "isSelected": false,
                                                        "accountPhoto": ["thumbnails": [["url": "https://yt3.ggpht.com/p.jpg", "width": 120]]],
                                                        "serviceEndpoint": [
                                                            "selectActiveIdentityEndpoint": [
                                                                "supportedTokens": [
                                                                    ["accountSigninToken": ["signinUrl": "/signin"]],
                                                                    ["datasyncIdToken": ["datasyncIdToken": "acct1||syncPersonal"]]
                                                                ]
                                                            ]
                                                        ]
                                                    ]
                                                ],
                                                [
                                                    "accountItem": [
                                                        "accountName": ["runs": [["text": "Studio Brand"]]],
                                                        "accountByline": ["simpleText": "Brand account"],
                                                        "isSelected": true,
                                                        "accountPhoto": ["thumbnails": [["url": "//yt3.ggpht.com/b.jpg", "width": 160]]],
                                                        "serviceEndpoint": [
                                                            "selectActiveIdentityEndpoint": [
                                                                "supportedTokens": [
                                                                    ["pageIdToken": ["pageId": "114455667788"]],
                                                                    ["datasyncIdToken": ["datasyncIdToken": "acct1||syncBrand"]]
                                                                ]
                                                            ]
                                                        ]
                                                    ]
                                                ],
                                                [
                                                    "accountItem": [
                                                        "accountName": ["simpleText": "Invalid No Tokens"]
                                                    ]
                                                ]
                                            ]
                                        ]
                                    ]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ]

        let menu = YouTubeAuthManager.parseAccountMenu(json, defaultAuthUser: "1")
        #expect(menu.account?.name == "Rush Listener")
        #expect(menu.account?.email == "listener@example.com")
        #expect(menu.account?.handle == "@rushlistener")
        #expect(menu.account?.avatarURL?.absoluteString == "https://yt3.ggpht.com/large.jpg")

        #expect(menu.channels.count == 2)
        #expect(menu.channels[0].name == "Personal Channel")
        #expect(menu.channels[0].pageId == nil)
        #expect(menu.channels[0].dataSyncId == "syncPersonal")
        #expect(menu.channels[0].isBrandAccount == false)
        #expect(menu.channels[0].authUser == "1")

        #expect(menu.channels[1].name == "Studio Brand")
        #expect(menu.channels[1].pageId == "114455667788")
        #expect(menu.channels[1].dataSyncId == "syncBrand")
        #expect(menu.channels[1].isBrandAccount == true)
        #expect(menu.channels[1].isSelected == true)
        #expect(menu.channels[1].avatarURL?.absoluteString == "https://yt3.ggpht.com/b.jpg")
    }

    // MARK: - PlayerClient & RangeProxy

    @Test("PlayerClient matches stream URL client parameter")
    func testPlayerClientMatching() {
        let headsetURL = URL(string: "https://rr1---sn.googlevideo.com/videoplayback?c=VISIONOS&cver=1.02")!
        let matched = PlayerClient.forStreamURL(headsetURL)
        #expect(matched.clientName == "VISIONOS")
        #expect(matched.mediaHeaders()["Origin"] == nil)

        let webURL = URL(string: "https://rr1---sn.googlevideo.com/videoplayback?c=WEB_REMIX&cver=1.20260707.12.00")!
        let matchedWeb = PlayerClient.forStreamURL(webURL)
        #expect(matchedWeb.clientName == "WEB_REMIX")
        #expect(matchedWeb.mediaHeaders()["Origin"] == "https://music.youtube.com")
    }

    @Test("RangeProxyServer bypasses HLS and serves ranged slices with read-ahead")
    func testRangeProxyServerRangedSlicesAndReadAhead() async throws {
        let hlsURL = URL(string: "https://example.com/playlist.m3u8")!
        let hlsAsset = StreamAsset(
            videoId: "hls1",
            url: hlsURL,
            mimeType: "application/x-mpegURL",
            bitrateKbps: 256,
            loudnessDb: nil,
            clientName: "IOS",
            mediaHeaders: [:],
            isHLS: true
        )
        let passthrough = await RangeProxyServer.shared.proxiedURL(for: hlsAsset)
        #expect(passthrough == hlsURL)

        let totalBytes = 1_100_000
        let payload = Data((0..<totalBytes).map { UInt8($0 & 0xFF) })
        let stub = try LocalRangeStubServer(payload: payload)
        defer { stub.stop() }

        let upstreamURL = try #require(URL(string: "http://127.0.0.1:\(stub.port)/audio.m4a"))
        let asset = StreamAsset(
            videoId: "test-range-1",
            url: upstreamURL,
            mimeType: "audio/mp4; codecs=\"mp4a.40.2\"",
            bitrateKbps: 256,
            loudnessDb: -2.0,
            clientName: "IOS",
            mediaHeaders: ["User-Agent": "RushTest/1.0"],
            isHLS: false
        )

        let proxied = await RangeProxyServer.shared.proxiedURL(for: asset)
        #expect(proxied.host == "127.0.0.1")
        #expect(proxied.pathExtension == "m4a")

        var req1 = URLRequest(url: proxied)
        req1.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
        let (data1, resp1) = try await URLSession.shared.data(for: req1)
        let http1 = try #require(resp1 as? HTTPURLResponse)
        #expect(http1.statusCode == 206)
        #expect(http1.value(forHTTPHeaderField: "Content-Range") == "bytes 0-1023/\(totalBytes)")
        #expect(data1 == payload[0..<1024])

        // Give background read-ahead a moment to prefetch window 1 (512KB..1MB)
        try await Task.sleep(for: .milliseconds(150))

        let secondStart = 524_288
        let secondEnd = secondStart + 2047
        var req2 = URLRequest(url: proxied)
        req2.setValue("bytes=\(secondStart)-\(secondEnd)", forHTTPHeaderField: "Range")
        let (data2, resp2) = try await URLSession.shared.data(for: req2)
        let http2 = try #require(resp2 as? HTTPURLResponse)
        #expect(http2.statusCode == 206)
        #expect(data2 == payload[secondStart...secondEnd])

        // Window 0 + read-ahead Window 1 (and at most Window 2 read-ahead) — Window 1 should not be fetched twice
        let fetchedStarts = stub.recordedRangeStarts()
        #expect(fetchedStarts.contains(0))
        #expect(fetchedStarts.filter { $0 == 524_288 }.count == 1)
    }

    @Test("RangeProxyServer sends every byte it was asked for", arguments: [("bytes=0-2999999", 0), ("bytes=600000-", 600_000)])
    func testRangeProxyServerSendsWholeRange(range: String, start: Int) async throws {
        let totalBytes = 3_000_000
        let payload = Data((0..<totalBytes).map { UInt8(($0 / 7) & 0xFF) })
        let stub = try LocalRangeStubServer(payload: payload)
        defer { stub.stop() }
        let asset = StreamAsset(
            videoId: "test-whole-range",
            url: try #require(URL(string: "http://127.0.0.1:\(stub.port)/audio.m4a")),
            mimeType: "audio/mp4",
            bitrateKbps: 128,
            loudnessDb: nil,
            clientName: "IOS",
            mediaHeaders: [:],
            isHLS: false
        )

        var request = URLRequest(url: await RangeProxyServer.shared.proxiedURL(for: asset))
        request.setValue(range, forHTTPHeaderField: "Range")
        let (data, response) = try await URLSession.shared.data(for: request)

        // AVPlayer refuses a song whose answer is shorter than its request.
        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode == 206)
        #expect(http.value(forHTTPHeaderField: "Content-Range") == "bytes \(start)-\(totalBytes - 1)/\(totalBytes)")
        #expect(data == payload[start...])
    }

    @Test("A stream is tried at its end, where YouTube refuses the ones it blocks")
    func testStreamProbeRange() throws {
        let known = try #require(URL(string: "https://r1.googlevideo.com/videoplayback?itag=140&clen=3030395"))
        #expect(StreamResolver.farProbeRange(for: known) == "bytes=3030139-3030394")
        let tiny = try #require(URL(string: "https://r1.googlevideo.com/videoplayback?clen=100"))
        #expect(StreamResolver.farProbeRange(for: tiny) == "bytes=0-99")
        let unknown = try #require(URL(string: "https://r1.googlevideo.com/videoplayback?itag=140"))
        #expect(StreamResolver.farProbeRange(for: unknown) == "bytes=1048576-1048831")
    }

    // MARK: - Crossfade, Lyrics, Discord & Scrobble

    @Test("EqualPowerCrossfade preserves unity power and clamps loudness gain")
    func testEqualPowerCrossfade() {
        for progress in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let gains = EqualPowerCrossfade.gains(progress: progress)
            let power = gains.outgoing * gains.outgoing + gains.incoming * gains.incoming
            #expect(abs(power - 1.0) < 0.001)
        }
        let start = EqualPowerCrossfade.gains(progress: -0.5)
        #expect(start.outgoing == 1.0 && start.incoming == 0.0)
        let end = EqualPowerCrossfade.gains(progress: 1.5)
        #expect(abs(end.outgoing) < 0.0001 && abs(end.incoming - 1.0) < 0.0001)

        #expect(EqualPowerCrossfade.loudnessGain(loudnessDb: 6.0, enabled: false) == 1.0)
        #expect(EqualPowerCrossfade.loudnessGain(loudnessDb: nil, enabled: true) == 1.0)
        #expect(EqualPowerCrossfade.loudnessGain(loudnessDb: 40.0, enabled: true) == 0.25)
        #expect(EqualPowerCrossfade.loudnessGain(loudnessDb: -20.0, enabled: true) == 1.15)
    }

    @Test("TTMLParser preserves intra-word syllables, duet alignment, and background vocals")
    func testTTMLParser() {
        let ttml = """
        <tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata">
          <body><div>
            <p begin="1.000" end="3.000" ttm:agent="v1">
              <span begin="1.000" end="1.400">E</span><span begin="1.400" end="1.900">nough</span> <span begin="2.000" end="2.800">now</span>
              <span ttm:role="x-bg">(oh yeah)</span>
              <span ttm:role="x-translation">ignored</span>
            </p>
            <p begin="9.000" end="11.000" ttm:agent="v2">
              <span begin="9.000" end="10.000">Answer</span>
            </p>
          </div></body>
        </tt>
        """
        let lines = TTMLParser.parse(ttml)
        #expect(lines.count == 3) // line 1, instrumental gap (>=5s), line 2
        #expect(lines[0].text == "Enough now")
        #expect(lines[0].syllables.count == 3)
        #expect(lines[0].syllables[0].trailingSpace == false)
        #expect(lines[0].syllables[1].trailingSpace == true)
        #expect(lines[0].syllables[0].progress(atMs: 1200) == 0.5)
        #expect(lines[0].backgroundText == "(oh yeah)")
        #expect(lines[0].alignment == .leading)
        #expect(lines[1].alignment == .instrumental)
        #expect(lines[2].alignment == .trailing)
    }

    @Test("LRCParser parses enhanced word-synced and standard LRC")
    func testLRCParser() {
        let lrc = """
        [ti:Sample]
        [00:10.50] <00:10.50>Hello <00:11.00>world
        [00:15.00] Second line
        """
        let lines = LRCParser.parse(lrc)
        #expect(lines.count == 2)
        #expect(lines[0].startMs == 10500)
        #expect(lines[0].syllables.count == 2)
        #expect(lines[0].syllables[0].text == "Hello")
        #expect(lines[0].syllables[1].text == "world")
        #expect(lines[1].text == "Second line")
        #expect(lines[1].startMs == 15000)
    }

    @Test("DiscordIPCClient encodes little-endian header + payload")
    func testDiscordIPCFraming() {
        let payload = "{\"v\":1}"
        let frame = DiscordIPCClient.encodeFrame(opcode: 0, payload: payload)
        let header = DiscordIPCClient.decodeFrameHeader(frame)
        #expect(header?.opcode == 0)
        #expect(header?.length == UInt32(payload.utf8.count))
    }

    @Test("DiscordAppConfig validates snowflakes and resolves override before bundled default")
    func testDiscordAppConfig() {
        #expect(DiscordAppConfig.isValidSnowflake("12345678901234567"))
        #expect(DiscordAppConfig.isValidSnowflake(" 12345678901234567890\n"))
        #expect(!DiscordAppConfig.isValidSnowflake("1234567890123456"))
        #expect(!DiscordAppConfig.isValidSnowflake("123456789012345678901"))
        #expect(!DiscordAppConfig.isValidSnowflake("1234567890123456a"))
        #expect(!DiscordAppConfig.isValidSnowflake(""))

        let bundled = "111111111111111111"
        let override = "222222222222222222"
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: override, bundledDefault: bundled) == override)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: " \(override) ", bundledDefault: bundled) == override)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: "", bundledDefault: bundled) == bundled)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: "invalid", bundledDefault: bundled) == bundled)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: nil, bundledDefault: bundled) == bundled)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: "", bundledDefault: "") == nil)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: "bad", bundledDefault: "also-bad") == nil)
        #expect(DiscordAppConfig.hasBundledDefault)
        #expect(DiscordAppConfig.resolvedApplicationId(userOverride: nil) == "1586328925989244982")
    }

    @Test("DiscordIPCClient builds rich presence activity for playing and paused tracks")
    func testDiscordActivityDictionary() {
        let track = Track(
            id: "abc123",
            title: "Creep",
            artists: [ArtistRef(name: "Radiohead")],
            album: AlbumRef(name: "Pablo Honey"),
            durationSeconds: 238,
            artworkURL: URL(string: "https://example.com/cover.jpg")
        )

        let playing = DiscordIPCClient.buildActivityDictionary(
            track: track,
            isPlaying: true,
            startMs: 1_000,
            endMs: 239_000,
            statusDisplay: .songTitle
        )
        #expect(playing["type"] as? Int == 2)
        #expect(playing["status_display_type"] as? Int == DiscordStatusDisplay.songTitle.rawValue)
        #expect(playing["details"] as? String == "Creep")
        #expect(playing["details_url"] as? String == "https://music.youtube.com/watch?v=abc123")
        #expect(playing["state"] as? String == "by Radiohead")
        #expect(playing["timestamps"] != nil)

        let playingAssets = playing["assets"] as? [String: Any]
        #expect(playingAssets?["small_image"] as? String == DiscordAppConfig.appIconURL)
        #expect(playingAssets?["small_text"] as? String == "KresMusic")
        #expect(playingAssets?["large_text"] as? String == "Pablo Honey")
        #expect(playingAssets?["large_url"] as? String == "https://music.youtube.com/watch?v=abc123")

        let buttons = playing["buttons"] as? [[String: String]]
        #expect(buttons?.count == 2)
        #expect(buttons?.first?["label"] == "Listen on YouTube Music")
        #expect(buttons?.last?["label"] == "Get KresMusic")
        #expect(buttons?.last?["url"] == DiscordAppConfig.downloadURL)

        let sameAlbum = Track(
            id: "xyz789",
            title: "Creep",
            artists: [ArtistRef(name: "Radiohead")],
            album: AlbumRef(name: "creep"),
            durationSeconds: 238
        )
        let sameAlbumActivity = DiscordIPCClient.buildActivityDictionary(
            track: sameAlbum,
            isPlaying: false,
            startMs: 1_000,
            endMs: nil,
            statusDisplay: .artist
        )
        #expect(sameAlbumActivity["timestamps"] == nil)
        #expect(sameAlbumActivity["state"] as? String == "Paused · Radiohead")
        let pausedAssets = sameAlbumActivity["assets"] as? [String: Any]
        #expect(pausedAssets?["large_text"] == nil)
        #expect(pausedAssets?["small_text"] as? String == "Paused on KresMusic")
    }

    @Test("SilenceSkipper speeds through sustained silence and resets on audio")
    func testSilenceSkipper() {
        var skipper = SilenceSkipper(thresholdDb: -40, minSilenceSeconds: 0.4, skipSpeedMultiplier: 2.5)
        let silence = [Float](repeating: 0.0, count: 12_000) // 0.25 s at 48 kHz
        let tone = [Float](repeating: 0.25, count: 12_000)

        let first = silence.withUnsafeBufferPointer { skipper.analyze(samples: $0, sampleRate: 48_000) }
        #expect(first == .normal)

        let second = silence.withUnsafeBufferPointer { skipper.analyze(samples: $0, sampleRate: 48_000) }
        #expect(second == .skip(speedMultiplier: 2.5))

        let afterTone = tone.withUnsafeBufferPointer { skipper.analyze(samples: $0, sampleRate: 48_000) }
        #expect(afterTone == .normal)

        let afterReset = silence.withUnsafeBufferPointer { skipper.analyze(samples: $0, sampleRate: 48_000) }
        #expect(afterReset == .normal)
    }

    @Test("ScrobbleService threshold & Last.fm MD5 signature")
    func testScrobbleHelpers() {
        #expect(ScrobbleService.scrobbleThresholdSeconds(forDuration: 20) == nil)
        #expect(ScrobbleService.scrobbleThresholdSeconds(forDuration: 29) == nil)
        #expect(ScrobbleService.scrobbleThresholdSeconds(forDuration: 30) == 15.0)
        #expect(ScrobbleService.scrobbleThresholdSeconds(forDuration: 200) == 100)
        #expect(ScrobbleService.scrobbleThresholdSeconds(forDuration: 600) == 240)
        let sig = ScrobbleService.lastFmSignature(params: ["a": "1", "b": "2", "format": "json"], secret: "sec")
        #expect(sig.count == 32)
    }

    // MARK: - Audio DSP & Remote Control Server

    @Test("AudioDSPSettings computes intelliGainComp headroom attenuation and active state")
    func testAudioDSPSettingsAndHeadroom() {
        var settings = AudioDSPSettings()
        #expect(settings.isAnyProcessingActive == false)
        #expect(settings.computedHeadroomAttenuationDb() == 0.0)
        #expect(AudioDSPProcessor.buildBiquadCoefficients(settings: settings, sampleRate: 48_000).isEmpty)

        settings.isEQEnabled = true
        settings.preset = .bassBoost
        settings.bandGains = EQPreset.bassBoost.defaultGains
        #expect(settings.isAnyProcessingActive == true)
        let bassAtten = settings.computedHeadroomAttenuationDb(sampleRate: 48_000)
        #expect(bassAtten < -3.0 && bassAtten >= -18.0)

        let coeffs = AudioDSPProcessor.buildBiquadCoefficients(settings: settings, sampleRate: 48_000)
        #expect(coeffs.count >= 8)

        settings.vibrantBass = 6.0
        let vibrantAtten = settings.computedHeadroomAttenuationDb(sampleRate: 48_000)
        #expect(vibrantAtten < bassAtten)

        settings.autoHeadroomComp = false
        #expect(settings.computedHeadroomAttenuationDb() == 0.0)

        var spatialOnly = AudioDSPSettings()
        spatialOnly.isSpatialEnabled = true
        spatialOnly.spatialPreset = .concertHall
        #expect(spatialOnly.isAnyProcessingActive == true)
        #expect(spatialOnly.computedHeadroomAttenuationDb() < 0.0)
    }

    @Test("RemoteControlServer generates valid 6-digit pairing tokens")
    func testRemoteControlPairingToken() {
        for _ in 0..<20 {
            let token = RemoteControlServer.generateToken()
            let allDigits = token.allSatisfy(\.isNumber)
            #expect(token.count == 6)
            #expect(allDigits)
        }
    }

    @Test("Track precomputes display/artwork URLs across Codable round-trip and LyricLine pre-groups words")
    func testPrecomputedTrackAndLyricWordGroups() throws {
        let track = Track(
            id: "vid_123",
            title: "Nude",
            artists: [ArtistRef(name: "Radiohead"), ArtistRef(name: "")],
            artworkURL: URL(string: "https://lh3.googleusercontent.com/abc=w60-h60-l90-rj")
        )
        #expect(track.artistDisplay == "Radiohead")
        #expect(track.mediumArtworkURL?.absoluteString.contains("=w300-h300") == true)
        #expect(track.cardArtworkURL?.absoluteString.contains("=w512-h512") == true)
        #expect(track.highResArtworkURL?.absoluteString.contains("=w1200-h1200") == true)

        let encoded = try JSONEncoder().encode(track)
        let decoded = try JSONDecoder().decode(Track.self, from: encoded)
        #expect(decoded == track)
        #expect(decoded.artistDisplay == "Radiohead")
        #expect(decoded.cardArtworkURL == track.cardArtworkURL)

        let syllables = [
            LyricSyllable(id: 0, text: "Hel", startMs: 0, endMs: 200, trailingSpace: false),
            LyricSyllable(id: 1, text: "lo", startMs: 200, endMs: 400, trailingSpace: true),
            LyricSyllable(id: 2, text: "world", startMs: 450, endMs: 800, trailingSpace: false)
        ]
        let line = LyricLine(id: 0, startMs: 0, endMs: 800, text: "Hello world", syllables: syllables)
        #expect(line.wordGroups.count == 2)
        #expect(line.wordGroups[0].map(\.text) == ["Hel", "lo"])
        #expect(line.wordGroups[1].map(\.text) == ["world"])
    }
}

// MARK: - Local Loopback HTTP Stub for RangeProxyServer Verification

private final class LocalRangeStubServer: @unchecked Sendable {
    private(set) var port: UInt16 = 0
    private let payload: Data
    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.rush.tests.rangestub")
    private let lock = NSLock()
    private var rangeStarts: [Int] = []

    init(payload: Data) throws {
        self.payload = payload
        let params = NWParameters.tcp
        let listener = try NWListener(using: params, on: .any)
        self.listener = listener

        final class StartBox: @unchecked Sendable {
            var port: UInt16 = 0
            var error: Error?
            var signalled = false
        }
        let box = StartBox()
        let sem = DispatchSemaphore(value: 0)

        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                guard !box.signalled else { return }
                box.signalled = true
                box.port = listener.port?.rawValue ?? 0
                sem.signal()
            case .failed(let error):
                guard !box.signalled else { return }
                box.signalled = true
                box.error = error
                sem.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] conn in
            self?.handle(conn)
        }
        listener.start(queue: queue)
        sem.wait()

        if let startError = box.error {
            throw startError
        }
        self.port = box.port
    }

    func stop() {
        listener.cancel()
    }

    func recordedRangeStarts() -> [Int] {
        lock.lock()
        defer { lock.unlock() }
        return rangeStarts
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        receiveLoop(conn, buffer: Data())
    }

    private func receiveLoop(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else {
                conn.cancel()
                return
            }
            var next = buffer
            if let data { next.append(data) }
            if let endRange = next.range(of: Data("\r\n\r\n".utf8)) {
                let headerText = String(data: next[..<endRange.lowerBound], encoding: .utf8) ?? ""
                let leftover = Data(next[endRange.upperBound...])
                self.respond(to: headerText, leftover: leftover, on: conn)
                return
            }
            if isComplete || error != nil {
                conn.cancel()
                return
            }
            self.receiveLoop(conn, buffer: next)
        }
    }

    private func respond(to headerText: String, leftover: Data, on conn: NWConnection) {
        let lines = headerText.components(separatedBy: "\r\n")
        var start = 0
        var end = payload.count - 1
        for line in lines.dropFirst() where line.lowercased().hasPrefix("range:") {
            let spec = line.dropFirst("range:".count)
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "bytes=", with: "")
            let parts = spec.split(separator: "-", omittingEmptySubsequences: false)
            if let s = parts.first.flatMap({ Int($0) }) { start = max(0, s) }
            if parts.count > 1, let e = Int(parts[1]) { end = min(payload.count - 1, e) }
        }

        lock.lock()
        rangeStarts.append(start)
        lock.unlock()

        let slice = Data(payload[start...end])
        let headers = [
            "HTTP/1.1 206 Partial Content",
            "Content-Type: audio/mp4",
            "Content-Range: bytes \(start)-\(end)/\(payload.count)",
            "Content-Length: \(slice.count)",
            "Connection: keep-alive",
            "",
            ""
        ].joined(separator: "\r\n")

        var packet = Data(headers.utf8)
        packet.append(slice)
        conn.send(content: packet, completion: .contentProcessed { [weak self] err in
            if err == nil {
                self?.receiveLoop(conn, buffer: leftover)
            } else {
                conn.cancel()
            }
        })
    }
}

/// Records what a client sends to a "proxy", then hangs up.
private final class RefusingProxy: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var chunks: [Data] = []

    var received: [Data] { lock.withLock { chunks } }

    init() throws {
        listener = try NWListener(using: .tcp)
    }

    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [weak self] connection in
            guard let owner = self else { return }
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { data, _, _, _ in
                if let data { owner.record(data) }
                connection.cancel()
            }
        }
        listener.start(queue: .global())
        for _ in 0..<200 {
            if let port = listener.port?.rawValue, port != 0 { return port }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw CancellationError()
    }

    func stop() { listener.cancel() }

    private func record(_ data: Data) {
        lock.withLock { chunks.append(data) }
    }
}
