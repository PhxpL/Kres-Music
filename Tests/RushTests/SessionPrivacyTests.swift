import Foundation
import Network
import Testing
@testable import RushCore

/// A one-purpose web server that sets a cookie on every reply and remembers what it was sent.
private final class CookieServer: @unchecked Sendable {
    private let listener: NWListener
    private let lock = NSLock()
    private var heads: [String] = []
    var requests: [String] { lock.withLock { heads } }

    init() async throws {
        listener = try NWListener(using: .tcp)
        listener.newConnectionHandler = { [weak self] connection in
            guard let server = self else { return }
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                server.lock.withLock { server.heads.append(String(decoding: data ?? Data(), as: UTF8.self)) }
                let reply = "HTTP/1.1 200 OK\r\nSet-Cookie: probe=1; Path=/\r\nCache-Control: max-age=600\r\n"
                    + "Content-Length: 2\r\nConnection: close\r\n\r\nok"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        await withCheckedContinuation { continuation in
            listener.stateUpdateHandler = { [listener] state in
                if case .ready = state {
                    listener.stateUpdateHandler = nil
                    continuation.resume()
                }
            }
            listener.start(queue: .global())
        }
    }

    func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/\(path)")! }
    deinit { listener.cancel() }
}

@Suite("Session privacy")
struct SessionPrivacyTests {
    @Test("Requests neither keep cookies nor store replies, but still send the cookie they are given")
    func testNothingKept() async throws {
        let server = try await CookieServer()
        let session = ProxiedSession(network: AppNetwork())
        _ = try await session.data(from: server.url("first"))
        _ = try await session.data(from: server.url("second"))
        var signed = URLRequest(url: server.url("third"))
        signed.setValue("SAPISID=abc", forHTTPHeaderField: "Cookie")
        _ = try await session.data(for: signed)

        try #require(server.requests.count == 3)
        #expect(!server.requests[1].contains("probe=1"))
        #expect(server.requests[2].contains("Cookie: SAPISID=abc\r\n"))
        #expect(URLCache.shared.cachedResponse(for: URLRequest(url: server.url("first"))) == nil)
    }

    @Test("Purging removes saved cookies, cached requests and the earlier app name's copies")
    func testPurge() throws {
        let fm = FileManager.default
        let library = fm.temporaryDirectory.appendingPathComponent("privacy-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: library) }
        let doomed = [
            "Caches/app.id/Cache.db", "Caches/app.id/Cache.db-wal", "Caches/app.id/Cache.db-shm",
            "Caches/app.id/fsCachedData/blob", "HTTPStorages/app.id.binarycookies",
            "HTTPStorages/com.rush.player.binarycookies", "HTTPStorages/com.rush.player/httpstorages.sqlite",
            "Caches/com.rush.player/Cache.db"
        ]
        let kept = ["Caches/app.id/other", "Caches/com.rush.artwork-urlcache/Cache.db"]
        for path in doomed + kept {
            let url = library.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }

        SessionPrivacy.purgeSavedCopies(library: library, bundleID: "app.id")

        let exists = { fm.fileExists(atPath: library.appendingPathComponent($0).path) }
        #expect(doomed.filter(exists) == [])
        #expect(kept.filter(exists) == kept)
    }

    @Test("Purging removes the current bundle's macOS 12+ HTTPStorages sqlite directory")
    func testPurgeRemovesCurrentBundleHTTPStoragesDirectory() throws {
        let fm = FileManager.default
        let library = fm.temporaryDirectory.appendingPathComponent("privacy-httpstorages-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: library) }
        let doomed = [
            "HTTPStorages/app.id/httpstorages.sqlite",
            "HTTPStorages/app.id/httpstorages.sqlite-wal",
            "HTTPStorages/app.id/httpstorages.sqlite-shm"
        ]
        let kept = ["HTTPStorages/other.app/httpstorages.sqlite"]
        for path in doomed + kept {
            let url = library.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }

        SessionPrivacy.purgeSavedCopies(library: library, bundleID: "app.id")

        let exists = { fm.fileExists(atPath: library.appendingPathComponent($0).path) }
        #expect(doomed.filter(exists) == [])
        #expect(!exists("HTTPStorages/app.id"))
        #expect(kept.filter(exists) == kept)
    }
}

@Suite("Sign-out removes the sign-in", .serialized)
struct SignOutTests {
    private var credentialFiles: [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: KeychainStore.directoryURL.path)) ?? []
        return names.filter { $0.hasPrefix("youtube") }
    }

    @Test("Tests stay away from the sign-in of the person running them")
    func testsHaveTheirOwnFolder() {
        #expect(!KeychainStore.directoryURL.path.contains("/Application Support/KresMusic/"))
    }

    @Test("The app finds its own folder wherever it is installed, and nothing else does")
    func appFolder() {
        let name = { AppFolder.name(bundleURL: URL(fileURLWithPath: $0)) }
        #expect(name("/Applications/KresMusic.app") == "KresMusic")
        #expect(name("/var/containers/Bundle/Application/1/KresMusic.app") == "KresMusic")
        #expect(name("/Applications/Xcode.app/Contents/Developer/usr/bin") == "KresMusic Tests")
        #expect(name("/Applications/Xcode.app/Contents/Developer/usr/libexec/swift/pm") == "KresMusic Tests")
    }

    @Test("Signing out deletes every saved sign-in file and leaves the app signed out")
    func testSignOutDeletesEverything() async throws {
        try #require(!KeychainStore.directoryURL.path.contains("/Application Support/KresMusic/"))
        let manager = YouTubeAuthManager.shared
        await manager.signOutAll()
        await manager.saveSession(YouTubeSession(cookie: "SID=fake; SAPISID=fake1234567890"))
        try #require(await manager.isSignedIn)
        try #require(!credentialFiles.isEmpty)

        await manager.signOut()

        #expect(await manager.isSignedIn == false)
        #expect(credentialFiles.isEmpty)
    }
}
