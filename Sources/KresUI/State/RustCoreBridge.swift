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
        // Nothing may leave the app until the saved proxy is known.
        AppNetwork.shared.holdUntilConfigured()
        let dbPath = AppFolder.url.appendingPathComponent("kres.db").path

        openTask = Task.detached(priority: .userInitiated) { [weak self] in
            let secretStore = KeychainSecretStore()
            do {
                let core = try KresCoreHandle.open(
                    dbPath: dbPath,
                    secretStore: secretStore
                )
                let status = (try? core.ping()) ?? "Connected"
                let cfg = try? core.getProxyConfig()
                let proxyPassword = (cfg?.username != nil)
                    ? secretStore.getSecret(key: "network.proxy.password")
                    : nil
                let mirrored = cfg == nil ? Self.loadMirroredProxy(secretStore: secretStore) : nil
                await MainActor.run {
                    guard let self else { return }
                    self.handle = core
                    self.coreStatus = status
                    if let cfg {
                        self.applyLoaded(cfg, password: proxyPassword)
                    } else {
                        self.applyRoute(mirrored)
                    }
                }
                return core
            } catch {
                let message = "Rust core init failed: \(error.localizedDescription)"
                let mirrored = Self.loadMirroredProxy(secretStore: secretStore)
                await MainActor.run {
                    guard let self else { return }
                    self.handle = nil
                    self.coreStatus = message
                    self.applyRoute(mirrored)
                }
                return nil
            }
        }
    }

    private func resolveHandle() async -> KresCoreHandle? {
        if let handle { return handle }
        return await openTask?.value
    }

    private func applyLoaded(_ cfg: FfiProxyConfig, password: String?) {
        proxyProtocol = cfg.protocol
        proxyHost = cfg.host
        proxyPort = cfg.port > 0 ? String(cfg.port) : ""
        proxyUsername = cfg.username ?? ""
        proxyHasPassword = cfg.hasPassword
        routeSwiftTraffic(cfg, password: password)
    }

    private nonisolated static let proxyMirrorKey = "rush.proxyMirror"

    /// Applies the Rust core's proxy to every Swift connection too.
    private func routeSwiftTraffic(_ cfg: FfiProxyConfig, password: String?) {
        var settings: ProxySettings?
        if cfg.protocol != .off {
            settings = ProxySettings(
                kind: cfg.protocol == .socks5 ? .socks5 : .http,
                host: cfg.host,
                port: cfg.port,
                username: cfg.username
            )
        }
        // Password-free copy, used only if the Rust core cannot be opened.
        UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: Self.proxyMirrorKey)
        if settings?.username != nil {
            settings?.password = password
        }
        applyRoute(settings)
    }

    private nonisolated static func loadMirroredProxy(secretStore: KeychainSecretStore) -> ProxySettings? {
        let mirrored = UserDefaults.standard.data(forKey: Self.proxyMirrorKey)
            .flatMap { try? JSONDecoder().decode(ProxySettings?.self, from: $0) }
        var settings = mirrored ?? nil
        if settings?.username != nil {
            settings?.password = secretStore.getSecret(key: "network.proxy.password")
        }
        return settings
    }

    private func applyRoute(_ settings: ProxySettings?) {
        if AppNetwork.shared.configure(settings) {
            DualDeckAudioEngine.shared.networkRouteChanged()
        }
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
            let result: Result<(FfiProxyConfig, String?, String?), Error> = await Task.detached(priority: .userInitiated) {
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
                    let proxyPassword = (saved.username != nil)
                        ? KeychainSecretStore().getSecret(key: "network.proxy.password")
                        : nil
                    return .success((saved, proxyPassword, status))
                } catch {
                    return .failure(error)
                }
            }.value

            switch result {
            case .success(let (saved, proxyPassword, status)):
                self.applyLoaded(saved, password: proxyPassword)
                self.proxyTestOK = true
                self.proxyTestStatus = String(localized: "Saved proxy settings.")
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
        proxyTestStatus = String(localized: "Testing connection…")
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
            let found = (try? handle.listLocalTracks()) ?? []
            LocalFiles.register(Dictionary(found.map { ($0.id, URL(fileURLWithPath: $0.filePath)) }) { _, new in new })
            return found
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

    func recentPlaysAsync(days: UInt32 = 365) async -> [FfiPlay] {
        guard let handle = await resolveHandle() else { return [] }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.recentPlays(days: days)) ?? []
        }.value
    }

    func clearHistoryAsync() async -> Bool {
        guard let handle = await resolveHandle() else { return false }
        return await Task.detached(priority: .userInitiated) {
            (try? handle.clearHistory()) != nil
        }.value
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
