import Foundation

public struct PlayerClient: Sendable, Equatable {
    public let clientName: String
    public let clientVersion: String
    public let userAgent: String
    public let origin: String?
    public let clientId: String
    public let osName: String?
    public let osVersion: String?
    public let deviceMake: String?
    public let deviceModel: String?
    public let androidSdkVersion: Int?

    public var referer: String? {
        origin.map { "\($0)/" }
    }

    public init(
        clientName: String,
        clientVersion: String,
        userAgent: String,
        origin: String? = nil,
        clientId: String,
        osName: String? = nil,
        osVersion: String? = nil,
        deviceMake: String? = nil,
        deviceModel: String? = nil,
        androidSdkVersion: Int? = nil
    ) {
        self.clientName = clientName
        self.clientVersion = clientVersion
        self.userAgent = userAgent
        self.origin = origin
        self.clientId = clientId
        self.osName = osName
        self.osVersion = osVersion
        self.deviceMake = deviceMake
        self.deviceModel = deviceModel
        self.androidSdkVersion = androidSdkVersion
    }

    public func mediaHeaders() -> [String: String] {
        var headers = ["User-Agent": userAgent]
        if let origin {
            headers["Origin"] = origin
        }
        if let referer {
            headers["Referer"] = referer
        }
        return headers
    }

    public func contextDictionary(hl: String = "en", gl: String = "US", visitorData: String? = nil) -> [String: Any] {
        var client: [String: Any] = [
            "clientName": clientName,
            "clientVersion": clientVersion,
            "hl": hl,
            "gl": gl
        ]
        if let osName { client["osName"] = osName }
        if let osVersion { client["osVersion"] = osVersion }
        if let deviceMake { client["deviceMake"] = deviceMake }
        if let deviceModel { client["deviceModel"] = deviceModel }
        if let androidSdkVersion { client["androidSdkVersion"] = androidSdkVersion }
        if let visitorData, !visitorData.isEmpty {
            client["visitorData"] = visitorData
        }
        return [
            "client": client,
            "user": ["lockedSafetyMode": false]
        ]
    }

    // MARK: - BitChord v1.8 Client Catalog

    public static let androidVR = PlayerClient(
        clientName: "ANDROID_VR",
        clientVersion: "1.65.10",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        origin: nil,
        clientId: "28",
        osName: "Android",
        osVersion: "12L",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        androidSdkVersion: 32
    )

    public static let ios = PlayerClient(
        clientName: "IOS",
        clientVersion: "21.26.4",
        userAgent: "com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        origin: nil,
        clientId: "5",
        osName: "iPhone",
        osVersion: "18.3.2.22D82",
        deviceMake: "Apple",
        deviceModel: "iPhone16,2"
    )

    public static let visionOS = PlayerClient(
        clientName: "VISIONOS",
        clientVersion: "0.1",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        origin: nil,
        clientId: "101",
        osName: "visionOS",
        osVersion: "2.0"
    )

    public static let webRemix = PlayerClient(
        clientName: "WEB_REMIX",
        clientVersion: "1.20260707.12.00",
        userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36",
        origin: "https://music.youtube.com",
        clientId: "67"
    )

    public static let tvHtml5 = PlayerClient(
        clientName: "TVHTML5",
        clientVersion: "7.20260707.07.00",
        userAgent: "Mozilla/5.0(SMART-TV; Linux; Tizen 4.0.0.2) AppleWebkit/605.1.15 (KHTML, like Gecko) SamsungBrowser/9.2 TV Safari/605.1.15",
        origin: "https://www.youtube.com",
        clientId: "7"
    )

    public static func forStreamURL(_ url: URL) -> PlayerClient {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let c = components.queryItems?.first(where: { $0.name == "c" })?.value?.uppercased() else {
            return ios
        }
        if c == "ANDROID_VR" { return androidVR }
        if c.hasPrefix("IOS") { return ios }
        if c == "VISIONOS" { return visionOS }
        if c == "WEB_REMIX" { return webRemix }
        if c.hasPrefix("TVHTML5") { return tvHtml5 }
        return ios
    }
}
