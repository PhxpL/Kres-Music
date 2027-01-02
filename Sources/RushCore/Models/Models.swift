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

    /// Peak bitrate for HLS, where YouTube pairs 48 or 128 kbps audio with a video rendition.
    /// The caps sit between the two audio groups' smallest renditions; 0 means no limit.
    public var hlsPeakBitRate: Double {
        switch self {
        case .high: return 0
        case .medium: return 450_000
        case .low: return 250_000
        }
    }

    public var label: String {
        switch self {
        case .high: return String(localized: "High (Up to 256 kbps AAC)")
        case .medium: return String(localized: "Medium (128 kbps)")
        case .low: return String(localized: "Data Saver (64–96 kbps)")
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

    /// Precomputed display string to avoid repeated array joins inside SwiftUI `body`.
    public let artistDisplay: String
    /// Computed lazily on access so parsing large feeds skips 3 eager `URL` allocations per track.
    public var highResArtworkURL: URL? { ArtworkURLHelper.upgrade(artworkURL, size: 1200) }
    public var mediumArtworkURL: URL? { ArtworkURLHelper.upgrade(artworkURL, size: 300) }
    public var cardArtworkURL: URL? { ArtworkURLHelper.upgrade(artworkURL, size: 512) }

    private enum CodingKeys: String, CodingKey {
        case id, title, artists, album, durationSeconds, artworkURL, isExplicit, setVideoId
    }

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
        let joined = artists.lazy.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
        self.artistDisplay = joined.isEmpty ? String(localized: "Unknown Artist") : joined
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            artists: try container.decodeIfPresent([ArtistRef].self, forKey: .artists) ?? [],
            album: try container.decodeIfPresent(AlbumRef.self, forKey: .album),
            durationSeconds: try container.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds),
            artworkURL: try container.decodeIfPresent(URL.self, forKey: .artworkURL),
            isExplicit: try container.decodeIfPresent(Bool.self, forKey: .isExplicit) ?? false,
            setVideoId: try container.decodeIfPresent(String.self, forKey: .setVideoId)
        )
    }
}

public struct PlaylistSummary: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let artworkURL: URL?
    public let isAlbum: Bool
    public let browseId: String
    /// Computed lazily on access so parsing feeds skips 2 eager `URL` allocations per collection.
    public var highResArtworkURL: URL? { ArtworkURLHelper.upgrade(artworkURL, size: 1200) }
    public var cardArtworkURL: URL? { ArtworkURLHelper.upgrade(artworkURL, size: 512) }

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, artworkURL, isAlbum, browseId
    }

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

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(String.self, forKey: .id),
            title: try container.decode(String.self, forKey: .title),
            subtitle: try container.decodeIfPresent(String.self, forKey: .subtitle),
            artworkURL: try container.decodeIfPresent(URL.self, forKey: .artworkURL),
            isAlbum: try container.decodeIfPresent(Bool.self, forKey: .isAlbum) ?? false,
            browseId: try container.decodeIfPresent(String.self, forKey: .browseId)
        )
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

    /// Adds the next page of tracks; `continuation` is nil once the list is complete.
    func appending(tracks more: [Track], continuation: String?) -> PlaylistDetail {
        PlaylistDetail(
            id: id,
            title: title,
            subtitle: subtitle,
            descriptionText: descriptionText,
            artworkURL: artworkURL,
            tracks: tracks + more,
            continuation: continuation,
            isEditable: isEditable
        )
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
        case .track(let t): return t.cardArtworkURL
        case .playlist(let p): return p.cardArtworkURL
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

public enum LikedSongs {
    /// The liked IDs after a library refresh. A partial load only adds to what was known, and likes
    /// toggled while it ran win over the older server answer.
    public static func merge(
        loaded: Set<String>,
        isComplete: Bool,
        previous: Set<String>,
        changedWhileLoading: [String: Bool]
    ) -> Set<String> {
        var result = isComplete ? loaded : loaded.union(previous)
        for (id, isLiked) in changedWhileLoading {
            if isLiked { result.insert(id) } else { result.remove(id) }
        }
        return result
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
    public let isLive: Bool

    public init(
        videoId: String,
        url: URL,
        mimeType: String,
        bitrateKbps: Int,
        loudnessDb: Double?,
        clientName: String,
        mediaHeaders: [String: String],
        expiresAt: Date = Date().addingTimeInterval(5 * 3600),
        isHLS: Bool = false,
        isLive: Bool = false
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
        self.isLive = isLive
    }

    /// The song's length as YouTube puts it in the address.
    var durationSeconds: Double? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "dur" }?.value
            .flatMap(Double.init)
            .flatMap { $0 > 0 ? $0 : nil }
    }
}

public enum ArtworkURLHelper {
    /// Addresses to try, best first, for a cover shown large. A video's preview comes in
    /// several sizes, and the biggest does not exist for every video.
    public static func largeCandidates(for url: URL) -> [URL] {
        let path = url.pathComponents
        guard url.host() == "i.ytimg.com", path.count == 4, path[1] == "vi" else { return [url] }
        let sizes = ["maxresdefault", "hq720"].compactMap {
            URL(string: "https://i.ytimg.com/vi/\(path[2])/\($0).jpg")
        }
        return sizes + (sizes.contains(url) ? [] : [url])
    }

    public static func upgrade(_ url: URL?, size: Int = 600) -> URL? {
        guard let url else { return nil }
        let s = url.absoluteString
        if s.contains(".googleusercontent.com") || s.contains("yt3.ggpht.com") {
            if let upgraded = replaceGoogleSizeToken(in: s, size: size) {
                return upgraded == s ? url : (URL(string: upgraded) ?? url)
            }
        }
        if s.contains("i.ytimg.com/vi/") {
            // Match the whole file name: "sddefault.jpg" also contains "default.jpg".
            for variant in ["/hqdefault.jpg", "/mqdefault.jpg", "/default.jpg"] {
                if s.contains(variant),
                   let hq = URL(string: s.replacingOccurrences(of: variant, with: "/sddefault.jpg")) {
                    return hq
                }
            }
        }
        return url
    }

    /// Scans UTF-8 bytes directly for Google image sizing suffixes (`=w<digits>-h<digits>...`
    /// or `=s<digits>...`) without constructing or running a `Regex`.
    private static func replaceGoogleSizeToken(in string: String, size: Int) -> String? {
        let bytes = Array(string.utf8)
        let count = bytes.count
        var wRange: Range<Int>?
        var sRange: Range<Int>?

        var i = 0
        while i < count {
            if bytes[i] == 0x3D /* '=' */, i + 1 < count {
                let kind = bytes[i + 1]
                if kind == 0x77 /* 'w' */ && wRange == nil {
                    var j = i + 2
                    let wStart = j
                    while j < count && isASCIIDigit(bytes[j]) { j += 1 }
                    if j > wStart && j + 1 < count && bytes[j] == 0x2D /* '-' */ && bytes[j + 1] == 0x68 /* 'h' */ {
                        j += 2
                        let hStart = j
                        while j < count && isASCIIDigit(bytes[j]) { j += 1 }
                        if j > hStart {
                            while j < count && !isTokenStop(bytes[j]) { j += 1 }
                            wRange = i..<j
                            break
                        }
                    }
                } else if kind == 0x73 /* 's' */ && sRange == nil {
                    var j = i + 2
                    let sStart = j
                    while j < count && isASCIIDigit(bytes[j]) { j += 1 }
                    if j > sStart {
                        while j < count && !isTokenStop(bytes[j]) { j += 1 }
                        sRange = i..<j
                    }
                }
            }
            i += 1
        }

        let matchRange: Range<Int>
        let replacement: String
        if let wRange {
            matchRange = wRange
            replacement = "=w\(size)-h\(size)-l90-rj"
        } else if let sRange {
            matchRange = sRange
            replacement = "=s\(size)-c"
        } else {
            return nil
        }

        let repBytes = Array(replacement.utf8)
        if bytes[matchRange].elementsEqual(repBytes) {
            return string
        }
        var out = bytes
        out.replaceSubrange(matchRange, with: repBytes)
        return String(decoding: out, as: UTF8.self)
    }

    @inline(__always)
    private static func isASCIIDigit(_ byte: UInt8) -> Bool {
        byte >= 0x30 && byte <= 0x39
    }

    @inline(__always)
    private static func isTokenStop(_ byte: UInt8) -> Bool {
        byte == 0x2F /* '/' */ || byte == 0x20 /* ' ' */ || byte == 0x09 /* '\t' */ || byte == 0x0A /* '\n' */ || byte == 0x0D /* '\r' */
    }
}
