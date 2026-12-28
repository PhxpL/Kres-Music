import CryptoKit
import Foundation
import Testing
@testable import RushCore

@Suite("YouTubeProtocol pure signing and account parsing helpers")
struct YouTubeProtocolTests {
    @Test("signingSecret respects cookie priority and ignores empty values")
    func signingSecretPriority() {
        let all = "FOO=bar; __Secure-1PAPISID=one; __Secure-3PAPISID=three; SAPISID=primary"
        #expect(YouTubeAuthManager.signingSecret(from: all) == "primary")

        let fallback3P = "SAPISID=; __Secure-1PAPISID=one; __Secure-3PAPISID=three"
        #expect(YouTubeAuthManager.signingSecret(from: fallback3P) == "three")

        let fallback1P = "Cookie: __Secure-1PAPISID=one\r\nSID=abc"
        #expect(YouTubeAuthManager.signingSecret(from: fallback1P) == "one")

        #expect(YouTubeAuthManager.signingSecret(from: "SID=abc; HSID=def") == nil)
        #expect(YouTubeAuthManager.signingSecret(from: "") == nil)
        #expect(YouTubeAuthManager.signingSecret(from: "SAPISID=   ") == nil)
    }

    @Test("sapisidHash computes deterministic SHA1 SAPISIDHASH token")
    func sapisidHashFormatAndValue() {
        let secret = "test-secret"
        let origin = "https://music.youtube.com"
        let timestamp = 1_700_000_000
        let expectedDigest = Insecure.SHA1.hash(data: Data("\(timestamp) \(secret) \(origin)".utf8))
            .map { String(format: "%02x", $0) }
            .joined()

        let hash = YouTubeAuthManager.sapisidHash(secret: secret, origin: origin, timestamp: timestamp)
        #expect(hash == "SAPISIDHASH \(timestamp)_\(expectedDigest)")

        let otherOrigin = YouTubeAuthManager.sapisidHash(
            secret: secret,
            origin: "https://www.youtube.com",
            timestamp: timestamp
        )
        #expect(otherOrigin != hash)

        let otherSecret = YouTubeAuthManager.sapisidHash(secret: "other", origin: origin, timestamp: timestamp)
        #expect(otherSecret != hash)

        let otherTimestamp = YouTubeAuthManager.sapisidHash(secret: secret, origin: origin, timestamp: timestamp + 1)
        #expect(otherTimestamp != hash)
    }

    @Test("authHeaders includes signing headers and optional pageId")
    func authHeaders() {
        let unsigned = YouTubeSession(cookie: "SID=abc; HSID=def", authUser: "1")
        #expect(YouTubeAuthManager.authHeaders(for: unsigned).isEmpty)

        let personal = YouTubeSession(cookie: "SAPISID=sec123; SID=abc", authUser: "", pageId: "   ")
        let personalHeaders = YouTubeAuthManager.authHeaders(for: personal)
        #expect(personalHeaders["Cookie"] == personal.cookie)
        #expect(personalHeaders["Authorization"]?.hasPrefix("SAPISIDHASH ") == true)
        #expect(personalHeaders["X-Goog-AuthUser"] == "0")
        #expect(personalHeaders["X-Origin"] == YouTubeAuthManager.musicOrigin)
        #expect(personalHeaders["X-Goog-PageId"] == nil)

        let brand = YouTubeSession(
            cookie: "__Secure-3PAPISID=sec456",
            authUser: "2",
            pageId: "10987654321"
        )
        let brandHeaders = YouTubeAuthManager.authHeaders(for: brand, origin: YouTubeAuthManager.youtubeOrigin)
        #expect(brandHeaders["Cookie"] == brand.cookie)
        #expect(brandHeaders["Authorization"]?.hasPrefix("SAPISIDHASH ") == true)
        #expect(brandHeaders["X-Goog-AuthUser"] == "2")
        #expect(brandHeaders["X-Origin"] == YouTubeAuthManager.youtubeOrigin)
        #expect(brandHeaders["X-Goog-PageId"] == "10987654321")
    }

    @Test("normalizeDataSyncId extracts canonical segment", arguments: [
        (nil as String?, nil as String?),
        ("", nil),
        ("   \n ", nil),
        ("  12345  ", "12345"),
        ("first||second", "second"),
        ("  first  ||  second  ", "second"),
        ("first||   ", "first"),
        ("  ||second", "second"),
        ("a||b||c", "b")
    ])
    func normalizeDataSyncId(raw: String?, expected: String?) {
        #expect(YouTubeAuthManager.normalizeDataSyncId(raw) == expected)
    }

    @Test("parseAccountMenu extracts account header and widest normalized avatar URL")
    func parseAccountMenuHeader() {
        let json: [String: Any] = [
            "actions": [
                [
                    "openPopupAction": [
                        "popup": [
                            "multiPageMenuRenderer": [
                                "header": [
                                    "activeAccountHeaderRenderer": [
                                        "accountName": ["simpleText": "Jane Doe"],
                                        "email": ["runs": [["text": "jane"], ["text": "@example.com"]]],
                                        "accountPhoto": [
                                            "thumbnails": [
                                                ["url": "//img.example/small.png", "width": 32],
                                                ["url": "//img.example/large.png", "width": 176],
                                                ["url": "https://img.example/medium.png", "width": 88]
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
        #expect(menu.account?.name == "Jane Doe")
        #expect(menu.account?.email == "jane@example.com")
        #expect(menu.account?.handle == "jane@example.com")
        #expect(menu.account?.avatarURL == URL(string: "https://img.example/large.png"))
        #expect(menu.channels.isEmpty)
    }

    @Test("parseAccountChannels parses personal and brand channels, deduplicates, and skips invalid items")
    func parseAccountChannels() {
        let personalItem: [String: Any] = [
            "accountItem": [
                "accountName": ["simpleText": "Personal"],
                "channelHandle": ["simpleText": "@personal"],
                "isSelected": "true",
                "serviceEndpoint": ["datasyncIdToken": ["datasyncIdToken": "old||sync-1"]]
            ]
        ]
        let brandItem: [String: Any] = [
            "accountItem": [
                "accountName": ["runs": [["text": "Band "], ["text": "Channel"]]],
                "accountByline": ["simpleText": "10K subscribers"],
                "isSelected": false,
                "pageId": "page-42",
                "accountPhoto": ["thumbnails": [["url": "https://img.example/band.png", "width": 64]]]
            ]
        ]
        let duplicateBrand = brandItem
        let missingName: [String: Any] = ["accountItem": ["pageId": "page-99"]]
        let missingIds: [String: Any] = ["accountItem": ["accountName": ["simpleText": "Ghost"]]]

        let json: [String: Any] = [
            "contents": [personalItem, brandItem, duplicateBrand, missingName, missingIds]
        ]

        let channels = YouTubeAuthManager.parseAccountChannels(json, defaultAuthUser: "3")
        #expect(channels.count == 2)

        #expect(channels[0].name == "Personal")
        #expect(channels[0].handle == "@personal")
        #expect(channels[0].pageId == nil)
        #expect(channels[0].dataSyncId == "sync-1")
        #expect(channels[0].authUser == "3")
        #expect(!channels[0].isBrandAccount)
        #expect(channels[0].isSelected)

        #expect(channels[1].name == "Band Channel")
        #expect(channels[1].handle == "10K subscribers")
        #expect(channels[1].pageId == "page-42")
        #expect(channels[1].avatarURL == URL(string: "https://img.example/band.png"))
        #expect(channels[1].authUser == "3")
        #expect(channels[1].isBrandAccount)
        #expect(!channels[1].isSelected)

        #expect(YouTubeAuthManager.parseAccountChannels([:]).isEmpty)
    }
}
