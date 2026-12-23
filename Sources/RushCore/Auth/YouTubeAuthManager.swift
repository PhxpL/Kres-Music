import CryptoKit
import Foundation

// MARK: - Models

public struct YouTubeSession: Sendable, Codable, Equatable {
    public let cookie: String
    public let authUser: String
    public let pageId: String?
    public let dataSyncId: String?
    public let accountName: String?
    public let accountHandle: String?
    public let avatarURL: URL?

    public init(
        cookie: String,
        authUser: String = "0",
        pageId: String? = nil,
        dataSyncId: String? = nil,
        accountName: String? = nil,
        accountHandle: String? = nil,
        avatarURL: URL? = nil
    ) {
        self.cookie = cookie
        self.authUser = authUser
        self.pageId = pageId
        self.dataSyncId = dataSyncId
        self.accountName = accountName
        self.accountHandle = accountHandle
        self.avatarURL = avatarURL
    }
}

public struct YouTubeChannel: Sendable, Codable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let handle: String?
    public let avatarURL: URL?
    public let pageId: String?
    public let dataSyncId: String?
    public let authUser: String
    public let isBrandAccount: Bool
    public let isSelected: Bool

    public init(
        id: String? = nil,
        name: String,
        handle: String? = nil,
        avatarURL: URL? = nil,
        pageId: String? = nil,
        dataSyncId: String? = nil,
        authUser: String = "0",
        isBrandAccount: Bool? = nil,
        isSelected: Bool = false
    ) {
        let normalizedPageId = pageId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPageId = (normalizedPageId?.isEmpty == false) ? normalizedPageId : nil
        let cleanSyncId = YouTubeAuthManager.normalizeDataSyncId(dataSyncId)

        self.id = id ?? cleanPageId ?? cleanSyncId ?? "channel:\(name)"
        self.name = name
        self.handle = handle
        self.avatarURL = avatarURL
        self.pageId = cleanPageId
        self.dataSyncId = cleanSyncId
        self.authUser = authUser.isEmpty ? "0" : authUser
        self.isBrandAccount = isBrandAccount ?? (cleanPageId != nil)
        self.isSelected = isSelected
    }
}

public struct YouTubeAccountHeader: Sendable, Codable, Equatable, Hashable {
    public let name: String
    public let handle: String?
    public let email: String?
    public let avatarURL: URL?

    public init(
        name: String,
        handle: String? = nil,
        email: String? = nil,
        avatarURL: URL? = nil
    ) {
        self.name = name
        self.handle = handle
        self.email = email
        self.avatarURL = avatarURL
    }
}

public struct YouTubeAccountMenu: Sendable, Equatable {
    public let account: YouTubeAccountHeader?
    public let channels: [YouTubeChannel]

    public init(account: YouTubeAccountHeader?, channels: [YouTubeChannel]) {
        self.account = account
        self.channels = channels
    }
}

public struct YouTubeAccountInfo: Sendable, Codable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let handle: String?
    public let email: String?
    public let avatarURL: URL?
    public let authUser: String
    public let channels: [YouTubeChannel]
    public let activeChannelId: String?
    public let lastValidatedAt: Date?

    public init(
        id: String,
        name: String,
        handle: String? = nil,
        email: String? = nil,
        avatarURL: URL? = nil,
        authUser: String = "0",
        channels: [YouTubeChannel] = [],
        activeChannelId: String? = nil,
        lastValidatedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.handle = handle
        self.email = email
        self.avatarURL = avatarURL
        self.authUser = authUser.isEmpty ? "0" : authUser
        self.channels = channels
        self.activeChannelId = activeChannelId
        self.lastValidatedAt = lastValidatedAt
    }

    public var activeChannel: YouTubeChannel? {
        if let activeChannelId,
           let selected = channels.first(where: { $0.id == activeChannelId }) {
            return selected
        }
        return channels.first(where: { $0.isSelected }) ?? channels.first
    }
}

public enum YouTubeAuthError: Error, LocalizedError, Sendable, Equatable {
    case missingSigningCookie
    case sessionExpired
    case noActiveSession
    case accountNotFound(String)
    case channelNotFound(String)
    case networkError(String)

    public var errorDescription: String? {
        switch self {
        case .missingSigningCookie:
            return String(localized: "Missing YouTube signing cookie (SAPISID / __Secure-3PAPISID / __Secure-1PAPISID).")
        case .sessionExpired:
            return String(localized: "Your YouTube Music session has expired. Please sign in again.")
        case .noActiveSession:
            return String(localized: "Sign in to YouTube Music to save playlists.")
        case .accountNotFound(let id):
            return String(localized: "Account not found: \(id)")
        case .channelNotFound(let id):
            return String(localized: "Channel not found: \(id)")
        case .networkError(let reason):
            return String(localized: "Network error during authentication: \(reason)")
        }
    }
}

// MARK: - Persisted State

private struct PersistedAuthState: Codable {
    var accounts: [YouTubeAccountInfo]
    var activeAccountId: String?
}

// MARK: - Auth Manager

public actor YouTubeAuthManager {
    public static let shared = YouTubeAuthManager()

    public static let musicOrigin = "https://music.youtube.com"
    public static let youtubeOrigin = "https://www.youtube.com"
    public static let signingCookieNames = ["SAPISID", "__Secure-3PAPISID", "__Secure-1PAPISID"]

    private static let legacySessionAccount = "youtube_music_session_json"
    private static let accountsStateKey = "youtube_music_accounts_v2"
    private static let cookieKeyPrefix = "youtube_music_cookie_"

    private var accounts: [YouTubeAccountInfo] = []
    private var activeAccountId: String?
    private var cookiesByAccountId: [String: String] = [:]
    private var cachedSession: YouTubeSession?
    private var authGeneration: UInt64 = 0

    public init() {
        if let state = KeychainStore.load(PersistedAuthState.self, forAccount: Self.accountsStateKey) {
            self.accounts = state.accounts
            self.activeAccountId = state.activeAccountId
            var loadedCookies: [String: String] = [:]
            for account in state.accounts {
                if let cookie = KeychainStore.loadString(forAccount: Self.cookieAccountKey(for: account.id)),
                   !cookie.isEmpty {
                    loadedCookies[account.id] = cookie
                }
            }
            self.cookiesByAccountId = loadedCookies
        } else if let raw = KeychainStore.loadString(forAccount: Self.legacySessionAccount),
                  let data = raw.data(using: .utf8),
                  let legacy = try? JSONDecoder().decode(YouTubeSession.self, from: data) {
            let normalizedSyncId = Self.normalizeDataSyncId(legacy.dataSyncId)
            let channelId = legacy.pageId ?? normalizedSyncId ?? "personal"
            let accountId = normalizedSyncId ?? Self.sha256Prefix(legacy.cookie)
            let channel = YouTubeChannel(
                id: channelId,
                name: legacy.accountName ?? "YouTube Music",
                handle: legacy.accountHandle,
                avatarURL: legacy.avatarURL,
                pageId: legacy.pageId,
                dataSyncId: normalizedSyncId,
                authUser: legacy.authUser,
                isBrandAccount: legacy.pageId != nil,
                isSelected: true
            )
            let account = YouTubeAccountInfo(
                id: accountId,
                name: legacy.accountName ?? "YouTube Music",
                handle: legacy.accountHandle,
                avatarURL: legacy.avatarURL,
                authUser: legacy.authUser,
                channels: [channel],
                activeChannelId: channel.id,
                lastValidatedAt: nil
            )
            self.accounts = [account]
            self.activeAccountId = account.id
            self.cookiesByAccountId = [account.id: legacy.cookie]
        }
        self.cachedSession = Self.buildActiveSession(
            accounts: self.accounts,
            activeAccountId: self.activeAccountId,
            cookiesByAccountId: self.cookiesByAccountId
        )
    }

    // MARK: - Current State

    public var currentSession: YouTubeSession? {
        cachedSession
    }

    public var isSignedIn: Bool {
        cachedSession != nil
    }

    public func accountInfo() -> YouTubeAccountInfo? {
        guard let activeAccountId else {
            return accounts.first
        }
        return accounts.first(where: { $0.id == activeAccountId }) ?? accounts.first
    }

    public func allAccounts() -> [YouTubeAccountInfo] {
        accounts
    }

    public func activeChannel() -> YouTubeChannel? {
        accountInfo()?.activeChannel
    }

    // MARK: - Public Async Auth APIs

    /// Validates a captured or pasted cookie header against music.youtube.com, queries
    /// `/youtubei/v1/account/account_menu` (and channel switcher fallback) for account metadata
    /// and brand channels, persists the account/channel state in Keychain, and activates it.
    public func signIn(
        cookie: String,
        authUser: String? = nil,
        pageId: String? = nil,
        dataSyncId: String? = nil
    ) async throws -> YouTubeAccountInfo {
        let normalizedCookie = Self.normalizeCookieHeader(cookie)
        guard Self.signingSecret(from: normalizedCookie) != nil else {
            throw YouTubeAuthError.missingSigningCookie
        }

        let scope: InnerTubeClient.SessionScope
        do {
            scope = try await InnerTubeClient.shared.fetchSessionScope(cookie: normalizedCookie)
        } catch let authError as YouTubeAuthError {
            throw authError
        } catch {
            throw YouTubeAuthError.networkError(error.localizedDescription)
        }

        guard scope.loggedIn else {
            throw YouTubeAuthError.sessionExpired
        }

        let effectiveAuthUser = Self.nonBlank(authUser) ?? scope.authUser
        let effectivePageId = Self.nonBlank(pageId) ?? scope.pageId
        let effectiveDataSyncId = Self.normalizeDataSyncId(dataSyncId) ?? scope.dataSyncId ?? effectivePageId

        let candidateSession = YouTubeSession(
            cookie: normalizedCookie,
            authUser: effectiveAuthUser,
            pageId: effectivePageId,
            dataSyncId: effectiveDataSyncId
        )

        let menu = try await fetchAccountMenuCheckingAuth(session: candidateSession)
        var discoveredChannels = menu.channels
        if discoveredChannels.isEmpty {
            discoveredChannels = (try? await InnerTubeClient.shared.accountChannels(session: candidateSession)) ?? []
        }

        let channels = Self.finalizeChannels(
            discoveredChannels,
            header: menu.account,
            authUser: effectiveAuthUser,
            fallbackPageId: effectivePageId,
            fallbackDataSyncId: effectiveDataSyncId
        )

        let selectedChannel = Self.pickActiveChannel(
            from: channels,
            preferredPageId: effectivePageId,
            preferredDataSyncId: effectiveDataSyncId,
            preferredChannelId: nil
        )

        let personalSyncId = channels.first(where: { !$0.isBrandAccount })?.dataSyncId
        let resolvedEmail = Self.nonBlank(menu.account?.email)
        let existingAccount = accounts.first { account in
            if let resolvedEmail, let existingEmail = account.email, !existingEmail.isEmpty {
                return existingEmail.caseInsensitiveCompare(resolvedEmail) == .orderedSame
            }
            if let personalSyncId, account.id == personalSyncId {
                return true
            }
            return false
        }

        let accountId = existingAccount?.id
            ?? personalSyncId
            ?? scope.dataSyncId
            ?? Self.sha256Prefix(normalizedCookie)

        let displayName = Self.nonBlank(menu.account?.name)
            ?? selectedChannel?.name
            ?? "YouTube Music"
        let displayHandle = Self.nonBlank(menu.account?.handle)
            ?? resolvedEmail
            ?? selectedChannel?.handle
        let displayAvatar = menu.account?.avatarURL ?? selectedChannel?.avatarURL

        let newAccount = YouTubeAccountInfo(
            id: accountId,
            name: displayName,
            handle: displayHandle,
            email: resolvedEmail,
            avatarURL: displayAvatar,
            authUser: effectiveAuthUser,
            channels: channels,
            activeChannelId: selectedChannel?.id,
            lastValidatedAt: Date()
        )

        upsertAndActivate(account: newAccount, cookie: normalizedCookie)
        await InnerTubeClient.shared.adoptSessionScope(scope)
        return newAccount
    }

    /// Switches to a specific channel (personal or brand `pageId`) on the current or specified account.
    public func switchChannel(channelId: String, accountId: String? = nil) async throws -> YouTubeAccountInfo {
        let targetAccountId = accountId ?? activeAccountId ?? accounts.first?.id
        guard let targetAccountId,
              let accountIndex = accounts.firstIndex(where: { $0.id == targetAccountId }) else {
            throw YouTubeAuthError.noActiveSession
        }

        var account = accounts[accountIndex]
        guard let targetChannel = account.channels.first(where: { $0.id == channelId || $0.pageId == channelId }) else {
            throw YouTubeAuthError.channelNotFound(channelId)
        }

        let updatedChannels = account.channels.map { channel in
            YouTubeChannel(
                id: channel.id,
                name: channel.name,
                handle: channel.handle,
                avatarURL: channel.avatarURL,
                pageId: channel.pageId,
                dataSyncId: channel.dataSyncId,
                authUser: channel.authUser,
                isBrandAccount: channel.isBrandAccount,
                isSelected: channel.id == targetChannel.id
            )
        }

        account = YouTubeAccountInfo(
            id: account.id,
            name: account.name,
            handle: account.handle,
            email: account.email,
            avatarURL: account.avatarURL,
            authUser: targetChannel.authUser,
            channels: updatedChannels,
            activeChannelId: targetChannel.id,
            lastValidatedAt: account.lastValidatedAt
        )

        authGeneration &+= 1
        accounts[accountIndex] = account
        activeAccountId = account.id
        rebuildAndPersistState()
        await InnerTubeClient.shared.resetSessionCache()
        return account
    }

    /// Switches the active Google account to another already-stored account.
    public func switchAccount(accountId: String) async throws -> YouTubeAccountInfo {
        guard let account = accounts.first(where: { $0.id == accountId }) else {
            throw YouTubeAuthError.accountNotFound(accountId)
        }
        authGeneration &+= 1
        activeAccountId = account.id
        rebuildAndPersistState()
        await InnerTubeClient.shared.resetSessionCache()
        return account
    }

    /// Validates the active session against music.youtube.com, heals rotated personal `dataSyncId`
    /// tokens, and refreshes account metadata & brand channels from `/youtubei/v1/account/account_menu`.
    public func refreshSession() async throws -> YouTubeAccountInfo? {
        let startGeneration = authGeneration
        guard let currentAccount = accountInfo(),
              let cookie = cookiesByAccountId[currentAccount.id],
              Self.signingSecret(from: cookie) != nil else {
            return nil
        }

        let scope: InnerTubeClient.SessionScope
        do {
            scope = try await InnerTubeClient.shared.fetchSessionScope(cookie: cookie)
        } catch let authError as YouTubeAuthError {
            throw authError
        } catch {
            throw YouTubeAuthError.networkError(error.localizedDescription)
        }

        guard scope.loggedIn else {
            throw YouTubeAuthError.sessionExpired
        }

        let previousChannel = currentAccount.activeChannel
        let isBrandSelection = previousChannel?.isBrandAccount == true && previousChannel?.pageId != nil

        // BitChord healedIdentity rule:
        // - Personal channel: adopt live shell's fresh dataSyncId & authUser so rotated tokens never 400.
        // - Brand channel: retain user's selected pageId & brand dataSyncId override.
        let effectiveAuthUser = isBrandSelection ? (previousChannel?.authUser ?? scope.authUser) : scope.authUser
        let effectivePageId = isBrandSelection ? previousChannel?.pageId : nil
        let effectiveDataSyncId = isBrandSelection
            ? (previousChannel?.dataSyncId ?? previousChannel?.pageId)
            : (scope.dataSyncId ?? previousChannel?.dataSyncId)

        let candidateSession = YouTubeSession(
            cookie: cookie,
            authUser: effectiveAuthUser,
            pageId: effectivePageId,
            dataSyncId: effectiveDataSyncId
        )

        let menu = try await fetchAccountMenuCheckingAuth(session: candidateSession)
        var discoveredChannels = menu.channels
        if discoveredChannels.isEmpty {
            discoveredChannels = (try? await InnerTubeClient.shared.accountChannels(session: candidateSession)) ?? []
        }

        let channels: [YouTubeChannel]
        if discoveredChannels.isEmpty {
            if !currentAccount.channels.isEmpty {
                channels = currentAccount.channels.map { ch in
                    if !ch.isBrandAccount && ch.id == previousChannel?.id {
                        return YouTubeChannel(
                            id: ch.id,
                            name: menu.account?.name ?? ch.name,
                            handle: menu.account?.handle ?? ch.handle,
                            avatarURL: menu.account?.avatarURL ?? ch.avatarURL,
                            pageId: nil,
                            dataSyncId: scope.dataSyncId ?? ch.dataSyncId,
                            authUser: scope.authUser,
                            isBrandAccount: false,
                            isSelected: true
                        )
                    }
                    return ch
                }
            } else {
                channels = Self.finalizeChannels(
                    [],
                    header: menu.account,
                    authUser: effectiveAuthUser,
                    fallbackPageId: effectivePageId,
                    fallbackDataSyncId: effectiveDataSyncId
                )
            }
        } else {
            channels = Self.finalizeChannels(
                discoveredChannels,
                header: menu.account,
                authUser: effectiveAuthUser,
                fallbackPageId: effectivePageId,
                fallbackDataSyncId: effectiveDataSyncId
            )
        }

        let selectedChannel = Self.pickActiveChannel(
            from: channels,
            preferredPageId: isBrandSelection ? previousChannel?.pageId : nil,
            preferredDataSyncId: effectiveDataSyncId,
            preferredChannelId: previousChannel?.id
        )

        let updatedAccount = YouTubeAccountInfo(
            id: currentAccount.id,
            name: Self.nonBlank(menu.account?.name) ?? currentAccount.name,
            handle: Self.nonBlank(menu.account?.handle) ?? currentAccount.handle,
            email: Self.nonBlank(menu.account?.email) ?? currentAccount.email,
            avatarURL: menu.account?.avatarURL ?? currentAccount.avatarURL,
            authUser: selectedChannel?.authUser ?? effectiveAuthUser,
            channels: channels,
            activeChannelId: selectedChannel?.id ?? currentAccount.activeChannelId,
            lastValidatedAt: Date()
        )

        guard authGeneration == startGeneration else {
            return accountInfo()
        }
        upsertAndActivate(account: updatedAccount, cookie: cookie)
        await InnerTubeClient.shared.adoptSessionScope(scope)
        return updatedAccount
    }

    /// The stored accounts at one moment, so a sign-in that gets cancelled can be undone exactly.
    public struct Checkpoint: Sendable {
        fileprivate let accounts: [YouTubeAccountInfo]
        fileprivate let activeAccountId: String?
        fileprivate let cookiesByAccountId: [String: String]
    }

    public func checkpoint() -> Checkpoint {
        Checkpoint(accounts: accounts, activeAccountId: activeAccountId, cookiesByAccountId: cookiesByAccountId)
    }

    public func restore(_ checkpoint: Checkpoint) async {
        guard !checkpoint.accounts.isEmpty else {
            await signOutAll()
            return
        }
        authGeneration &+= 1
        for id in cookiesByAccountId.keys where checkpoint.cookiesByAccountId[id] == nil {
            KeychainStore.delete(forAccount: Self.cookieAccountKey(for: id))
        }
        for (id, cookie) in checkpoint.cookiesByAccountId where cookiesByAccountId[id] != cookie {
            KeychainStore.saveString(cookie, forAccount: Self.cookieAccountKey(for: id))
        }
        accounts = checkpoint.accounts
        activeAccountId = checkpoint.activeAccountId
        cookiesByAccountId = checkpoint.cookiesByAccountId
        rebuildAndPersistState()
        await InnerTubeClient.shared.resetSessionCache()
    }

    public func signOut() async {
        if let activeId = accountInfo()?.id {
            await signOut(accountId: activeId)
        } else {
            await signOutAll()
        }
    }

    public func signOut(accountId: String) async {
        authGeneration &+= 1
        accounts.removeAll { $0.id == accountId }
        cookiesByAccountId.removeValue(forKey: accountId)
        KeychainStore.delete(forAccount: Self.cookieAccountKey(for: accountId))
        if activeAccountId == accountId {
            activeAccountId = accounts.first?.id
        }
        if accounts.isEmpty {
            KeychainStore.delete(forAccount: Self.accountsStateKey)
            KeychainStore.delete(forAccount: Self.legacySessionAccount)
            cachedSession = nil
        } else {
            rebuildAndPersistState()
        }
        await InnerTubeClient.shared.resetSessionCache()
    }

    public func signOutAll() async {
        authGeneration &+= 1
        for account in accounts {
            KeychainStore.delete(forAccount: Self.cookieAccountKey(for: account.id))
        }
        accounts = []
        activeAccountId = nil
        cookiesByAccountId = [:]
        cachedSession = nil
        KeychainStore.delete(forAccount: Self.accountsStateKey)
        KeychainStore.delete(forAccount: Self.legacySessionAccount)
        await InnerTubeClient.shared.resetSessionCache()
    }

    /// Backwards-compatible session setter for callers passing a raw `YouTubeSession`.
    /// Preserves rich account & channel metadata if the active account already owns this cookie.
    public func saveSession(_ session: YouTubeSession) {
        let normalizedCookie = Self.normalizeCookieHeader(session.cookie)
        let normalizedSyncId = Self.normalizeDataSyncId(session.dataSyncId)

        if let current = accountInfo(),
           cookiesByAccountId[current.id] == normalizedCookie {
            // Preserve existing account & channel list; update active channel if matching pageId/dataSyncId.
            if let matchingChannel = current.channels.first(where: {
                ($0.pageId != nil && $0.pageId == session.pageId)
                    || ($0.dataSyncId != nil && $0.dataSyncId == normalizedSyncId)
            }) {
                let updated = YouTubeAccountInfo(
                    id: current.id,
                    name: current.name,
                    handle: current.handle,
                    email: current.email,
                    avatarURL: current.avatarURL,
                    authUser: session.authUser,
                    channels: current.channels,
                    activeChannelId: matchingChannel.id,
                    lastValidatedAt: current.lastValidatedAt
                )
                upsertAndActivate(account: updated, cookie: normalizedCookie)
                return
            }
            cachedSession = YouTubeSession(
                cookie: normalizedCookie,
                authUser: session.authUser,
                pageId: session.pageId,
                dataSyncId: normalizedSyncId,
                accountName: session.accountName ?? current.name,
                accountHandle: session.accountHandle ?? current.handle,
                avatarURL: session.avatarURL ?? current.avatarURL
            )
            return
        }

        let accountId = normalizedSyncId ?? Self.sha256Prefix(normalizedCookie)
        let channel = YouTubeChannel(
            id: session.pageId ?? normalizedSyncId ?? "personal",
            name: session.accountName ?? "YouTube Music",
            handle: session.accountHandle,
            avatarURL: session.avatarURL,
            pageId: session.pageId,
            dataSyncId: normalizedSyncId,
            authUser: session.authUser,
            isBrandAccount: session.pageId != nil,
            isSelected: true
        )
        let account = YouTubeAccountInfo(
            id: accountId,
            name: session.accountName ?? "YouTube Music",
            handle: session.accountHandle,
            avatarURL: session.avatarURL,
            authUser: session.authUser,
            channels: [channel],
            activeChannelId: channel.id,
            lastValidatedAt: nil
        )
        upsertAndActivate(account: account, cookie: normalizedCookie)
    }

    // MARK: - Request Signing Headers

    public func authHeaders(origin: String = YouTubeAuthManager.musicOrigin) -> [String: String] {
        guard let session = cachedSession else {
            return [:]
        }
        return Self.authHeaders(for: session, origin: origin)
    }

    public nonisolated static func authHeaders(
        for session: YouTubeSession,
        origin: String = musicOrigin
    ) -> [String: String] {
        guard let secret = signingSecret(from: session.cookie) else {
            return [:]
        }
        var headers: [String: String] = [
            "Cookie": session.cookie,
            "Authorization": sapisidHash(secret: secret, origin: origin),
            "X-Goog-AuthUser": session.authUser.isEmpty ? "0" : session.authUser,
            "X-Origin": origin
        ]
        if let pageId = nonBlank(session.pageId) {
            headers["X-Goog-PageId"] = pageId
        }
        return headers
    }

    // MARK: - Cookie & Token Helpers

    public nonisolated static func parseCookies(from cookieHeader: String) -> [String: String] {
        let cleaned = stripCookieHeaderPrefix(cookieHeader)
            .replacingOccurrences(of: "\r\n", with: "; ")
            .replacingOccurrences(of: "\n", with: "; ")

        var jar: [String: String] = [:]
        for entry in cleaned.split(separator: ";") {
            let parts = entry.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && !value.isEmpty {
                jar[name] = value
            }
        }
        return jar
    }

    public nonisolated static func normalizeCookieHeader(_ raw: String) -> String {
        let cleaned = stripCookieHeaderPrefix(raw)
            .replacingOccurrences(of: "\r\n", with: "; ")
            .replacingOccurrences(of: "\n", with: "; ")

        var orderedNames: [String] = []
        var jar: [String: String] = [:]

        for entry in cleaned.split(separator: ";") {
            let parts = entry.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !value.isEmpty else { continue }
            if jar[name] == nil {
                orderedNames.append(name)
            }
            jar[name] = value
        }

        return orderedNames
            .compactMap { name in jar[name].map { "\(name)=\($0)" } }
            .joined(separator: "; ")
    }

    /// Filters a WebKit / Foundation cookie store snapshot down to valid youtube.com and google.com
    /// cookies, prioritizing `music.youtube.com` > `.youtube.com` > `.google.com` on name collisions.
    public nonisolated static func buildCookieHeader(from cookies: [HTTPCookie]) -> String {
        let now = Date()
        let relevant = cookies.filter { cookie in
            guard !cookie.name.isEmpty, !cookie.value.isEmpty else { return false }
            if let expires = cookie.expiresDate, expires <= now { return false }
            return isRelevantAuthDomain(cookie.domain)
        }

        // Higher priority wins when the same cookie name exists on multiple domains.
        var bestByName: [String: (priority: Int, value: String)] = [:]
        var order: [String] = []

        for cookie in relevant {
            let priority = domainPriority(cookie.domain)
            if let existing = bestByName[cookie.name] {
                if priority >= existing.priority {
                    bestByName[cookie.name] = (priority, cookie.value)
                }
            } else {
                order.append(cookie.name)
                bestByName[cookie.name] = (priority, cookie.value)
            }
        }

        return order
            .compactMap { name in bestByName[name].map { "\(name)=\($0.value)" } }
            .joined(separator: "; ")
    }

    public nonisolated static func extractAuthUser(from cookies: [HTTPCookie]) -> String? {
        for cookie in cookies where isRelevantAuthDomain(cookie.domain) {
            let upper = cookie.name.uppercased()
            if upper == "AUTHUSER" || upper == "X-GOOG-AUTHUSER" {
                let trimmed = cookie.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed.allSatisfy(\.isNumber) {
                    return trimmed
                }
            }
        }
        return nil
    }

    public nonisolated static func signingSecret(from cookie: String) -> String? {
        let jar = parseCookies(from: cookie)
        for key in signingCookieNames {
            if let value = jar[key], !value.isEmpty {
                return value
            }
        }
        return nil
    }

    public nonisolated static func sapisidHash(
        secret: String,
        origin: String = musicOrigin,
        timestamp: Int = Int(Date().timeIntervalSince1970)
    ) -> String {
        let payload = "\(timestamp) \(secret) \(origin)"
        let digest = Insecure.SHA1.hash(data: Data(payload.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return "SAPISIDHASH \(timestamp)_\(digest)"
    }

    /// Normalizes YouTube's `DATASYNC_ID` / `datasyncIdToken` (`account||delegated`) for
    /// `context.user.onBehalfOfUser`, matching BitChord's `DataSyncId.kt`:
    /// uses the delegated/session half after `||` when non-blank, falling back to the account half.
    public nonisolated static func normalizeDataSyncId(_ raw: String?) -> String? {
        guard let trimmed = nonBlank(raw) else {
            return nil
        }
        guard let separatorRange = trimmed.range(of: "||") else {
            return trimmed
        }
        let delegated = trimmed[separatorRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        if !delegated.isEmpty {
            return delegated
        }
        let accountPart = trimmed[..<separatorRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return accountPart.isEmpty ? nil : accountPart
    }

    // MARK: - Account Menu & Channel Parsing

    public nonisolated static func parseAccountMenu(
        _ json: [String: Any],
        defaultAuthUser: String = "0"
    ) -> YouTubeAccountMenu {
        var header: YouTubeAccountHeader?
        if let headerDict = findFirstDictionary(forKey: "activeAccountHeaderRenderer", in: json),
           let name = nonBlank(extractText(headerDict["accountName"])) {
            let handle = nonBlank(extractText(headerDict["channelHandle"]))
            let email = nonBlank(extractText(headerDict["email"]))
            let avatarURL = extractLargestThumbnailURL(from: headerDict["accountPhoto"])
            header = YouTubeAccountHeader(
                name: name,
                handle: handle ?? email,
                email: email,
                avatarURL: avatarURL
            )
        }
        let channels = parseAccountChannels(json, defaultAuthUser: defaultAuthUser)
        return YouTubeAccountMenu(account: header, channels: channels)
    }

    public nonisolated static func parseAccountChannels(
        _ json: [String: Any],
        defaultAuthUser: String = "0"
    ) -> [YouTubeChannel] {
        let items = findAllDictionaries(forKey: "accountItem", in: json)
        var channels: [YouTubeChannel] = []
        var seenIds = Set<String>()

        for item in items {
            guard let name = nonBlank(extractText(item["accountName"])) else {
                continue
            }
            let pageId = findFirstString(forKey: "pageId", in: item)
            let rawDataSyncId = findFirstString(forKey: "datasyncIdToken", in: item)
            let dataSyncId = normalizeDataSyncId(rawDataSyncId)

            // Drop entries with neither token (matches BitChord AccountChannelTest contract).
            guard pageId != nil || dataSyncId != nil else {
                continue
            }

            let handle = nonBlank(extractText(item["channelHandle"]))
                ?? nonBlank(extractText(item["accountByline"]))
            let avatarURL = extractLargestThumbnailURL(from: item["accountPhoto"])
            let isSelected = (item["isSelected"] as? Bool)
                ?? ((item["isSelected"] as? String)?.lowercased() == "true")

            let channel = YouTubeChannel(
                name: name,
                handle: handle,
                avatarURL: avatarURL,
                pageId: pageId,
                dataSyncId: dataSyncId,
                authUser: defaultAuthUser,
                isBrandAccount: pageId != nil,
                isSelected: isSelected
            )

            let dedupeKey = "\(channel.pageId ?? "")|\(channel.dataSyncId ?? "")|\(channel.name)"
            if seenIds.insert(dedupeKey).inserted {
                channels.append(channel)
            }
        }

        return channels
    }

    // MARK: - Private Helpers

    private func fetchAccountMenuCheckingAuth(session: YouTubeSession) async throws -> YouTubeAccountMenu {
        do {
            return try await InnerTubeClient.shared.accountMenu(session: session)
        } catch InnerTubeError.httpError(let code, _) where code == 401 || code == 403 {
            throw YouTubeAuthError.sessionExpired
        } catch {
            // Preserve valid shell-scoped sign-in if account_menu fails transiently,
            // returning an empty menu so sign-in still succeeds with shell identity.
            return YouTubeAccountMenu(account: nil, channels: [])
        }
    }

    private func upsertAndActivate(account: YouTubeAccountInfo, cookie: String) {
        authGeneration &+= 1
        accounts.removeAll { $0.id == account.id }
        accounts.append(account)
        activeAccountId = account.id
        cookiesByAccountId[account.id] = cookie
        KeychainStore.saveString(cookie, forAccount: Self.cookieAccountKey(for: account.id))
        rebuildAndPersistState()
    }

    private func rebuildAndPersistState() {
        cachedSession = Self.buildActiveSession(
            accounts: accounts,
            activeAccountId: activeAccountId,
            cookiesByAccountId: cookiesByAccountId
        )
        let state = PersistedAuthState(accounts: accounts, activeAccountId: activeAccountId)
        KeychainStore.save(state, forAccount: Self.accountsStateKey)

        if let cachedSession,
           let data = try? JSONEncoder().encode(cachedSession),
           let json = String(data: data, encoding: .utf8) {
            KeychainStore.saveString(json, forAccount: Self.legacySessionAccount)
        } else {
            KeychainStore.delete(forAccount: Self.legacySessionAccount)
        }
    }

    private nonisolated static func buildActiveSession(
        accounts: [YouTubeAccountInfo],
        activeAccountId: String?,
        cookiesByAccountId: [String: String]
    ) -> YouTubeSession? {
        let account: YouTubeAccountInfo?
        if let activeAccountId {
            account = accounts.first(where: { $0.id == activeAccountId }) ?? accounts.first
        } else {
            account = accounts.first
        }
        guard let account,
              let cookie = cookiesByAccountId[account.id],
              !cookie.isEmpty else {
            return nil
        }
        let channel = account.activeChannel
        return YouTubeSession(
            cookie: cookie,
            authUser: channel?.authUser ?? account.authUser,
            pageId: channel?.pageId,
            dataSyncId: channel?.dataSyncId,
            accountName: channel?.name ?? account.name,
            accountHandle: channel?.handle ?? account.handle,
            avatarURL: channel?.avatarURL ?? account.avatarURL
        )
    }

    private nonisolated static func finalizeChannels(
        _ discovered: [YouTubeChannel],
        header: YouTubeAccountHeader?,
        authUser: String,
        fallbackPageId: String?,
        fallbackDataSyncId: String?
    ) -> [YouTubeChannel] {
        if !discovered.isEmpty {
            return discovered.map { channel in
                YouTubeChannel(
                    id: channel.id,
                    name: channel.name,
                    handle: channel.handle,
                    avatarURL: channel.avatarURL,
                    pageId: channel.pageId,
                    dataSyncId: channel.dataSyncId,
                    authUser: authUser,
                    isBrandAccount: channel.isBrandAccount,
                    isSelected: channel.isSelected
                )
            }
        }
        return [
            YouTubeChannel(
                id: fallbackPageId ?? fallbackDataSyncId ?? "personal",
                name: nonBlank(header?.name) ?? "YouTube Music",
                handle: nonBlank(header?.handle) ?? nonBlank(header?.email),
                avatarURL: header?.avatarURL,
                pageId: fallbackPageId,
                dataSyncId: fallbackDataSyncId,
                authUser: authUser,
                isBrandAccount: fallbackPageId != nil,
                isSelected: true
            )
        ]
    }

    private nonisolated static func pickActiveChannel(
        from channels: [YouTubeChannel],
        preferredPageId: String?,
        preferredDataSyncId: String?,
        preferredChannelId: String?
    ) -> YouTubeChannel? {
        if let preferredChannelId,
           let byId = channels.first(where: { $0.id == preferredChannelId }) {
            return byId
        }
        if let preferredPageId = nonBlank(preferredPageId),
           let byPage = channels.first(where: { $0.pageId == preferredPageId }) {
            return byPage
        }
        if let preferredDataSyncId = nonBlank(preferredDataSyncId),
           let bySync = channels.first(where: { $0.dataSyncId == preferredDataSyncId }) {
            return bySync
        }
        return channels.first(where: { $0.isSelected }) ?? channels.first
    }

    private nonisolated static func cookieAccountKey(for accountId: String) -> String {
        "\(cookieKeyPrefix)\(accountId)"
    }

    private nonisolated static func sha256Prefix(_ value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func stripCookieHeaderPrefix(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("cookie:") {
            return String(trimmed.dropFirst("cookie:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private nonisolated static func isRelevantAuthDomain(_ rawDomain: String) -> Bool {
        let host = rawDomain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        return host == "youtube.com"
            || host.hasSuffix(".youtube.com")
            || host == "google.com"
            || host.hasSuffix(".google.com")
    }

    private nonisolated static func domainPriority(_ rawDomain: String) -> Int {
        let host = rawDomain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        if host == "music.youtube.com" { return 3 }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") { return 2 }
        return 1
    }

    private nonisolated static func nonBlank(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    // MARK: - JSON Traversal Helpers

    private nonisolated static func extractText(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any] else { return nil }
        if let runs = dict["runs"] as? [[String: Any]] {
            let joined = runs.compactMap { $0["text"] as? String }.joined()
            if let cleaned = nonBlank(joined) {
                return cleaned
            }
        }
        return nonBlank(dict["simpleText"] as? String)
    }

    private nonisolated static func extractLargestThumbnailURL(from node: Any?) -> URL? {
        guard let dict = node as? [String: Any],
              let thumbnails = dict["thumbnails"] as? [[String: Any]] else {
            return nil
        }
        let best = thumbnails.max { lhs, rhs in
            (lhs["width"] as? Int ?? 0) < (rhs["width"] as? Int ?? 0)
        } ?? thumbnails.last
        guard var urlString = nonBlank(best?["url"] as? String) else {
            return nil
        }
        if urlString.hasPrefix("//") {
            urlString = "https:" + urlString
        }
        return URL(string: urlString)
    }

    private nonisolated static func findFirstDictionary(forKey key: String, in node: Any) -> [String: Any]? {
        if let dict = node as? [String: Any] {
            if let match = dict[key] as? [String: Any] {
                return match
            }
            for value in dict.values {
                if let found = findFirstDictionary(forKey: key, in: value) {
                    return found
                }
            }
        } else if let array = node as? [Any] {
            for item in array {
                if let found = findFirstDictionary(forKey: key, in: item) {
                    return found
                }
            }
        }
        return nil
    }

    private nonisolated static func findAllDictionaries(forKey key: String, in node: Any) -> [[String: Any]] {
        var results: [[String: Any]] = []
        collectDictionaries(forKey: key, in: node, into: &results)
        return results
    }

    private nonisolated static func collectDictionaries(
        forKey key: String,
        in node: Any,
        into results: inout [[String: Any]]
    ) {
        if let dict = node as? [String: Any] {
            if let match = dict[key] as? [String: Any] {
                results.append(match)
            }
            for value in dict.values {
                collectDictionaries(forKey: key, in: value, into: &results)
            }
        } else if let array = node as? [Any] {
            for item in array {
                collectDictionaries(forKey: key, in: item, into: &results)
            }
        }
    }

    private nonisolated static func findFirstString(forKey key: String, in node: Any) -> String? {
        if let dict = node as? [String: Any] {
            if let direct = nonBlank(dict[key] as? String) {
                return direct
            }
            for value in dict.values {
                if let found = findFirstString(forKey: key, in: value) {
                    return found
                }
            }
        } else if let array = node as? [Any] {
            for item in array {
                if let found = findFirstString(forKey: key, in: item) {
                    return found
                }
            }
        }
        return nil
    }
}
