import Foundation

/// Runtime environment baked into `Info.plist` (`KresEnvironment`) at bundle time.
/// Keeps `preview`, `staging`, and `pentest` builds isolated from `production`
/// data, credentials, widgets, and distributed player commands.
public enum KresEnvironment: String, CaseIterable, Sendable {
    case preview
    case staging
    case pentest
    case production

    public static let infoPlistKey = "KresEnvironment"

    public static var current: KresEnvironment {
        resolve(from: Bundle.main.infoDictionary)
    }

    public static func resolve(from infoDictionary: [String: Any]?) -> KresEnvironment {
        guard let raw = (infoDictionary?[infoPlistKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              let env = KresEnvironment(rawValue: raw) else {
            return .production
        }
        return env
    }

    public var appFolderName: String {
        switch self {
        case .production: "KresMusic"
        case .preview: "KresMusic Preview"
        case .staging: "KresMusic Staging"
        case .pentest: "KresMusic Pentest"
        }
    }

    public var bundleID: String {
        switch self {
        case .production: "com.kresmusic.player"
        case .preview, .staging, .pentest: "com.kresmusic.player.\(rawValue)"
        }
    }

    public var widgetKind: String {
        switch self {
        case .production: "KresNowPlaying"
        case .preview, .staging, .pentest: "KresNowPlaying.\(rawValue)"
        }
    }

    public var commandPrefix: String {
        switch self {
        case .production: "com.kresmusic.player.command"
        case .preview, .staging, .pentest: "com.kresmusic.player.\(rawValue).command"
        }
    }

    /// Only production builds should auto-prompt users to download `releases/latest`.
    public var checksProductionUpdates: Bool {
        self == .production
    }

    /// Pentest builds run against isolated synthetic data and suppress external side effects.
    public var disablesExternalSideEffects: Bool {
        self == .pentest
    }
}
