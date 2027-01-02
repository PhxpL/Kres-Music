import CryptoKit
import Foundation
import Network
import os

/// Configuration for a Subsonic / OpenSubsonic / Navidrome server.
public struct SubsonicServerConfig: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var baseURL: String
    public var username: String
    public var password: String

    public init(
        id: String = "default",
        name: String = "My Music Server",
        baseURL: String,
        username: String,
        password: String
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        self.password = password
    }

    public var isValid: Bool {
        guard let url = URL(string: baseURL),
              let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(), !host.isEmpty else { return false }
        guard scheme == "https" || (scheme == "http" && Self.isPrivateOrLocalHost(host)) else { return false }
        return !username.isEmpty && !password.isEmpty
    }

    public static func isPrivateOrLocalHost(_ host: String) -> Bool {
        var lower = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("["), lower.hasSuffix("]") {
            lower = String(lower.dropFirst().dropLast())
        }
        if lower == "localhost" || lower == "::1" || lower.hasSuffix(".local") {
            return true
        }
        guard let ipv4 = IPv4Address(lower) else { return false }
        let bytes = Array(ipv4.rawValue)
        guard bytes.count == 4 else { return false }
        // Loopback 127.0.0.0/8, RFC 1918 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, link-local 169.254.0.0/16.
        return bytes[0] == 127
            || bytes[0] == 10
            || (bytes[0] == 172 && (16...31).contains(bytes[1]))
            || (bytes[0] == 192 && bytes[1] == 168)
            || (bytes[0] == 169 && bytes[1] == 254)
    }
}

/// Persists Subsonic server credentials in KresMusic's 0600 Application Support credential store.
public enum SubsonicStore {
    private static let accountKey = "subsonic.server.v1"

    public static func load() -> SubsonicServerConfig? {
        KeychainStore.load(SubsonicServerConfig.self, forAccount: accountKey)
    }

    public static func save(_ config: SubsonicServerConfig) {
        KeychainStore.save(config, forAccount: accountKey)
    }

    public static func clear() {
        KeychainStore.delete(forAccount: accountKey)
    }
}

/// In-memory registry mapping `subsonic:<serverId>:<songId>` track IDs to authenticated stream URLs,
/// mirroring `LocalFiles` so `DualDeckAudioEngine` plays Subsonic tracks with zero changes.
public enum SubsonicFiles {
    public static let idPrefix = "subsonic:"

    private static let urls = OSAllocatedUnfairLock(initialState: [String: URL]())

    public static func trackId(serverId: String, songId: String) -> String {
        "\(idPrefix)\(serverId):\(songId)"
    }

    public static func register(_ mapping: [String: URL]) {
        urls.withLock { $0.merge(mapping) { _, new in new } }
    }

    public static func url(for trackId: String) -> URL? {
        urls.withLock { $0[trackId] }
    }

    public static func clear() {
        urls.withLock { $0.removeAll() }
    }
}

public extension Track {
    /// From a user-configured Subsonic / Navidrome server (never sent to YouTube).
    var isSubsonicTrack: Bool { id.hasPrefix(SubsonicFiles.idPrefix) }
}

public extension StreamAsset {
    var isSubsonicTrack: Bool { videoId.hasPrefix(SubsonicFiles.idPrefix) }
}

public struct SubsonicAlbum: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let artist: String
    public let songCount: Int
    public let coverArtURL: URL?
}

public struct SubsonicPlaylist: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let songCount: Int
    public let coverArtURL: URL?
}

public enum SubsonicError: LocalizedError, Sendable {
    case invalidURL
    case serverError(code: Int, message: String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return String(localized: "Invalid server URL.")
        case .serverError(let code, let message):
            return "\(message) (code \(code))"
        case .invalidResponse:
            return String(localized: "Unexpected response from Subsonic server.")
        }
    }
}

/// OpenSubsonic / Subsonic REST API v1.16.1 client using salted MD5 token authentication.
public enum SubsonicClient {
    public static let apiVersion = "1.16.1"
    public static let clientName = "KresMusic"
    private static let session = ProxiedSession()

    /// Computes Subsonic salted MD5 auth token: `md5(password + salt)` as lowercase hex.
    public static func md5Token(password: String, salt: String) -> String {
        let digest = Insecure.MD5.hash(data: Data((password + salt).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func buildEndpointURL(
        config: SubsonicServerConfig,
        endpoint: String,
        extraQuery: [URLQueryItem] = [],
        salt: String? = nil
    ) throws -> URL {
        let trimmedBase = config.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard var components = URLComponents(string: "\(trimmedBase)/rest/\(endpoint)") else {
            throw SubsonicError.invalidURL
        }
        let actualSalt = salt ?? String(UUID().uuidString.prefix(12)).lowercased()
        let token = md5Token(password: config.password, salt: actualSalt)
        var items: [URLQueryItem] = [
            URLQueryItem(name: "u", value: config.username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: actualSalt),
            URLQueryItem(name: "v", value: apiVersion),
            URLQueryItem(name: "c", value: clientName),
            URLQueryItem(name: "f", value: "json")
        ]
        items.append(contentsOf: extraQuery)
        components.queryItems = items
        guard let url = components.url else { throw SubsonicError.invalidURL }
        return url
    }

    public static func streamURL(config: SubsonicServerConfig, songId: String, maxBitrate: Int = 0) -> URL? {
        var query = [URLQueryItem(name: "id", value: songId)]
        if maxBitrate > 0 {
            query.append(URLQueryItem(name: "maxBitRate", value: String(maxBitrate)))
        }
        return try? buildEndpointURL(
            config: config,
            endpoint: "stream",
            extraQuery: query
        )
    }

    public static func coverArtURL(config: SubsonicServerConfig, coverArtId: String?, size: Int = 512) -> URL? {
        guard let coverArtId, !coverArtId.isEmpty else { return nil }
        return try? buildEndpointURL(
            config: config,
            endpoint: "getCoverArt",
            extraQuery: [
                URLQueryItem(name: "id", value: coverArtId),
                URLQueryItem(name: "size", value: String(size))
            ]
        )
    }

    public static func ping(config: SubsonicServerConfig) async throws -> String {
        let url = try buildEndpointURL(config: config, endpoint: "ping")
        let (data, _) = try await session.data(from: url)
        let response = try decodeEnvelope(data)
        return response.serverVersion ?? response.version ?? "Subsonic"
    }

    public static func recentAlbums(config: SubsonicServerConfig, size: Int = 24) async throws -> [SubsonicAlbum] {
        let url = try buildEndpointURL(
            config: config,
            endpoint: "getAlbumList2",
            extraQuery: [
                URLQueryItem(name: "type", value: "newest"),
                URLQueryItem(name: "size", value: String(size))
            ]
        )
        let (data, _) = try await session.data(from: url)
        return try decodeAlbums(data, config: config)
    }

    public static func albumTracks(config: SubsonicServerConfig, albumId: String) async throws -> [Track] {
        let url = try buildEndpointURL(
            config: config,
            endpoint: "getAlbum",
            extraQuery: [URLQueryItem(name: "id", value: albumId)]
        )
        let (data, _) = try await session.data(from: url)
        let envelope = try decodeEnvelope(data)
        let songs = envelope.album?.song ?? []
        return makeTracks(from: songs, config: config)
    }

    public static func playlists(config: SubsonicServerConfig) async throws -> [SubsonicPlaylist] {
        let url = try buildEndpointURL(config: config, endpoint: "getPlaylists")
        let (data, _) = try await session.data(from: url)
        return try decodePlaylists(data, config: config)
    }

    public static func playlistTracks(config: SubsonicServerConfig, playlistId: String) async throws -> [Track] {
        let url = try buildEndpointURL(
            config: config,
            endpoint: "getPlaylist",
            extraQuery: [URLQueryItem(name: "id", value: playlistId)]
        )
        let (data, _) = try await session.data(from: url)
        let envelope = try decodeEnvelope(data)
        let songs = envelope.playlist?.entry ?? []
        return makeTracks(from: songs, config: config)
    }

    public static func search(config: SubsonicServerConfig, query: String, songCount: Int = 15) async throws -> [Track] {
        let url = try buildEndpointURL(
            config: config,
            endpoint: "search3",
            extraQuery: [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "songCount", value: String(songCount)),
                URLQueryItem(name: "albumCount", value: "0"),
                URLQueryItem(name: "artistCount", value: "0")
            ]
        )
        let (data, _) = try await session.data(from: url)
        return try decodeSearchTracks(data, config: config)
    }

    // MARK: - Decoding Helpers (Internal for Unit Tests)

    static func decodeEnvelope(_ data: Data) throws -> SubsonicResponseBody {
        let root = try JSONDecoder().decode(SubsonicRoot.self, from: data)
        let body = root.subsonicResponse
        if body.status.lowercased() != "ok" {
            let code = body.error?.code ?? -1
            let message = body.error?.message ?? "Server error"
            throw SubsonicError.serverError(code: code, message: message)
        }
        return body
    }

    static func decodeAlbums(_ data: Data, config: SubsonicServerConfig) throws -> [SubsonicAlbum] {
        let body = try decodeEnvelope(data)
        let list = body.albumList2?.album ?? []
        return list.map { item in
            SubsonicAlbum(
                id: item.id,
                name: item.name ?? item.title ?? "Untitled Album",
                artist: item.artist ?? "Unknown Artist",
                songCount: item.songCount ?? 0,
                coverArtURL: coverArtURL(config: config, coverArtId: item.coverArt)
            )
        }
    }

    static func decodePlaylists(_ data: Data, config: SubsonicServerConfig) throws -> [SubsonicPlaylist] {
        let body = try decodeEnvelope(data)
        let list = body.playlists?.playlist ?? []
        return list.map { item in
            SubsonicPlaylist(
                id: item.id,
                name: item.name,
                songCount: item.songCount ?? 0,
                coverArtURL: coverArtURL(config: config, coverArtId: item.coverArt)
            )
        }
    }

    static func decodeSearchTracks(_ data: Data, config: SubsonicServerConfig) throws -> [Track] {
        let body = try decodeEnvelope(data)
        let songs = body.searchResult3?.song ?? []
        return makeTracks(from: songs, config: config)
    }

    private static func makeTracks(from songs: [SubsonicSongDTO], config: SubsonicServerConfig) -> [Track] {
        var streamMap: [String: URL] = [:]
        let tracks: [Track] = songs.map { dto in
            let id = SubsonicFiles.trackId(serverId: config.id, songId: dto.id)
            if let url = streamURL(config: config, songId: dto.id) {
                streamMap[id] = url
            }
            let artistName = dto.artist ?? "Unknown Artist"
            let albumRef = dto.album.map { AlbumRef(id: dto.albumId, name: $0) }
            let artURL = coverArtURL(config: config, coverArtId: dto.coverArt)
            return Track(
                id: id,
                title: dto.title,
                artists: [ArtistRef(id: dto.artistId, name: artistName)],
                album: albumRef,
                durationSeconds: dto.duration.map(TimeInterval.init),
                artworkURL: artURL,
                isExplicit: dto.explicitStatus?.lowercased() == "explicit"
            )
        }
        if !streamMap.isEmpty {
            SubsonicFiles.register(streamMap)
        }
        return tracks
    }
}

// MARK: - Subsonic JSON DTOs

private struct SubsonicRoot: Decodable {
    let subsonicResponse: SubsonicResponseBody

    private enum CodingKeys: String, CodingKey {
        case subsonicResponse = "subsonic-response"
    }
}

struct SubsonicResponseBody: Decodable {
    let status: String
    let version: String?
    let serverVersion: String?
    let error: SubsonicAPIErrorDTO?
    let albumList2: SubsonicAlbumListDTO?
    let album: SubsonicAlbumDetailDTO?
    let playlists: SubsonicPlaylistsDTO?
    let playlist: SubsonicPlaylistDetailDTO?
    let searchResult3: SubsonicSearchResult3DTO?
}

struct SubsonicAPIErrorDTO: Decodable {
    let code: Int
    let message: String
}

struct SubsonicAlbumListDTO: Decodable {
    let album: [SubsonicAlbumDTO]?
}

struct SubsonicAlbumDTO: Decodable {
    let id: String
    let name: String?
    let title: String?
    let artist: String?
    let songCount: Int?
    let coverArt: String?
}

struct SubsonicAlbumDetailDTO: Decodable {
    let song: [SubsonicSongDTO]?
}

struct SubsonicPlaylistsDTO: Decodable {
    let playlist: [SubsonicPlaylistDTO]?
}

struct SubsonicPlaylistDTO: Decodable {
    let id: String
    let name: String
    let songCount: Int?
    let coverArt: String?
}

struct SubsonicPlaylistDetailDTO: Decodable {
    let entry: [SubsonicSongDTO]?
}

struct SubsonicSearchResult3DTO: Decodable {
    let song: [SubsonicSongDTO]?
}

struct SubsonicSongDTO: Decodable {
    let id: String
    let title: String
    let artist: String?
    let artistId: String?
    let album: String?
    let albumId: String?
    let duration: Int?
    let coverArt: String?
    let explicitStatus: String?
}
