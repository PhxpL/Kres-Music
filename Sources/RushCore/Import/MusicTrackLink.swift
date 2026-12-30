import Foundation

/// A single-track music link from YouTube, YouTube Music, Apple Music, or Spotify.
public enum MusicTrackLink: Sendable, Hashable {
    case youTube(videoId: String)
    case appleMusic(storefront: String, trackId: String)
    case spotify(trackId: String)

    public var serviceName: String {
        switch self {
        case .youTube: return "YouTube"
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        }
    }

    private static let youTubeHosts: Set<String> = [
        "music.youtube.com", "www.youtube.com", "youtube.com", "m.youtube.com"
    ]
    private static let appleHosts: Set<String> = [
        "music.apple.com", "geo.music.apple.com", "itunes.apple.com"
    ]

    public init?(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1_024,
              !text.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) else {
            return nil
        }

        if let spotify = Self.parseSpotify(text) {
            self = spotify
            return
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host()?.lowercased() else {
            return nil
        }

        if let youtube = Self.parseYouTube(url: url, host: host) {
            self = youtube
            return
        }
        if let apple = Self.parseAppleMusic(url: url, host: host) {
            self = apple
            return
        }
        return nil
    }

    private static func parseYouTube(url: URL, host: String) -> MusicTrackLink? {
        let parts = url.pathComponents.filter { $0 != "/" }
        if host == "youtu.be" {
            guard let id = parts.first, isValidYouTubeVideoID(id) else { return nil }
            return .youTube(videoId: id)
        }
        guard youTubeHosts.contains(host) else { return nil }
        if parts.first == "watch" {
            let vParam = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "v" })?.value
            guard let id = vParam, isValidYouTubeVideoID(id) else { return nil }
            return .youTube(videoId: id)
        }
        if parts.count >= 2, parts[0] == "shorts", isValidYouTubeVideoID(parts[1]) {
            return .youTube(videoId: parts[1])
        }
        return nil
    }

    private static func parseAppleMusic(url: URL, host: String) -> MusicTrackLink? {
        guard appleHosts.contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2 else { return nil }
        let storefront = parts[0].lowercased()
        guard storefront.count == 2, storefront.allSatisfy({ $0.isASCII && $0.isLetter }) else {
            return nil
        }

        // Album/song links often carry `?i={trackId}`.
        if let songQueryId = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "i" })?.value {
            let cleanId = songQueryId.hasPrefix("id") ? String(songQueryId.dropFirst(2)) : songQueryId
            guard isValidDigitsID(cleanId) else { return nil }
            return .appleMusic(storefront: storefront, trackId: cleanId)
        }

        guard (3...4).contains(parts.count), parts[1] == "song" else { return nil }
        let rawId = parts[parts.count - 1]
        let cleanId = rawId.hasPrefix("id") ? String(rawId.dropFirst(2)) : rawId
        guard isValidDigitsID(cleanId) else { return nil }
        return .appleMusic(storefront: storefront, trackId: cleanId)
    }

    private static func parseSpotify(_ text: String) -> MusicTrackLink? {
        var parts: [String]
        if text.lowercased().hasPrefix("spotify:") {
            parts = text.split(separator: ":").dropFirst().map(String.init)
        } else {
            guard let url = URL(string: text),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "https" || scheme == "http",
                  url.host()?.lowercased() == "open.spotify.com" else {
                return nil
            }
            parts = url.pathComponents.filter { $0 != "/" }
            if parts.first?.hasPrefix("intl-") == true { parts.removeFirst() }
        }
        guard parts.count == 2,
              parts[0] == "track",
              parts[1].count == 22,
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            return nil
        }
        return .spotify(trackId: parts[1])
    }

    private static func isValidYouTubeVideoID(_ id: String) -> Bool {
        id.count == 11 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    private static func isValidDigitsID(_ id: String) -> Bool {
        (1...20).contains(id.count) && id.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
