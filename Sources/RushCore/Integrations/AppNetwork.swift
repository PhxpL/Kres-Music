import Foundation
import Network
import os

/// The user's proxy, as entered in Settings.
public struct ProxySettings: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable {
        case http, socks5
    }

    public var kind: Kind
    public var host: String
    public var port: UInt16
    public var username: String?
    public var password: String?

    public init(kind: Kind, host: String, port: UInt16, username: String? = nil, password: String? = nil) {
        self.kind = kind
        self.host = host
        self.port = port
        self.username = username
        self.password = password
    }

    var networkConfiguration: Network.ProxyConfiguration {
        var name = host.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("["), name.hasSuffix("]") {
            name = String(name.dropFirst().dropLast())
        }
        // An unusable entry points at a closed port, so requests fail instead of going direct.
        let usable = !name.isEmpty && port != 0
        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(usable ? name : "127.0.0.1"),
            port: NWEndpoint.Port(rawValue: usable ? port : 9) ?? 9
        )
        var configuration = switch kind {
        case .http: Network.ProxyConfiguration(httpCONNECTProxy: endpoint)
        case .socks5: Network.ProxyConfiguration(socksv5Proxy: endpoint)
        }
        if let username, !username.isEmpty {
            configuration.applyCredential(username: username, password: password ?? "")
        }
        configuration.allowFailover = false
        return configuration
    }
}

/// Single source of truth for how the Swift side reaches the internet. Fail-closed: while a
/// proxy is set there is no direct fallback, and the app can hold all traffic until it is loaded.
public final class AppNetwork: Sendable {
    public static let shared = AppNetwork()

    private struct State {
        var proxy: ProxySettings?
        var generation = 0
        var isHolding = false
        var waiters: [CheckedContinuation<Void, Never>] = []
        var sessions: [URLSession] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    /// Makes requests wait for the first `configure`, so launch traffic cannot slip past a saved proxy.
    public func holdUntilConfigured() {
        state.withLock { $0.isHolding = true }
    }

    /// Applies the proxy (`nil` for none). Returns `true` if the route changed after traffic
    /// could already have used the previous one.
    @discardableResult
    public func configure(_ proxy: ProxySettings?) -> Bool {
        let (changed, waiters, stale) = state.withLock { state in
            let wasHolding = state.isHolding
            let waiters = state.waiters
            state.waiters = []
            state.isHolding = false
            guard state.proxy != proxy else {
                return (false, waiters, [URLSession]())
            }
            state.proxy = proxy
            state.generation += 1
            let stale = state.sessions
            state.sessions = []
            return (!wasHolding, waiters, stale)
        }
        // Cancel in-flight tasks and invalidate stale sessions so connection pools do not leak.
        for session in stale {
            session.getAllTasks { tasks in
                tasks.forEach { $0.cancel() }
                session.finishTasksAndInvalidate()
            }
        }
        waiters.forEach { $0.resume() }
        return changed
    }

    public var isProxied: Bool {
        state.withLock { $0.proxy != nil }
    }

    /// For consumers that own their networking stack, such as `WKWebsiteDataStore`.
    public var proxyConfigurations: [Network.ProxyConfiguration] {
        let (proxy, isHolding) = state.withLock { ($0.proxy, $0.isHolding) }
        if let proxy { return [proxy.networkConfiguration] }
        return isHolding ? [ProxySettings(kind: .http, host: "", port: 0).networkConfiguration] : []
    }

    public func waitUntilConfigured() async {
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state in
                guard state.isHolding else { return true }
                state.waiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    fileprivate var generation: Int {
        state.withLock { $0.generation }
    }

    fileprivate func makeSession(_ configuration: URLSessionConfiguration) -> (generation: Int, session: URLSession) {
        state.withLock { state in
            if let proxy = state.proxy {
                configuration.proxyConfigurations = [proxy.networkConfiguration]
            }
            // The sign-in is sent as an explicit header. A cookie store would keep a second
            // copy on disk and go on sending it after signing out.
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            let session = URLSession(configuration: configuration)
            state.sessions.append(session)
            return (state.generation, session)
        }
    }
}

/// A `URLSession` that is rebuilt whenever the proxy changes.
public actor ProxiedSession {
    public static let shared = ProxiedSession()

    private let network: AppNetwork
    private let fixedSession: URLSession?
    private let makeConfiguration: @Sendable () -> URLSessionConfiguration
    private var cached: (generation: Int, session: URLSession)?

    public init(
        network: AppNetwork = .shared,
        configuration: @escaping @Sendable () -> URLSessionConfiguration = ProxiedSession.uncached
    ) {
        self.network = network
        self.fixedSession = nil
        self.makeConfiguration = configuration
    }

    /// Account requests carry the sign-in, so a cache of them would be a copy of it.
    @Sendable public static func uncached() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.default
        config.urlCache = nil
        return config
    }

    /// Wraps a caller-supplied session unchanged (dependency injection).
    public init(fixed session: URLSession) {
        self.network = .shared
        self.fixedSession = session
        self.makeConfiguration = ProxiedSession.uncached
    }

    public func current() async -> URLSession {
        if let fixedSession { return fixedSession }
        await network.waitUntilConfigured()
        if let cached, cached.generation == network.generation {
            return cached.session
        }
        let made = network.makeSession(makeConfiguration())
        cached = made
        return made.session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let session = await current()
        return try await session.data(for: request)
    }

    public func data(from url: URL) async throws -> (Data, URLResponse) {
        let session = await current()
        return try await session.data(from: url)
    }
}
