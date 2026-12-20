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

    private var handle: KresCoreHandle?
    private var openTask: Task<KresCoreHandle?, Never>?
    var coreStatus: String = "Connecting…"
    var proxyProtocol: FfiProxyProtocol = .off
    var proxyHost: String = ""
    var proxyPort: String = ""
    var proxyUsername: String = ""
    var proxyHasPassword: Bool = false
    var proxyTestStatus: String = ""
    var proxyTestOK: Bool?
    var isTestingProxy: Bool = false

    private init() {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dbPath = appSupport
            .appendingPathComponent("KresMusic", isDirectory: true)
            .appendingPathComponent("kres.db")
            .path

        openTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let core = try KresCoreHandle.open(
                    dbPath: dbPath,
                    secretStore: KeychainSecretStore()
                )
                let status = (try? core.ping()) ?? "Connected"
                let cfg = try? core.getProxyConfig()
                await MainActor.run {
                    guard let self else { return }
                    self.handle = core
                    self.coreStatus = status
                    if let cfg {
                        self.applyLoaded(cfg)
                    }
                }
                return core
            } catch {
                let message = "Rust core init failed: \(error.localizedDescription)"
                await MainActor.run {
                    guard let self else { return }
                    self.handle = nil
                    self.coreStatus = message
                }
                return nil
            }
        }
    }

    private func resolveHandle() async -> KresCoreHandle? {
        if let handle { return handle }
        return await openTask?.value
    }

    private func applyLoaded(_ cfg: FfiProxyConfig) {
        proxyProtocol = cfg.protocol
        proxyHost = cfg.host
        proxyPort = cfg.port > 0 ? String(cfg.port) : ""
        proxyUsername = cfg.username ?? ""
        proxyHasPassword = cfg.hasPassword
    }

    func refreshStatus() {
        Task { [weak self] in
            guard let self, let handle = await self.resolveHandle() else { return }
            let status = await Task.detached(priority: .utility) {
                try? handle.ping()
            }.value
            if let status {
                self.coreStatus = status
            }
        }
    }

    func saveProxy(newPassword: String?, clearPassword: Bool = false) {
        let proto = proxyProtocol
        let host = proxyHost
        let parsedPort = UInt16(proxyPort.trimmingCharacters(in: .whitespaces)) ?? 0
        let user = proxyUsername.isEmpty ? nil : proxyUsername

        Task { [weak self] in
            guard let self, let handle = await self.resolveHandle() else { return }
            let result: Result<(FfiProxyConfig, String?), Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let saved = try handle.saveProxyConfig(
                        protocol: proto,
                        host: host,
                        port: parsedPort,
                        username: user,
                        newPassword: newPassword,
                        clearPassword: clearPassword
                    )
                    let status = try? handle.ping()
                    return .success((saved, status))
                } catch {
                    return .failure(error)
                }
            }.value

            switch result {
            case .success(let (saved, status)):
                self.applyLoaded(saved)
                self.proxyTestOK = true
                self.proxyTestStatus = "Saved proxy settings."
                if let status {
                    self.coreStatus = status
                }
            case .failure(let error):
                self.proxyTestOK = false
                self.proxyTestStatus = error.localizedDescription
            }
        }
    }

    func testProxy(passwordOverride: String?) {
        let proto = proxyProtocol
        let host = proxyHost
        let parsedPort = UInt16(proxyPort.trimmingCharacters(in: .whitespaces)) ?? 0
        let user = proxyUsername.isEmpty ? nil : proxyUsername
        let pw = (passwordOverride?.isEmpty == false) ? passwordOverride : nil

        isTestingProxy = true
        proxyTestStatus = "Testing connection…"
        proxyTestOK = nil

        Task { [weak self] in
            guard let self, let handle = await self.resolveHandle() else {
                self?.isTestingProxy = false
                return
            }
            let result = await Task.detached(priority: .userInitiated) {
                handle.testProxyConnection(
                    protocol: proto,
                    host: host,
                    port: parsedPort,
                    username: user,
                    passwordOverride: pw
                )
            }.value
            self.isTestingProxy = false
            self.proxyTestOK = result.ok
            self.proxyTestStatus = result.message
        }
    }

    func fetchLyrics(
        trackId: String,
        title: String,
        artist: String,
        album: String? = nil,
        durationSecs: UInt32? = nil
    ) async -> FfiLyricsDocument? {
        guard let handle = await resolveHandle() else { return nil }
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
        guard let handle = await resolveHandle() else { return nil }
        return try await Task.detached(priority: .userInitiated) {
            try handle.translateLyrics(document: document, targetLang: targetLang)
        }.value
    }

    func resolveCanvas(title: String, artist: String) async -> FfiCanvasAsset? {
        guard let handle = await resolveHandle() else { return nil }
        return await Task.detached(priority: .utility) {
            handle.resolveCanvas(title: title, artist: artist)
        }.value
    }

    func listDownloadsAsync() async -> [FfiDownloadRecord] {
        guard let handle = await resolveHandle() else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.listDownloads()) ?? []
        }.value
    }

    func deleteDownloadAsync(trackId: String) async {
        guard let handle = await resolveHandle() else { return }
        await Task.detached(priority: .userInitiated) {
            _ = try? handle.deleteDownload(trackId: trackId)
        }.value
    }

    func scanLocalFolderAsync(_ folderPath: String) async throws -> UInt32 {
        guard let handle = await resolveHandle() else { return 0 }
        return try await Task.detached(priority: .userInitiated) {
            try handle.scanLocalFolder(folderPath: folderPath)
        }.value
    }

    func listLocalTracksAsync() async -> [FfiLocalTrack] {
        guard let handle = await resolveHandle() else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.listLocalTracks()) ?? []
        }.value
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
        guard let handle = await resolveHandle() else { return }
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

    func computeReplayAsync(days: UInt32 = 30, limit: UInt32 = 20) async -> FfiReplaySummary? {
        guard let handle = await resolveHandle() else { return nil }
        return await Task.detached(priority: .userInitiated) {
            try? handle.computeReplay(days: days, limit: limit)
        }.value
    }

    func searchSongs(query: String, limit: UInt32 = 25) async throws -> [FfiInnerTubeTrack] {
        guard let handle = await resolveHandle() else { return [] }
        return try await Task.detached(priority: .userInitiated) {
            try handle.searchSongs(query: query, limit: limit)
        }.value
    }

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

    func submitListenBrainz(
        token: String,
        artist: String,
        title: String,
        album: String?,
        listenedAtUnix: Int64
    ) async throws {
        guard let handle = await resolveHandle() else { return }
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
