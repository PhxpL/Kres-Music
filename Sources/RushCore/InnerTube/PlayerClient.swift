import Foundation

/// One of YouTube's own apps, as the player API is told about it.
///
/// The names, numbers and device strings below come from yt-dlp's public-domain client table
/// (`yt_dlp/extractor/youtube/_base.py`). YouTube retires old versions, so refresh them from there.
public struct PlayerClient: Sendable, Equatable {
    public let clientName: String
    public let clientVersion: String
    /// The number sent in `X-YouTube-Client-Name`.
    public let clientId: String
    public let userAgent: String
    /// Set only for the clients that run in a web page.
    public let origin: String?
    /// The device description that goes into the request body, keyed as the API names it.
    private let device: [String: String]

    public var referer: String? {
        origin.map { $0 + "/" }
    }

    public init(
        clientName: String,
        clientVersion: String,
        clientId: String,
        userAgent: String,
        origin: String? = nil,
        device: [String: String] = [:]
    ) {
        self.clientName = clientName
        self.clientVersion = clientVersion
        self.clientId = clientId
        self.userAgent = userAgent
        self.origin = origin
        self.device = device
    }

    /// Headers for downloading the audio. YouTube expects them to match the client that got the link.
    public func mediaHeaders() -> [String: String] {
        let pairs: [(String, String?)] = [("User-Agent", userAgent), ("Origin", origin), ("Referer", referer)]
        return Dictionary(uniqueKeysWithValues: pairs.compactMap { name, value in value.map { (name, $0) } })
    }

    /// The `context` object of a player request.
    public func contextDictionary(hl: String = "en", gl: String = "US", visitorData: String? = nil) -> [String: Any] {
        var client = device
        client["clientName"] = clientName
        client["clientVersion"] = clientVersion
        client["hl"] = hl
        client["gl"] = gl
        if let visitorData, !visitorData.isEmpty {
            client["visitorData"] = visitorData
        }
        return ["client": client, "user": ["lockedSafetyMode": false]]
    }

    // MARK: - Clients

    public static let ios = PlayerClient(
        clientName: "IOS",
        clientVersion: "21.26.4",
        clientId: "5",
        userAgent: "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        device: ["deviceMake": "Apple", "deviceModel": "iPhone16,2", "osName": "iPhone", "osVersion": "18.3.2.22D82"]
    )

    public static let visionOS = PlayerClient(
        clientName: "VISIONOS",
        clientVersion: "1.02",
        clientId: "101",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        device: ["deviceMake": "Apple", "deviceModel": "RealityDevice17,1", "osName": "visionOS", "osVersion": "26.5.23O471"]
    )

    public static let tvHtml5 = PlayerClient(
        clientName: "TVHTML5",
        clientVersion: "7.20260707.07.00",
        clientId: "7",
        userAgent: "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)",
        origin: "https://www.youtube.com"
    )

    /// The YouTube Music web page. Used for browsing and search rather than for audio.
    public static let webRemix = PlayerClient(
        clientName: "WEB_REMIX",
        clientVersion: "1.20260707.12.00",
        clientId: "67",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 Safari/605.1.15",
        origin: "https://music.youtube.com"
    )

    /// The client a media link names in its `c` parameter, so the download can match it.
    public static func forStreamURL(_ url: URL) -> PlayerClient {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        let name = query?.first { $0.name == "c" }?.value?.uppercased() ?? ""
        return [ios, visionOS, tvHtml5, webRemix].first { name.hasPrefix($0.clientName) } ?? ios
    }
}
