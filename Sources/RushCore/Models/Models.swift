import Foundation

public enum LikeStatus: String, Sendable, Codable, Hashable {
    case like = "LIKE"
    case dislike = "DISLIKE"
    case indifferent = "INDIFFERENT"
}

public enum RepeatMode: String, Sendable, Codable, CaseIterable, Hashable {
    case off
    case all
    case one
}

public enum AudioQuality: String, Sendable, Codable, CaseIterable, Hashable {
    case high
    case medium
    case low

    public var maxBitrateKbps: Int {
        switch self {
        case .high: return Int.max
        case .medium: return 160
        case .low: return 96
        }
    }

    public var label: String {
        switch self {
        case .high: return "High (Up to 256 kbps AAC)"
        case .medium: return "Medium (128 kbps)"
        case .low: return "Data Saver (64–96 kbps)"
        }
    }
}

public struct ArtistRef: Sendable, Codable, Hashable, Identifiable {
    public let id: String?
    public let name: String

    public init(id: String? = nil, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AlbumRef: Sendable, Codable, Hashable, Identifiable {
    public let id: String?
    public let name: String

    public init(id: String? = nil, name: String) {
        self.id = id
        self.name = name
    }
}

public struct Track: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let artists: [ArtistRef]
    public let album: AlbumRef?
    public let durationSeconds: TimeInterval?
    public let artworkURL: URL?
    public let isExplicit: Bool
    public let setVideoId: String?

    public init(
        id: String,
        title: String,
        artists: [ArtistRef] = [],
        album: AlbumRef? = nil,
        durationSeconds: TimeInterval? = nil,
        artworkURL: URL? = nil,
        isExplicit: Bool = false,
        setVideoId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artists = artists
        self.album = album
        self.durationSeconds = durationSeconds
        self.artworkURL = artworkURL
        self.isExplicit = isExplicit
        self.setVideoId = setVideoId
    }

    public var artistDisplay: String {
        let joined = artists.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
        return joined.isEmpty ? "Unknown Artist" : joined
    }

    public var highResArtworkURL: URL? {
        ArtworkURLHelper.upgrade(artworkURL, size: 1200)
    }

    public var mediumArtworkURL: URL? {
        ArtworkURLHelper.upgrade(artworkURL, size: 300)
    }
}

public struct PlaylistSummary: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let artworkURL: URL?
    public let isAlbum: Bool
    public let browseId: String

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        artworkURL: URL? = nil,
        isAlbum: Bool = false,
        browseId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.artworkURL = artworkURL
        self.isAlbum = isAlbum
        self.browseId = browseId ?? id
    }

    public var highResArtworkURL: URL? {
        ArtworkURLHelper.upgrade(artworkURL, size: 1200)
    }
}

public struct PlaylistDetail: Sendable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let descriptionText: String?
    public let artworkURL: URL?
    public let tracks: [Track]
    public let continuation: String?
    public let isEditable: Bool

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        descriptionText: String? = nil,
        artworkURL: URL? = nil,
        tracks: [Track] = [],
        continuation: String? = nil,
        isEditable: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.descriptionText = descriptionText
        self.artworkURL = artworkURL
        self.tracks = tracks
        self.continuation = continuation
        self.isEditable = isEditable
    }
}

public enum HomeItem: Sendable, Hashable, Identifiable {
    case track(Track)
    case playlist(PlaylistSummary)

    public var id: String {
        switch self {
        case .track(let t): return "track-\(t.id)"
        case .playlist(let p): return "playlist-\(p.id)"
        }
    }

    public var title: String {
        switch self {
        case .track(let t): return t.title
        case .playlist(let p): return p.title
        }
    }

    public var subtitle: String {
        switch self {
        case .track(let t): return t.artistDisplay
        case .playlist(let p): return p.subtitle ?? (p.isAlbum ? "Album" : "Playlist")
        }
    }

    public var artworkURL: URL? {
        switch self {
        case .track(let t): return t.highResArtworkURL
        case .playlist(let p): return p.highResArtworkURL
        }
    }
}

public struct HomeSection: Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let items: [HomeItem]

    public init(id: String = UUID().uuidString, title: String, items: [HomeItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

public struct SearchResults: Sendable, Hashable {
    public let tracks: [Track]
    public let albums: [PlaylistSummary]
    public let playlists: [PlaylistSummary]
    public let artists: [PlaylistSummary]

    public init(
        tracks: [Track] = [],
        albums: [PlaylistSummary] = [],
        playlists: [PlaylistSummary] = [],
        artists: [PlaylistSummary] = []
    ) {
        self.tracks = tracks
        self.albums = albums
        self.playlists = playlists
        self.artists = artists
    }

    public var isEmpty: Bool {
        tracks.isEmpty && albums.isEmpty && playlists.isEmpty && artists.isEmpty
    }
}

public struct StreamAsset: Sendable, Hashable {
    public let videoId: String
    public let url: URL
    public let mimeType: String
    public let bitrateKbps: Int
    public let loudnessDb: Double?
    public let clientName: String
    public let mediaHeaders: [String: String]
    public let expiresAt: Date
    public let isHLS: Bool

    public init(
        videoId: String,
        url: URL,
        mimeType: String,
        bitrateKbps: Int,
        loudnessDb: Double?,
        clientName: String,
        mediaHeaders: [String: String],
        expiresAt: Date = Date().addingTimeInterval(5 * 3600),
        isHLS: Bool = false
    ) {
        self.videoId = videoId
        self.url = url
        self.mimeType = mimeType
        self.bitrateKbps = bitrateKbps
        self.loudnessDb = loudnessDb
        self.clientName = clientName
        self.mediaHeaders = mediaHeaders
        self.expiresAt = expiresAt
        self.isHLS = isHLS
    }
}

public enum ArtworkURLHelper {
    private static let whRegex = try! NSRegularExpression(pattern: #"=w\d+-h\d+[^/\s]*"#)
    private static let sRegex = try! NSRegularExpression(pattern: #"=s\d+[^/\s]*"#)

    public static func upgrade(_ url: URL?, size: Int = 600) -> URL? {
        guard let url else { return nil }
        let s = url.absoluteString
        if s.contains("lh3.googleusercontent.com") || s.contains("yt3.ggpht.com") {
            let fullRange = NSRange(s.startIndex..., in: s)
            if let match = whRegex.firstMatch(in: s, range: fullRange),
               let range = Range(match.range, in: s) {
                var replaced = s
                replaced.replaceSubrange(range, with: "=w\(size)-h\(size)-l90-rj")
                return URL(string: replaced) ?? url
            }
            if let match = sRegex.firstMatch(in: s, range: fullRange),
               let range = Range(match.range, in: s) {
                var replaced = s
                replaced.replaceSubrange(range, with: "=s\(size)-c")
                return URL(string: replaced) ?? url
            }
        }
        if s.contains("i.ytimg.com/vi/") {
            for variant in ["hqdefault.jpg", "mqdefault.jpg", "default.jpg"] {
                if s.contains(variant),
                   let hq = URL(string: s.replacingOccurrences(of: variant, with: "sddefault.jpg")) {
                    return hq
                }
            }
        }
        return url
    }
}
