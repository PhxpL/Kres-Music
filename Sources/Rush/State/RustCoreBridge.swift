import Foundation
import KresCoreBindings
import Observation
import RushCore

/// Bridges macOS Keychain (`KeychainStore`) to the platform-agnostic Rust `SecretStore` trait.
final class KeychainSecretStore: FfiSecretStore, @unchecked Sendable {
    private let prefix = "kres.rust."

    func getSecret(key: String) -> String? {
        KeychainStore.loadString(forAccount: prefix + key)
    }

    func setSecret(key: String, value: String) -> Bool {
        KeychainStore.saveData(Data(value.utf8), forAccount: prefix + key)
    }

    func deleteSecret(key: String) -> Bool {
        KeychainStore.delete(forAccount: prefix + key)
        return true
    }
}

/// Observable facade around the Rust `KresCoreHandle` (SQLite WAL + fail-closed HTTP/SOCKS5 proxy).
@MainActor
@Observable
final class RustCoreBridge {
    static let shared = RustCoreBridge()

    private let handle: KresCoreHandle?
    var coreStatus: String = "Unavailable"
    var proxyProtocol: FfiProxyProtocol = .off
    var proxyHost: String = ""
    var proxyPort: String = ""
    var proxyUsername: String = ""
    var proxyHasPassword: Bool = false
    var proxyTestStatus: String = ""
    var proxyTestOK: Bool? = nil
    var isTestingProxy: Bool = false

    private init() {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dbURL = appSupport
            .appendingPathComponent("KresMusic", isDirectory: true)
            .appendingPathComponent("kres.db")

        do {
            let core = try KresCoreHandle.open(
                dbPath: dbURL.path,
                secretStore: KeychainSecretStore()
            )
            self.handle = core
            self.coreStatus = (try? core.ping()) ?? "Connected"
            if let cfg = try? core.getProxyConfig() {
                applyLoaded(cfg)
            }
        } catch {
            self.handle = nil
            self.coreStatus = "Rust core init failed: \(error.localizedDescription)"
        }
    }

    private func applyLoaded(_ cfg: FfiProxyConfig) {
        proxyProtocol = cfg.protocol
        proxyHost = cfg.host
        proxyPort = cfg.port > 0 ? String(cfg.port) : ""
        proxyUsername = cfg.username ?? ""
        proxyHasPassword = cfg.hasPassword
    }

    func refreshStatus() {
        guard let handle else { return }
        coreStatus = (try? handle.ping()) ?? coreStatus
    }

    func saveProxy(newPassword: String?, clearPassword: Bool = false) {
        guard let handle else { return }
        let parsedPort = UInt16(proxyPort.trimmingCharacters(in: .whitespaces)) ?? 0
        do {
            let saved = try handle.saveProxyConfig(
                protocol: proxyProtocol,
                host: proxyHost,
                port: parsedPort,
                username: proxyUsername.isEmpty ? nil : proxyUsername,
                newPassword: newPassword,
                clearPassword: clearPassword
            )
            applyLoaded(saved)
            proxyTestOK = true
            proxyTestStatus = "Saved proxy settings."
            refreshStatus()
        } catch {
            proxyTestOK = false
            proxyTestStatus = error.localizedDescription
        }
    }

    func testProxy(passwordOverride: String?) {
        guard let handle else { return }
        let proto = proxyProtocol
        let host = proxyHost
        let parsedPort = UInt16(proxyPort.trimmingCharacters(in: .whitespaces)) ?? 0
        let user = proxyUsername.isEmpty ? nil : proxyUsername
        let pw = (passwordOverride?.isEmpty == false) ? passwordOverride : nil

        isTestingProxy = true
        proxyTestStatus = "Testing connection…"
        proxyTestOK = nil

        Task.detached(priority: .userInitiated) {
            let result = handle.testProxyConnection(
                protocol: proto,
                host: host,
                port: parsedPort,
                username: user,
                passwordOverride: pw
            )
            await MainActor.run {
                self.isTestingProxy = false
                self.proxyTestOK = result.ok
                self.proxyTestStatus = result.message
            }
        }
    }

    func fetchLyrics(
        trackId: String,
        title: String,
        artist: String,
        album: String? = nil,
        durationSecs: UInt32? = nil
    ) async -> FfiLyricsDocument? {
        guard let handle else { return nil }
        return await Task.detached(priority: .userInitiated) {
            handle.fetchLyrics(
                trackId: trackId,
                title: title,
                artist: artist,
                album: album,
                durationSecs: durationSecs
            )
        }.value
    }

    func translateLyrics(
        document: FfiLyricsDocument,
        targetLang: String
    ) async throws -> FfiTranslatedLyrics? {
        guard let handle else { return nil }
        return try await Task.detached(priority: .userInitiated) {
            try handle.translateLyrics(document: document, targetLang: targetLang)
        }.value
    }

    func resolveCanvas(title: String, artist: String) async -> FfiCanvasAsset? {
        guard let handle else { return nil }
        return await Task.detached(priority: .utility) {
            handle.resolveCanvas(title: title, artist: artist)
        }.value
    }

    // MARK: - M2: Offline Downloads, Local Library & Replay Stats

    func listDownloads() -> [FfiDownloadRecord] {
        (try? handle?.listDownloads()) ?? []
    }

    func listDownloadsAsync() async -> [FfiDownloadRecord] {
        guard let handle else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.listDownloads()) ?? []
        }.value
    }

    func deleteDownload(trackId: String) {
        try? handle?.deleteDownload(trackId: trackId)
    }

    func deleteDownloadAsync(trackId: String) async {
        guard let handle else { return }
        await Task.detached(priority: .userInitiated) {
            _ = try? handle.deleteDownload(trackId: trackId)
        }.value
    }

    func scanLocalFolder(_ folderPath: String) throws -> UInt32 {
        guard let handle else { return 0 }
        return try handle.scanLocalFolder(folderPath: folderPath)
    }

    func scanLocalFolderAsync(_ folderPath: String) async throws -> UInt32 {
        guard let handle else { return 0 }
        return try await Task.detached(priority: .userInitiated) {
            try handle.scanLocalFolder(folderPath: folderPath)
        }.value
    }

    func listLocalTracks() -> [FfiLocalTrack] {
        (try? handle?.listLocalTracks()) ?? []
    }

    func listLocalTracksAsync() async -> [FfiLocalTrack] {
        guard let handle else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.listLocalTracks()) ?? []
        }.value
    }

    func recordPlay(
        trackId: String,
        source: String,
        title: String,
        artist: String?,
        album: String?,
        listenedMs: UInt64,
        completed: Bool,
        privateSession: Bool
    ) {
        _ = try? handle?.recordPlay(
            trackId: trackId,
            source: source,
            title: title,
            artist: artist,
            album: album,
            listenedMs: listenedMs,
            completed: completed,
            privateSession: privateSession
        )
    }

    func recordPlayAsync(
        trackId: String,
        source: String,
        title: String,
        artist: String?,
        album: String?,
        listenedMs: UInt64,
        completed: Bool,
        privateSession: Bool
    ) async {
        guard let handle else { return }
        await Task.detached(priority: .utility) {
            _ = try? handle.recordPlay(
                trackId: trackId,
                source: source,
                title: title,
                artist: artist,
                album: album,
                listenedMs: listenedMs,
                completed: completed,
                privateSession: privateSession
            )
        }.value
    }

    func computeReplay(days: UInt32 = 30, limit: UInt32 = 20) -> FfiReplaySummary? {
        try? handle?.computeReplay(days: days, limit: limit)
    }

    func computeReplayAsync(days: UInt32 = 30, limit: UInt32 = 20) async -> FfiReplaySummary? {
        guard let handle else { return nil }
        return await Task.detached(priority: .userInitiated) {
            try? handle.computeReplay(days: days, limit: limit)
        }.value
    }

    // MARK: - M3: Proxy-Aware InnerTube Search

    func searchSongs(query: String, limit: UInt32 = 25) async throws -> [FfiInnerTubeTrack] {
        guard let handle else { return [] }
        return try await Task.detached(priority: .userInitiated) {
            try handle.searchSongs(query: query, limit: limit)
        }.value
    }

    // MARK: - M4: Sleep Timer

    func setSleepTimer(_ mode: FfiSleepTimerMode) {
        handle?.setSleepTimer(mode: mode)
    }

    func setSleepTimerSelection(_ selection: Int) {
        switch selection {
        case -1:
            handle?.setSleepTimer(mode: .endOfTrack)
        case 1...:
            handle?.setSleepTimer(mode: .seconds(secs: UInt64(selection * 60)))
        default:
            handle?.setSleepTimer(mode: .off)
        }
    }

    func tickSleepTimer(elapsedMs: UInt64) -> FfiSleepTimerTick? {
        handle?.tickSleepTimer(elapsedMs: elapsedMs)
    }

    func tickSleepTimerValues(elapsedMs: UInt64) -> (gain: Float, shouldPause: Bool, remainingSecs: UInt64)? {
        guard let tick = handle?.tickSleepTimer(elapsedMs: elapsedMs) else { return nil }
        return (tick.gain, tick.shouldPause, tick.remainingSecs)
    }

    func sleepTimerOnTrackEnded() -> Bool {
        handle?.sleepTimerOnTrackEnded() ?? false
    }

    // MARK: - M5: ListenBrainz Scrobbling

    func submitListenBrainz(
        token: String,
        artist: String,
        title: String,
        album: String?,
        listenedAtUnix: Int64
    ) async throws {
        guard let handle else { return }
        try await Task.detached(priority: .utility) {
            try handle.submitListenbrainz(
                userToken: token,
                artist: artist,
                title: title,
                album: album,
                listenedAtUnix: listenedAtUnix
            )
        }.value
    }
}
