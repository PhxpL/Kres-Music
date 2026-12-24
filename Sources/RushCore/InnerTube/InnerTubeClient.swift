import Foundation

public enum SearchFilter: String, Sendable, CaseIterable, Identifiable {
    case all = "All"
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"

    public var id: String { rawValue }

    var innertubeParams: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoMEAMQBBAJEAoQBRAV"
        case .albums: return "EgWKAQIYAWoMEAMQBBAJEAoQBRAV"
        case .artists: return "EgWKAQIgAWoMEAMQBBAJEAoQBRAV"
        case .playlists: return "EgeKAQQoAEABagoQAxAEEAkQChAF"
        }
    }
}

public enum InnerTubeError: Error, LocalizedError {
    case invalidURL
    case httpError(Int, String)
    case decodingError(String)
    case unplayable(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid InnerTube URL"
        case .httpError(let code, let msg):
            let trimmed = msg.trimmingCharacters(in: .whitespacesAndNewlines)
            let looksLikeHTML = trimmed.lowercased().hasPrefix("<!doctype") || trimmed.lowercased().hasPrefix("<html")
            if trimmed.isEmpty || looksLikeHTML || trimmed.count > 160 {
                return "YouTube Music returned an error (HTTP \(code)). Try again later."
            }
            return "YouTube Music error (HTTP \(code)): \(trimmed)"
        case .decodingError(let msg): return "InnerTube parse error: \(msg)"
        case .unplayable(let reason): return reason
        }
    }
}

public actor InnerTubeClient {
    public static let shared = InnerTubeClient()

    public struct SessionScope: Sendable, Equatable {
        public let loggedIn: Bool
        public let authUser: String
        public let pageId: String?
        public let dataSyncId: String?
        public let visitorData: String?
        public let clientVersion: String?

        public init(
            loggedIn: Bool,
            authUser: String = "0",
            pageId: String? = nil,
            dataSyncId: String? = nil,
            visitorData: String? = nil,
            clientVersion: String? = nil
        ) {
            self.loggedIn = loggedIn
            self.authUser = authUser.isEmpty ? "0" : authUser
            self.pageId = pageId
            self.dataSyncId = dataSyncId
            self.visitorData = visitorData
            self.clientVersion = clientVersion
        }
    }

    private let musicBase = "https://music.youtube.com/youtubei/v1"
    private let session: ProxiedSession
    private var visitorData: String?
    private var visitorDataSessionBound = false
    private var anonymousVisitorData: String?
    private var liveWebRemixVersion: String?
    private var visitorDataTask: Task<String?, Never>?
    private var anonymousVisitorDataTask: Task<String?, Never>?
    private var sessionCacheEpoch: UInt64 = 0

    private static let visitorDataRegex = try? NSRegularExpression(pattern: #""VISITOR_DATA"\s*:\s*"([^"]+)""#)
    private static let clientVersionRegex = try? NSRegularExpression(pattern: #""INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)""#)
    private static let loggedInRegex = try? NSRegularExpression(pattern: #""LOGGED_IN"\s*:\s*(true|false)"#)
    private static let sessionIndexRegex = try? NSRegularExpression(pattern: #""SESSION_INDEX"\s*:\s*"?(\d+)"#)
    private static let delegatedSessionIdRegex = try? NSRegularExpression(pattern: #""DELEGATED_SESSION_ID"\s*:\s*"([^"]+)""#)
    private static let dataSyncIdRegex = try? NSRegularExpression(pattern: #""DATASYNC_ID"\s*:\s*"([^"]+)""#)

    public init(session: URLSession? = nil) {
        self.session = session.map(ProxiedSession.init(fixed:)) ?? .shared
    }

    public func ensureVisitorData() async -> String? {
        if let visitorData, !visitorData.isEmpty {
            return visitorData
        }
        if let inFlight = visitorDataTask {
            return await inFlight.value
        }

        let epoch = sessionCacheEpoch
        let task = Task<String?, Never> {
            // Bootstrap visitorData & live WEB_REMIX version from music.youtube.com shell
            if let shellURL = URL(string: "https://music.youtube.com/") {
                var req = URLRequest(url: shellURL)
                req.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
                req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
                let authHeaders = await YouTubeAuthManager.shared.authHeaders()
                for (k, v) in authHeaders { req.setValue(v, forHTTPHeaderField: k) }

                if let (data, _) = try? await session.data(for: req),
                   let html = String(data: data, encoding: .utf8) {
                    guard self.sessionCacheEpoch == epoch, !Task.isCancelled else { return self.visitorData }
                    if let vd = Self.firstCapture(Self.visitorDataRegex, in: html) {
                        self.visitorData = vd
                        self.visitorDataSessionBound = !authHeaders.isEmpty
                    }
                    if let cv = Self.firstCapture(Self.clientVersionRegex, in: html) {
                        self.liveWebRemixVersion = cv
                    }
                }
            }
            if self.visitorData == nil, self.sessionCacheEpoch == epoch, !Task.isCancelled {
                if let json = try? await post(endpoint: "visitor_id", body: [:], useVisitor: false, authenticated: false),
                   self.sessionCacheEpoch == epoch,
                   let vd = (json["responseContext"] as? [String: Any])?["visitorData"] as? String {
                    self.visitorData = vd
                    self.visitorDataSessionBound = false
                }
            }
            return self.visitorData
        }

        visitorDataTask = task
        let resolved = await task.value
        if sessionCacheEpoch == epoch {
            visitorDataTask = nil
        }
        return resolved
    }

    /// The visitor token, renewed first if it is still the one YouTube refused.
    func visitorData(replacing refused: String?) async -> String? {
        if let refused, visitorData == refused { resetSessionCache() }
        return await ensureVisitorData()
    }

    /// An anonymous visitor token for unauthenticated player clients (`IOS`, `VISIONOS`, `ANDROID_VR`).
    /// Passing a signed-in, cookie-bound `VISITOR_DATA` without cookies causes YouTube to drop or reject streams.
    func anonymousVisitorData(replacing refused: String?) async -> String? {
        if let refused, anonymousVisitorData == refused {
            anonymousVisitorDataTask?.cancel()
            anonymousVisitorDataTask = nil
            anonymousVisitorData = nil
        }
        if let cached = anonymousVisitorData, !cached.isEmpty {
            return cached
        }
        if let inFlight = anonymousVisitorDataTask {
            return await inFlight.value
        }

        let epoch = sessionCacheEpoch
        let task = Task<String?, Never> {
            if let json = try? await post(endpoint: "visitor_id", body: [:], useVisitor: false, authenticated: false),
               self.sessionCacheEpoch == epoch,
               !Task.isCancelled,
               let vd = (json["responseContext"] as? [String: Any])?["visitorData"] as? String,
               !vd.isEmpty {
                self.anonymousVisitorData = vd
            }
            return self.anonymousVisitorData
        }
        anonymousVisitorDataTask = task
        let resolved = await task.value
        if sessionCacheEpoch == epoch {
            anonymousVisitorDataTask = nil
        }
        return resolved
    }

    public func resetSessionCache() {
        sessionCacheEpoch &+= 1
        visitorDataTask?.cancel()
        visitorDataTask = nil
        visitorData = nil
        visitorDataSessionBound = false
        anonymousVisitorDataTask?.cancel()
        anonymousVisitorDataTask = nil
        anonymousVisitorData = nil
    }

    public func adoptSessionScope(_ scope: SessionScope) {
        if let vd = scope.visitorData, !vd.isEmpty {
            sessionCacheEpoch &+= 1
            visitorDataTask?.cancel()
            visitorDataTask = nil
            self.visitorData = vd
            self.visitorDataSessionBound = true
        }
        if let cv = scope.clientVersion, !cv.isEmpty {
            self.liveWebRemixVersion = cv
        }
    }

    // MARK: - Auth & Account Endpoints

    /// Fetches `https://music.youtube.com/` with the provided cookie to inspect `ytcfg`,
    /// verify `LOGGED_IN`, and extract `SESSION_INDEX`, `DELEGATED_SESSION_ID`,
    /// normalized `DATASYNC_ID`, `VISITOR_DATA`, and `INNERTUBE_CLIENT_VERSION`.
    public func fetchSessionScope(cookie: String) async throws -> SessionScope {
        guard let shellURL = URL(string: "https://music.youtube.com/") else {
            throw InnerTubeError.invalidURL
        }
        var req = URLRequest(url: shellURL)
        req.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        if let secret = YouTubeAuthManager.signingSecret(from: cookie) {
            req.setValue(
                YouTubeAuthManager.sapisidHash(secret: secret, origin: YouTubeAuthManager.musicOrigin),
                forHTTPHeaderField: "Authorization"
            )
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw InnerTubeError.httpError(-1, "No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw InnerTubeError.httpError(http.statusCode, String(text.prefix(200)))
        }
        guard let html = String(data: data, encoding: .utf8) else {
            throw InnerTubeError.decodingError("Unable to decode music.youtube.com shell")
        }

        let loggedIn = Self.firstCapture(Self.loggedInRegex, in: html) == "true"
        let clientVersion = Self.firstCapture(Self.clientVersionRegex, in: html)

        guard loggedIn else {
            return SessionScope(
                loggedIn: false,
                authUser: "0",
                pageId: nil,
                dataSyncId: nil,
                visitorData: nil,
                clientVersion: clientVersion
            )
        }

        let authUser = Self.firstCapture(Self.sessionIndexRegex, in: html) ?? "0"
        let pageId = Self.firstCapture(Self.delegatedSessionIdRegex, in: html)
        let rawDataSyncId = Self.firstCapture(Self.dataSyncIdRegex, in: html)
        let dataSyncId = YouTubeAuthManager.normalizeDataSyncId(rawDataSyncId)
        let vd = Self.firstCapture(Self.visitorDataRegex, in: html)

        let scope = SessionScope(
            loggedIn: true,
            authUser: authUser,
            pageId: pageId,
            dataSyncId: dataSyncId,
            visitorData: vd,
            clientVersion: clientVersion
        )
        adoptSessionScope(scope)
        return scope
    }

    /// Queries `/youtubei/v1/account/account_menu` for signed-in account metadata and channels.
    public func accountMenu(session sessionOverride: YouTubeSession? = nil) async throws -> YouTubeAccountMenu {
        let json = try await post(endpoint: "account/account_menu", body: [:], sessionOverride: sessionOverride)
        let effectiveSession: YouTubeSession?
        if let sessionOverride {
            effectiveSession = sessionOverride
        } else {
            effectiveSession = await YouTubeAuthManager.shared.currentSession
        }
        return YouTubeAuthManager.parseAccountMenu(
            json,
            defaultAuthUser: effectiveSession?.authUser ?? "0"
        )
    }

    /// Queries `/youtubei/v1/account/accounts_list` (with `getAccountSwitcherEndpoint` fallback)
    /// to enumerate personal and brand channels (`pageId` + normalized `dataSyncId`).
    public func accountChannels(session sessionOverride: YouTubeSession? = nil) async throws -> [YouTubeChannel] {
        let effectiveSession: YouTubeSession?
        if let sessionOverride {
            effectiveSession = sessionOverride
        } else {
            effectiveSession = await YouTubeAuthManager.shared.currentSession
        }
        let defaultAuthUser = effectiveSession?.authUser ?? "0"

        if let listJSON = try? await post(endpoint: "account/accounts_list", body: [:], sessionOverride: effectiveSession) {
            let channels = YouTubeAuthManager.parseAccountChannels(listJSON, defaultAuthUser: defaultAuthUser)
            if !channels.isEmpty {
                return channels
            }
        }

        // Fallback: youtube.com's own switcher endpoint (prefixed with Google's XSSI guard `)]}'`).
        guard let effectiveSession,
              let switcherURL = URL(string: "\(YouTubeAuthManager.youtubeOrigin)/getAccountSwitcherEndpoint") else {
            return []
        }

        var req = URLRequest(url: switcherURL)
        req.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("\(YouTubeAuthManager.youtubeOrigin)/", forHTTPHeaderField: "Referer")
        let headers = YouTubeAuthManager.authHeaders(for: effectiveSession, origin: YouTubeAuthManager.youtubeOrigin)
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let rawText = String(data: data, encoding: .utf8) else {
            return []
        }

        let stripped: String
        if let range = rawText.range(of: ")]}'") {
            stripped = String(rawText[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            stripped = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard let strippedData = stripped.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: strippedData) as? [String: Any] else {
            return []
        }
        return YouTubeAuthManager.parseAccountChannels(json, defaultAuthUser: defaultAuthUser)
    }

    /// The code YouTube Music knows a language by. It tells the two kinds of Chinese apart by region.
    public static func interfaceLanguage(for language: Locale.Language) -> String {
        let code = language.languageCode?.identifier ?? "en"
        guard code == "zh" else { return code }
        return language.maximalIdentifier.contains("Hant") ? "zh-TW" : "zh-CN"
    }

    // MARK: - Browse & Discovery

    /// The first page of Home, or the one behind a token.
    public func homePage(token: String?) async throws -> (sections: [HomeSection], next: String?) {
        let body = token.map { ["continuation": $0] } ?? ["browseId": "FEmusic_home"]
        let json = try await post(endpoint: "browse", body: body)
        return (InnerTubeParser.parseHomeSections(json), InnerTubeParser.parseHomeContinuation(json))
    }

    public func moods() async throws -> [MoodCategory] {
        let json = try await post(endpoint: "browse", body: ["browseId": "FEmusic_moods_and_genres"])
        return InnerTubeParser.parseMoods(json)
    }

    public func moodSections(_ mood: MoodCategory) async throws -> [HomeSection] {
        var body = ["browseId": mood.browseId]
        body["params"] = mood.params
        return InnerTubeParser.parseMoodSections(try await post(endpoint: "browse", body: body))
    }

    public func explore() async throws -> [HomeSection] {
        let json = try await post(endpoint: "browse", body: ["browseId": "FEmusic_explore"])
        return InnerTubeParser.parseHomeSections(json)
    }

    /// The first page of Liked Music; see `loadRemainingPages(of:onPage:)` for the rest.
    public func likedMusic() async throws -> PlaylistDetail {
        try await browsePlaylist(id: "LM")
    }

    public func userPlaylists() async throws -> [PlaylistSummary] {
        var json = try await post(endpoint: "browse", body: ["browseId": "FEmusic_liked_playlists"])
        var playlists = InnerTubeParser.parseGridPlaylists(json)
        var seenTokens = Set<String>()
        while let token = InnerTubeParser.parseGridContinuationToken(json),
              seenTokens.count < Self.maxPages,
              seenTokens.insert(token).inserted,
              !Task.isCancelled,
              let next = try? await post(endpoint: "browse", body: ["continuation": token]) {
            json = next
            let known = Set(playlists.map(\.id))
            playlists += InnerTubeParser.parseGridPlaylists(json).filter { !known.contains($0.id) }
        }
        return playlists
    }

    /// Follows a playlist's continuation pages, reporting the growing list after each one.
    /// `continuation` is still set on the result when a page could not be loaded.
    public func loadRemainingPages(
        of detail: PlaylistDetail,
        onPage: @Sendable (PlaylistDetail) async -> Void = { _ in }
    ) async -> PlaylistDetail {
        await Self.collectPages(first: detail, onPage: onPage) { token in
            try await self.playlistPage(token: token)
        }
    }

    private func playlistPage(token: String) async throws -> (tracks: [Track], continuation: String?) {
        InnerTubeParser.parsePlaylistContinuation(
            try await post(endpoint: "browse", body: ["continuation": token])
        )
    }

    /// Backstop for a server that never stops handing out tokens (about 10,000 tracks).
    private static let maxPages = 100

    static func collectPages(
        first: PlaylistDetail,
        onPage: @Sendable (PlaylistDetail) async -> Void = { _ in },
        fetch: @Sendable (String) async throws -> (tracks: [Track], continuation: String?)
    ) async -> PlaylistDetail {
        var detail = first
        var seenTokens = Set<String>()
        while let token = detail.continuation,
              seenTokens.count < maxPages,
              seenTokens.insert(token).inserted,
              !Task.isCancelled,
              let page = try? await fetch(token) {
            detail = detail.appending(tracks: page.tracks, continuation: page.continuation)
            await onPage(detail)
        }
        return detail
    }

    /// Loads the first page of a playlist, album or artist.
    public func browsePlaylist(id: String) async throws -> PlaylistDetail {
        let browseId = (id.hasPrefix("VL") || id.hasPrefix("MPREb_") || id.hasPrefix("FEmusic_") || id.hasPrefix("UC"))
            ? id
            : "VL\(id)"
        let json = try await post(endpoint: "browse", body: ["browseId": browseId])
        return InnerTubeParser.parsePlaylistDetail(id: browseId, json: json)
    }

    // MARK: - Search

    public func searchSuggestions(query: String) async throws -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let json = try await post(endpoint: "music/get_search_suggestions", body: ["input": trimmed])
        return InnerTubeParser.parseSearchSuggestions(json)
    }

    public func search(query: String, filter: SearchFilter = .all) async throws -> SearchResults {
        var body: [String: Any] = ["query": query]
        if let params = filter.innertubeParams {
            body["params"] = params
        }
        let json = try await post(endpoint: "search", body: body)
        return InnerTubeParser.parseSearchResults(json)
    }

    /// A signed-out song search in a fixed language. `search` answers in the device's language,
    /// which renames artists and so can't be compared with another service's names.
    public func searchSongs(query: String, language: String = "en") async throws -> [Track] {
        var body: [String: Any] = ["query": query]
        body["params"] = SearchFilter.songs.innertubeParams
        // Signed out and without visitor data, so nothing is read from the Keychain.
        let json = try await post(endpoint: "search", body: body, useVisitor: false, authenticated: false, language: language)
        return InnerTubeParser.parseSearchResults(json).tracks
    }

    // MARK: - Queue / Next / Lyrics / Like

    public func nextQueue(videoId: String, playlistId: String? = nil) async throws -> (tracks: [Track], lyricsBrowseId: String?) {
        if videoId.hasPrefix(LocalFiles.idPrefix) { return ([], nil) }
        var body: [String: Any] = [
            "videoId": videoId,
            "isAudioOnly": true
        ]
        if let playlistId, !playlistId.isEmpty {
            body["playlistId"] = playlistId
        }
        let json = try await post(endpoint: "next", body: body)
        return InnerTubeParser.parseNextQueue(json)
    }

    public func fetchYouTubeLyrics(browseId: String) async throws -> String? {
        let json = try await post(endpoint: "browse", body: ["browseId": browseId])
        return InnerTubeParser.parseLyricsText(json)
    }

    public func setLikeStatus(videoId: String, status: LikeStatus) async throws {
        let endpoint: String
        switch status {
        case .like: endpoint = "like/like"
        case .dislike: endpoint = "like/dislike"
        case .indifferent: endpoint = "like/removelike"
        }
        _ = try await post(endpoint: endpoint, body: ["target": ["videoId": videoId]])
    }

    // MARK: - Core HTTP

    func post(
        endpoint: String,
        body: [String: Any],
        useVisitor: Bool = true,
        sessionOverride: YouTubeSession? = nil,
        authenticated: Bool = true,
        language: String? = nil
    ) async throws -> [String: Any] {
        guard let url = URL(string: "\(musicBase)/\(endpoint)?prettyPrint=false") else {
            throw InnerTubeError.invalidURL
        }

        let activeSession: YouTubeSession?
        if let sessionOverride {
            activeSession = sessionOverride
        } else if authenticated {
            activeSession = await YouTubeAuthManager.shared.currentSession
        } else {
            activeSession = nil
        }

        let vd = useVisitor ? await ensureVisitorData() : nil
        let authHeaders: [String: String]
        if authenticated, let activeSession {
            authHeaders = YouTubeAuthManager.authHeaders(for: activeSession, origin: YouTubeAuthManager.musicOrigin)
        } else {
            authHeaders = [:]
        }

        var context = PlayerClient.webRemix.contextDictionary(
            hl: language ?? Self.interfaceLanguage(for: Locale.current.language),
            gl: Locale.current.region?.identifier ?? "US",
            visitorData: vd
        )
        if let liveWebRemixVersion,
           var clientDict = context["client"] as? [String: Any] {
            clientDict["clientVersion"] = liveWebRemixVersion
            context["client"] = clientDict
        }
        if authenticated,
           let normalizedSyncId = YouTubeAuthManager.normalizeDataSyncId(activeSession?.dataSyncId),
           var userDict = context["user"] as? [String: Any] {
            userDict["onBehalfOfUser"] = normalizedSyncId
            context["user"] = userDict
        }
        context["request"] = ["useSsl": true]

        var fullBody = body
        fullBody["context"] = context

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: fullBody)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue(PlayerClient.webRemix.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(YouTubeAuthManager.musicOrigin, forHTTPHeaderField: "Origin")
        request.setValue("\(YouTubeAuthManager.musicOrigin)/", forHTTPHeaderField: "Referer")
        request.setValue(PlayerClient.webRemix.clientId, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(liveWebRemixVersion ?? PlayerClient.webRemix.clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        if let vd {
            request.setValue(vd, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        for (k, v) in authHeaders {
            request.setValue(v, forHTTPHeaderField: k)
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw InnerTubeError.httpError(-1, "No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw InnerTubeError.httpError(http.statusCode, String(text.prefix(200)))
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InnerTubeError.decodingError("Top-level JSON is not a dictionary")
        }
        if useVisitor, !visitorDataSessionBound && self.visitorData == nil,
           let extracted = (json["responseContext"] as? [String: Any])?["visitorData"] as? String {
            self.visitorData = extracted
        }
        return json
    }

    private static func firstCapture(_ regex: NSRegularExpression?, in text: String) -> String? {
        guard let regex,
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }
}
