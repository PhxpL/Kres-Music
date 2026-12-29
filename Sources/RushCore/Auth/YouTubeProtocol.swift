import CryptoKit
import Foundation

// MARK: - Request signing and account parsing

extension YouTubeAuthManager {
    /// Value of the first signing cookie present with a non-empty value.
    public nonisolated static func signingSecret(from cookie: String) -> String? {
        let cookies = parseCookies(from: cookie)
        for name in signingCookieNames {
            if let value = cookies[name], !value.isEmpty {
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
        let input = Data("\(timestamp) \(secret) \(origin)".utf8)
        let digest = Insecure.SHA1.hash(data: input)
            .map { String(format: "%02x", $0) }
            .joined()
        return "SAPISIDHASH \(timestamp)_\(digest)"
    }

    /// Headers for a signed request. Empty when the cookie cannot sign.
    public nonisolated static func authHeaders(
        for session: YouTubeSession,
        origin: String = musicOrigin
    ) -> [String: String] {
        guard let secret = signingSecret(from: session.cookie) else { return [:] }
        var headers = [
            "Cookie": session.cookie,
            "Authorization": sapisidHash(secret: secret, origin: origin),
            "X-Goog-AuthUser": session.authUser.isEmpty ? "0" : session.authUser,
            "X-Origin": origin,
        ]
        if let pageId = session.pageId,
           !pageId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            headers["X-Goog-PageId"] = pageId
        }
        return headers
    }

    /// Reduces a `first||second` data sync id to the part that identifies the account.
    public nonisolated static func normalizeDataSyncId(_ raw: String?) -> String? {
        guard let raw else { return nil }
        // With no separator there is one part, so the reversed order changes nothing.
        let parts = raw.components(separatedBy: "||").prefix(2)
        return parts.reversed()
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    public nonisolated static func parseAccountMenu(
        _ json: [String: Any],
        defaultAuthUser: String = "0"
    ) -> YouTubeAccountMenu {
        YouTubeAccountMenu(
            account: accountHeader(in: json),
            channels: parseAccountChannels(json, defaultAuthUser: defaultAuthUser)
        )
    }

    public nonisolated static func parseAccountChannels(
        _ json: [String: Any],
        defaultAuthUser: String = "0"
    ) -> [YouTubeChannel] {
        var seen: Set<[String]> = []
        var channels: [YouTubeChannel] = []

        for entry in objects(forKey: "accountItem", in: json) {
            guard let name = nonBlank(text(entry["accountName"])) else { continue }

            let pageId = nonBlank(firstString(forKey: "pageId", in: entry))
            let dataSyncId = normalizeDataSyncId(firstString(forKey: "datasyncIdToken", in: entry))
            guard pageId != nil || dataSyncId != nil else { continue }
            guard seen.insert([pageId ?? "", dataSyncId ?? "", name]).inserted else { continue }

            let selected = entry["isSelected"]
            channels.append(YouTubeChannel(
                name: name,
                handle: nonBlank(text(entry["channelHandle"])) ?? nonBlank(text(entry["accountByline"])),
                avatarURL: photoURL(entry["accountPhoto"]),
                pageId: pageId,
                dataSyncId: dataSyncId,
                authUser: defaultAuthUser,
                isBrandAccount: pageId != nil,
                isSelected: (selected as? Bool) ?? ((selected as? String) == "true")
            ))
        }
        return channels
    }

    // MARK: Helpers

    private nonisolated static func accountHeader(in json: [String: Any]) -> YouTubeAccountHeader? {
        for header in objects(forKey: "activeAccountHeaderRenderer", in: json) {
            guard let name = nonBlank(text(header["accountName"])) else { continue }
            let email = nonBlank(text(header["email"]))
            return YouTubeAccountHeader(
                name: name,
                handle: nonBlank(text(header["channelHandle"])) ?? email,
                email: email,
                avatarURL: photoURL(header["accountPhoto"])
            )
        }
        return nil
    }

    /// Every object stored under `key`, at any depth. Arrays keep their order.
    /// Dictionary keys are visited sorted, so the result is stable between runs.
    private nonisolated static func objects(forKey key: String, in node: Any) -> [[String: Any]] {
        if let array = node as? [Any] {
            return array.flatMap { objects(forKey: key, in: $0) }
        }
        guard let dictionary = node as? [String: Any] else { return [] }
        return dictionary.keys.sorted().flatMap { name -> [[String: Any]] in
            let value = dictionary[name] as Any
            if name == key, let match = value as? [String: Any] {
                return [match]
            }
            return objects(forKey: key, in: value)
        }
    }

    /// First string stored under `key` at any depth. Non-string values under the
    /// same key are searched too, since a token can be wrapped in an object.
    private nonisolated static func firstString(forKey key: String, in node: Any) -> String? {
        if let array = node as? [Any] {
            return array.lazy.compactMap { firstString(forKey: key, in: $0) }.first
        }
        guard let dictionary = node as? [String: Any] else { return nil }
        if let string = dictionary[key] as? String {
            return string
        }
        return dictionary.keys.sorted().lazy
            .compactMap { firstString(forKey: key, in: dictionary[$0] as Any) }
            .first
    }

    private nonisolated static func text(_ value: Any?) -> String? {
        guard let object = value as? [String: Any] else { return nil }
        if let simple = object["simpleText"] as? String {
            return simple
        }
        guard let runs = object["runs"] as? [[String: Any]] else { return nil }
        return runs.compactMap { $0["text"] as? String }.joined()
    }

    private nonisolated static func nonBlank(_ string: String?) -> String? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// URL of the widest thumbnail.
    private nonisolated static func photoURL(_ value: Any?) -> URL? {
        guard let thumbnails = (value as? [String: Any])?["thumbnails"] as? [[String: Any]] else {
            return nil
        }
        let widest = thumbnails
            .filter { $0["url"] is String }
            .max { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }
        guard let raw = widest?["url"] as? String, !raw.isEmpty else { return nil }
        let candidate = raw.hasPrefix("//") ? "https:" + raw : raw
        guard let url = URL(string: candidate), url.scheme?.lowercased() == "https" else {
            return nil
        }
        return url
    }
}

// MARK: - Session scope and account requests

extension InnerTubeClient {
    private static let acceptLanguage = "en-US,en;q=0.9"

    /// Reads the signed-in scope from the YouTube Music start page and adopts it.
    public func fetchSessionScope(cookie: String) async throws -> SessionScope {
        guard let url = URL(string: YouTubeAuthManager.musicOrigin + "/") else {
            throw InnerTubeError.invalidURL
        }
        let safeCookie = YouTubeAuthManager.normalizeCookieHeader(cookie)
        var request = URLRequest(url: url)
        request.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue(safeCookie, forHTTPHeaderField: "Cookie")
        if let secret = YouTubeAuthManager.signingSecret(from: safeCookie) {
            request.setValue(
                YouTubeAuthManager.sapisidHash(secret: secret, origin: YouTubeAuthManager.musicOrigin),
                forHTTPHeaderField: "Authorization"
            )
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw InnerTubeError.httpError(-1, "No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(decoding: data, as: UTF8.self)
            throw InnerTubeError.httpError(http.statusCode, String(body.prefix(200)))
        }
        guard let page = String(data: data, encoding: .utf8) else {
            throw InnerTubeError.decodingError("Start page is not UTF-8")
        }

        let clientVersion = Self.configString("INNERTUBE_CLIENT_VERSION", in: page)
        guard Self.configValue("LOGGED_IN", pattern: "(true|false)", in: page) == "true" else {
            return SessionScope(
                loggedIn: false,
                authUser: "0",
                pageId: nil,
                dataSyncId: nil,
                visitorData: nil,
                clientVersion: clientVersion
            )
        }

        let scope = SessionScope(
            loggedIn: true,
            authUser: Self.configValue("SESSION_INDEX", pattern: "\"?([0-9]+)\"?", in: page) ?? "0",
            pageId: Self.configString("DELEGATED_SESSION_ID", in: page),
            dataSyncId: YouTubeAuthManager.normalizeDataSyncId(Self.configString("DATASYNC_ID", in: page)),
            visitorData: Self.configString("VISITOR_DATA", in: page),
            clientVersion: clientVersion
        )
        adoptSessionScope(scope)
        return scope
    }

    public func accountMenu(session override: YouTubeSession? = nil) async throws -> YouTubeAccountMenu {
        let response = try await post(endpoint: "account/account_menu", body: [:], sessionOverride: override)
        let authUserOverride = override?.authUser
        let currentAuthUser = await YouTubeAuthManager.shared.currentSession?.authUser
        return YouTubeAuthManager.parseAccountMenu(
            response,
            defaultAuthUser: authUserOverride ?? currentAuthUser ?? "0"
        )
    }

    public func accountChannels(session override: YouTubeSession? = nil) async throws -> [YouTubeChannel] {
        var effective = override
        if effective == nil {
            effective = await YouTubeAuthManager.shared.currentSession
        }
        let authUser = effective?.authUser ?? "0"

        // The list endpoint is optional; the switcher below is the fallback.
        if let response = try? await post(endpoint: "account/accounts_list", body: [:], sessionOverride: override) {
            let channels = YouTubeAuthManager.parseAccountChannels(response, defaultAuthUser: authUser)
            if !channels.isEmpty {
                return channels
            }
        }

        guard let effective else { return [] }
        return try await switcherChannels(for: effective, authUser: authUser)
    }

    private func switcherChannels(for account: YouTubeSession, authUser: String) async throws -> [YouTubeChannel] {
        let origin = YouTubeAuthManager.youtubeOrigin
        guard let url = URL(string: origin + "/getAccountSwitcherEndpoint") else {
            throw InnerTubeError.invalidURL
        }
        var request = URLRequest(url: url)
        for (field, value) in YouTubeAuthManager.authHeaders(for: account, origin: origin) {
            request.setValue(value, forHTTPHeaderField: field)
        }
        request.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.acceptLanguage, forHTTPHeaderField: "Accept-Language")
        request.setValue(origin + "/", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              var body = String(data: data, encoding: .utf8)
        else { return [] }

        if body.hasPrefix(")]}'") {
            body.removeFirst(4)
        }
        guard let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] else {
            return []
        }
        return YouTubeAuthManager.parseAccountChannels(json, defaultAuthUser: authUser)
    }

    /// First capture of `"key": <pattern>` in the page.
    private static func configValue(_ key: String, pattern: String, in page: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "\"\(key)\"\\s*:\\s*\(pattern)"),
              let match = regex.firstMatch(in: page, range: NSRange(page.startIndex..., in: page)),
              let range = Range(match.range(at: 1), in: page)
        else { return nil }
        return String(page[range])
    }

    /// A string config value with its JSON escapes decoded. Empty counts as missing.
    private static func configString(_ key: String, in page: String) -> String? {
        guard let literal = configValue(key, pattern: "(\"(?:[^\"\\\\]|\\\\.)*\")", in: page),
              let value = try? JSONDecoder().decode(String.self, from: Data(literal.utf8)),
              !value.isEmpty
        else { return nil }
        return value
    }
}
