import Foundation
import os

private let spotifyAuthLog = Logger(subsystem: "com.kresmusic.player", category: "SpotifyAuthManager")

public struct SpotifyPlaylistItem: Sendable, Codable, Equatable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let trackCount: Int
    public let artworkURL: URL?

    public init(id: String, name: String, trackCount: Int, artworkURL: URL? = nil) {
        self.id = id
        self.name = name
        self.trackCount = trackCount
        self.artworkURL = artworkURL
    }
}

public struct SpotifyAuthSnapshot: Sendable, Codable, Equatable {
    public let isConnected: Bool
    public let displayName: String?

    public init(isConnected: Bool, displayName: String?) {
        self.isConnected = isConnected
        self.displayName = displayName
    }
}

public enum SpotifyAuthError: Error, Equatable, LocalizedError {
    case invalidToken
    case notConnected
    case invalidPlaylistID
    case tokenExchangeFailed(Int?)
    case requestFailed(Int)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidToken:
            return String(localized: "That doesn't look like a valid Spotify sp_dc token.")
        case .notConnected:
            return String(localized: "Connect Spotify first to load your library.")
        case .invalidPlaylistID:
            return String(localized: "That Spotify playlist ID is invalid.")
        case .tokenExchangeFailed(let status):
            if let status {
                return String(localized: "Could not start a Spotify session (HTTP \(status)). Check your sp_dc token.")
            }
            return String(localized: "Could not start a Spotify session. Check your sp_dc token.")
        case .requestFailed(let status):
            return String(localized: "Spotify refused the request (HTTP \(status)). Try again in a minute.")
        case .invalidResponse:
            return String(localized: "Spotify returned an unexpected response.")
        }
    }
}

/// Manages optional Spotify connection using the `sp_dc` cookie stored in `KeychainStore`.
/// Short-lived bearer access tokens live in memory only and are wiped immediately on sign-out.
public actor SpotifyAuthManager {
    public static let shared = SpotifyAuthManager()
    public static let spDcAccountKey = "rush.spotify.spDc"

    public typealias Load = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public struct CredentialStore: Sendable {
        public var load: @Sendable () -> String?
        public var save: @Sendable (String) -> Void
        public var delete: @Sendable () -> Void

        public init(
            load: @escaping @Sendable () -> String?,
            save: @escaping @Sendable (String) -> Void,
            delete: @escaping @Sendable () -> Void
        ) {
            self.load = load
            self.save = save
            self.delete = delete
        }

        public static let keychain = CredentialStore(
            load: { KeychainStore.loadString(forAccount: SpotifyAuthManager.spDcAccountKey) },
            save: { KeychainStore.saveString($0, forAccount: SpotifyAuthManager.spDcAccountKey) },
            delete: { KeychainStore.delete(forAccount: SpotifyAuthManager.spDcAccountKey) }
        )
    }

    private static let tokenEndpoint = URL(
        string: "https://open.spotify.com/get_access_token?reason=transport&productType=web_player"
    )!
    private static let apiBase = "https://api.spotify.com/v1"
    private static let browserUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"

    private static let maxPlaylistPages = 20
    private static let maxTrackPages = 100

    private let load: Load
    private let store: CredentialStore

    // In-memory only: never persisted to disk or UserDefaults.
    private var accessToken: String?
    private var tokenExpiry: Date?
    private var displayName: String?

    public init(load: Load? = nil, store: CredentialStore = .keychain) {
        self.load = load ?? { try await ProxiedSession.shared.data(for: $0) }
        self.store = store
    }

    // MARK: - Token Hygiene

    /// Strips surrounding whitespace and optional `sp_dc=` prefix, rejects CR/LF, control chars, or empty input.
    public static func sanitizeSpDc(_ raw: String) -> String? {
        guard !raw.contains("\r"), !raw.contains("\n") else { return nil }
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("sp_dc=") {
            value = String(value.dropFirst("sp_dc=".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let semi = value.firstIndex(of: ";") {
            value = String(value[..<semi]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !value.isEmpty,
              !value.contains(where: { $0.isWhitespace || ($0.isASCII && ($0.asciiValue ?? 0) < 0x20) })
        else {
            return nil
        }
        return value
    }

    /// Ensures captured cookies come strictly from `spotify.com` or a subdomain (never e.g. `evilspotify.com`).
    public static func isTrustedCookieDomain(_ domain: String) -> Bool {
        let normalized = domain
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return normalized == "spotify.com" || normalized.hasSuffix(".spotify.com")
    }

    // MARK: - Session Lifecycle

    public func snapshot() -> SpotifyAuthSnapshot {
        let connected = storedSpDc() != nil
        if !connected {
            return SpotifyAuthSnapshot(isConnected: false, displayName: nil)
        }
        return SpotifyAuthSnapshot(isConnected: true, displayName: displayName)
    }

    @discardableResult
    public func connect(spDc raw: String) async throws -> SpotifyAuthSnapshot {
        guard let clean = Self.sanitizeSpDc(raw) else {
            throw SpotifyAuthError.invalidToken
        }

        // Exchange first so invalid cookies never overwrite an existing session.
        let token = try await exchangeToken(spDc: clean)
        store.save(clean)
        accessToken = token.value
        tokenExpiry = token.expiry
        displayName = try? await fetchDisplayName(bearer: token.value)
        return SpotifyAuthSnapshot(isConnected: true, displayName: displayName)
    }

    public func signOut() {
        store.delete()
        accessToken = nil
        tokenExpiry = nil
        displayName = nil
    }

    // MARK: - Library API

    public func playlists() async throws -> [SpotifyPlaylistItem] {
        guard let firstURL = URL(string: "\(Self.apiBase)/me/playlists?limit=50") else {
            throw SpotifyAuthError.invalidResponse
        }
        var items: [SpotifyPlaylistItem] = []
        var nextURL: URL? = firstURL
        var pages = 0

        while let url = nextURL, pages < Self.maxPlaylistPages {
            pages += 1
            let data = try await authorizedGet(url)
            let page = try Self.decodePlaylists(from: data)
            items.append(contentsOf: page.items)
            nextURL = page.next
        }
        return items
    }

    public func playlistTracks(id: String) async throws -> [ImportedTrack] {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.count <= 64,
              trimmed.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              let firstURL = URL(string: "\(Self.apiBase)/playlists/\(trimmed)/tracks?limit=100")
        else {
            throw SpotifyAuthError.invalidPlaylistID
        }
        return try await fetchPagedTracks(startingAt: firstURL)
    }

    public func likedTracks() async throws -> [ImportedTrack] {
        guard let firstURL = URL(string: "\(Self.apiBase)/me/tracks?limit=50") else {
            throw SpotifyAuthError.invalidResponse
        }
        return try await fetchPagedTracks(startingAt: firstURL)
    }

    // MARK: - Internal Helpers

    private func storedSpDc() -> String? {
        guard let raw = store.load() else { return nil }
        return Self.sanitizeSpDc(raw)
    }

    private func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard let spDc = storedSpDc() else {
            throw SpotifyAuthError.notConnected
        }
        if !forceRefresh,
           let token = accessToken,
           let expiry = tokenExpiry,
           Date() < expiry.addingTimeInterval(-30) {
            return token
        }
        let exchanged = try await exchangeToken(spDc: spDc)
        accessToken = exchanged.value
        tokenExpiry = exchanged.expiry
        return exchanged.value
    }

    private func exchangeToken(spDc: String) async throws -> (value: String, expiry: Date) {
        var request = URLRequest(url: Self.tokenEndpoint)
        request.setValue("sp_dc=\(spDc)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await load(request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if let status, status != 200 {
            throw SpotifyAuthError.tokenExchangeFailed(status)
        }
        let decoded: TokenResponse
        do {
            decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        } catch {
            spotifyAuthLog.debug("Spotify token decode failed: \(error.localizedDescription, privacy: .public)")
            throw SpotifyAuthError.tokenExchangeFailed(status)
        }
        guard decoded.isAnonymous != true,
              let value = decoded.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty
        else {
            throw SpotifyAuthError.tokenExchangeFailed(status)
        }
        let expiry: Date
        if let ms = decoded.accessTokenExpirationTimestampMs, ms > 0 {
            expiry = Date(timeIntervalSince1970: TimeInterval(ms) / 1000.0)
        } else {
            expiry = Date().addingTimeInterval(300)
        }
        return (value, expiry)
    }

    private func fetchDisplayName(bearer: String) async throws -> String? {
        guard let url = URL(string: "\(Self.apiBase)/me") else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await load(request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            return nil
        }
        let profile = try JSONDecoder().decode(ProfileResponse.self, from: data)
        let name = profile.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (name?.isEmpty == false) ? name : profile.id
    }

    private func authorizedGet(_ url: URL) async throws -> Data {
        let token = try await validAccessToken()
        let first = try await performAuthorizedGet(url, bearer: token)
        if first.status == 401 {
            accessToken = nil
            tokenExpiry = nil
            let refreshed = try await validAccessToken(forceRefresh: true)
            let retry = try await performAuthorizedGet(url, bearer: refreshed)
            guard retry.status == 200 else {
                throw SpotifyAuthError.requestFailed(retry.status)
            }
            return retry.data
        }
        guard first.status == 200 else {
            throw SpotifyAuthError.requestFailed(first.status)
        }
        return first.data
    }

    private func performAuthorizedGet(_ url: URL, bearer: String) async throws -> (data: Data, status: Int) {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await load(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        return (data, status)
    }

    private func fetchPagedTracks(startingAt firstURL: URL) async throws -> [ImportedTrack] {
        var tracks: [ImportedTrack] = []
        var nextURL: URL? = firstURL
        var pages = 0

        while let url = nextURL, pages < Self.maxTrackPages {
            pages += 1
            let data = try await authorizedGet(url)
            let page = try Self.decodeTracks(from: data)
            tracks.append(contentsOf: page.tracks)
            nextURL = page.next
        }
        return tracks
    }

    // MARK: - Decoding

    static func decodePlaylists(from data: Data) throws -> (items: [SpotifyPlaylistItem], next: URL?) {
        let page: PlaylistsPage
        do {
            page = try JSONDecoder().decode(PlaylistsPage.self, from: data)
        } catch {
            throw SpotifyAuthError.invalidResponse
        }
        let items = page.items.compactMap { raw -> SpotifyPlaylistItem? in
            guard let id = raw.id, !id.isEmpty, let name = raw.name else { return nil }
            let art = raw.images?.first?.url.flatMap { URL(string: $0) }
            return SpotifyPlaylistItem(
                id: id,
                name: name,
                trackCount: raw.tracks?.total ?? 0,
                artworkURL: art
            )
        }
        return (items, validatedNextURL(page.next))
    }

    static func decodeTracks(from data: Data) throws -> (tracks: [ImportedTrack], next: URL?) {
        let page: TracksPage
        do {
            page = try JSONDecoder().decode(TracksPage.self, from: data)
        } catch {
            throw SpotifyAuthError.invalidResponse
        }
        let tracks = page.items.compactMap { item -> ImportedTrack? in
            guard let track = item.track, let title = track.name, !title.isEmpty else { return nil }
            let artist = (track.artists ?? [])
                .compactMap(\.name)
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            let duration = track.durationMs.flatMap { $0 > 0 ? TimeInterval($0) / 1000.0 : nil }
            let isrc = track.externalIds?.isrc.flatMap { $0.isEmpty ? nil : $0 }
            return ImportedTrack(
                title: title,
                artist: artist,
                album: track.album?.name ?? "",
                durationSeconds: duration,
                isExplicit: track.explicit ?? false,
                isrc: isrc
            )
        }
        return (tracks, validatedNextURL(page.next))
    }

    /// Ensures bearer tokens are only ever forwarded to `https://api.spotify.com`.
    private static func validatedNextURL(_ raw: String?) -> URL? {
        guard let raw,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "api.spotify.com"
        else {
            return nil
        }
        return url
    }

    // MARK: - Wire Models

    private struct TokenResponse: Decodable {
        let accessToken: String?
        let accessTokenExpirationTimestampMs: Int64?
        let isAnonymous: Bool?
    }

    private struct ProfileResponse: Decodable {
        let id: String?
        let displayName: String?

        enum CodingKeys: String, CodingKey {
            case id
            case displayName = "display_name"
        }
    }

    private struct PlaylistsPage: Decodable {
        let items: [RawPlaylist]
        let next: String?
    }

    private struct RawPlaylist: Decodable {
        let id: String?
        let name: String?
        let tracks: RawTracksRef?
        let images: [RawImage]?
    }

    private struct RawTracksRef: Decodable {
        let total: Int?
    }

    private struct RawImage: Decodable {
        let url: String?
    }

    private struct TracksPage: Decodable {
        let items: [RawTrackItem]
        let next: String?
    }

    private struct RawTrackItem: Decodable {
        let track: RawTrack?
    }

    private struct RawTrack: Decodable {
        let name: String?
        let artists: [RawArtist]?
        let album: RawAlbum?
        let durationMs: Int?
        let explicit: Bool?
        let externalIds: RawExternalIDs?

        enum CodingKeys: String, CodingKey {
            case name, artists, album, explicit
            case durationMs = "duration_ms"
            case externalIds = "external_ids"
        }
    }

    private struct RawArtist: Decodable {
        let name: String?
    }

    private struct RawAlbum: Decodable {
        let name: String?
    }

    private struct RawExternalIDs: Decodable {
        let isrc: String?
    }
}
