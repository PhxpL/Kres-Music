import Foundation
import Testing
@testable import RushCore

@Suite("Remote control and TV security")
struct RemoteSecurityTests {
    @Test("isTrustedRequest fails when Host header is missing or blank")
    func missingHostRejected() {
        #expect(!RemoteControlServer.isTrustedRequest(host: nil, origin: nil))
        #expect(!RemoteControlServer.isTrustedRequest(host: "", origin: nil))
        #expect(!RemoteControlServer.isTrustedRequest(host: "   ", origin: nil))
        #expect(!RemoteControlServer.isTrustedRequest(host: nil, origin: "http://127.0.0.1:26369"))
    }

    @Test("isTrustedRequest accepts valid local hosts and matching origins")
    func validHostsAccepted() {
        #expect(RemoteControlServer.isTrustedRequest(host: "127.0.0.1:26369", origin: nil))
        #expect(RemoteControlServer.isTrustedRequest(host: "127.0.0.1:26369", origin: "http://127.0.0.1:26369"))
        #expect(RemoteControlServer.isTrustedRequest(host: "localhost:26369", origin: "http://localhost:26369"))
        #expect(RemoteControlServer.isTrustedRequest(host: "[::1]:26369", origin: "http://[::1]:26369"))
        #expect(!RemoteControlServer.isTrustedRequest(host: "192.168.1.5:26369", origin: "https://evil.example"))
        #expect(!RemoteControlServer.isTrustedRequest(host: "evil.example:26369", origin: nil))
    }

    @Test("TV auth allows loopback unconditionally and requires exact token remotely")
    func tvTokenAuth() {
        let token = RemoteControlServer.generateTVToken()
        #expect(token.count >= 16)

        // Loopback allowed without token
        #expect(RemoteControlServer.isAuthorizedTVToken(nil, expected: token, isLoopback: true))
        #expect(RemoteControlServer.isAuthorizedTVToken("wrong", expected: token, isLoopback: true))

        // Remote LAN requires exact non-empty token
        #expect(RemoteControlServer.isAuthorizedTVToken(token, expected: token, isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken(nil, expected: token, isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken("", expected: token, isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken(token, expected: "", isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken(token, expected: nil, isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken(token + "x", expected: token, isLoopback: false))
        #expect(!RemoteControlServer.isAuthorizedTVToken(String(token.dropLast()), expected: token, isLoopback: false))
    }

    @Test("Content-Security-Policy header locks down remote pages")
    func cspHeader() {
        let csp = RemoteControlServer.contentSecurityPolicy
        #expect(csp.contains("default-src 'self'"))
        #expect(csp.contains("base-uri 'none'"))
        #expect(csp.contains("frame-ancestors 'none'"))
        #expect(csp.contains("object-src 'none'"))
        #expect(csp.contains("connect-src 'self' ws: wss:"))
    }

    @Test("WebSocket rate limiter caps messages per second")
    func wsRateLimiter() {
        var limiter = RemoteControlServer.WebSocketRateLimiter()
        let start = Date(timeIntervalSince1970: 1_000)
        for i in 0..<RemoteControlServer.WebSocketRateLimiter.maxMessagesPerSecond {
            let allowed = limiter.allow(at: start.addingTimeInterval(Double(i) * 0.01))
            #expect(allowed)
        }
        let blocked = limiter.allow(at: start.addingTimeInterval(0.5))
        #expect(!blocked)
        let resetAllowed = limiter.allow(at: start.addingTimeInterval(1.01))
        #expect(resetAllowed)
    }
}
