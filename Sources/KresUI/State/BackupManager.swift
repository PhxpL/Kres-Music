import Foundation

enum BackupValue: Codable, Equatable {
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)

    private enum CodingKeys: String, CodingKey {
        case type, boolValue, intValue, doubleValue, stringValue
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "bool": self = .bool(try c.decode(Bool.self, forKey: .boolValue))
        case "int": self = .int(try c.decode(Int.self, forKey: .intValue))
        case "double": self = .double(try c.decode(Double.self, forKey: .doubleValue))
        case "string": self = .string(try c.decode(String.self, forKey: .stringValue))
        default:
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unsupported backup value type")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .bool(let v):
            try c.encode("bool", forKey: .type)
            try c.encode(v, forKey: .boolValue)
        case .int(let v):
            try c.encode("int", forKey: .type)
            try c.encode(v, forKey: .intValue)
        case .double(let v):
            try c.encode("double", forKey: .type)
            try c.encode(v, forKey: .doubleValue)
        case .string(let v):
            try c.encode("string", forKey: .type)
            try c.encode(v, forKey: .stringValue)
        }
    }
}

struct KresBackupPayload: Codable, Equatable {
    let schemaVersion: Int
    let exportedAt: Date
    let preferences: [String: BackupValue]
}

enum BackupError: LocalizedError, Sendable {
    case payloadTooLarge
    case unsupportedSchemaVersion(Int)

    var errorDescription: String? {
        switch self {
        case .payloadTooLarge:
            return String(localized: "Backup file is too large (max 1 MB).")
        case .unsupportedSchemaVersion(let version):
            return String(localized: "Unsupported backup version (\(version)).")
        }
    }
}

/// Safe JSON backup & restore for non-secret KresMusic preferences.
/// Cookies, tokens, passwords, and API keys are strictly excluded.
enum BackupManager {
    static let maxPayloadBytes = 1 * 1024 * 1024 // 1 MB
    static let maxStringLength = 4_096
    static let supportedSchemaVersion = 1

    static let allowedKeys: Set<String> = [
        "rush.audioQuality",
        "rush.batterySaver.auto",
        "rush.batterySaver.enabled",
        "rush.dataSaver.auto",
        "rush.dataSaver.enabled",
        "rush.crossfadeSeconds",
        "rush.smartMixEnabled",
        "rush.smoothVolume",
        "rush.sponsorBlock",
        "rush.skipDisliked",
        "rush.loudnessNormalization",
        "rush.skipSilence",
        "rush.dolbyAtmosMode",
        "rush.fadeOutOnPause",
        "rush.noRepeatInSession",
        "rush.keepScreenOnInNowPlaying",
        "rush.showStatsForNerds",
        "rush.showQueueHistory",
        "rush.filterNonMusicLocalAudio",
        "rush.autoPlayEnabled",
        "rush.glassTintLevel",
        "rush.windowMaterialMode",
        "rush.windowMaterialSmartAuto",
        "rush.translucentWindow",
        "rush.songReactiveBackdrop",
        "rush.movingCovers",
        "rush.reduceMotion",
        "rush.reduceTransparency",
        "rush.lockScreenWallpaper",
        "rush.lockScreenButtons",
        "rush.lockScreenStaysOn",
        "rush.trackNotifications",
        "rush.showMenuBarExtra",
        "rush.checksForUpdates",
        "rush.defaultLyricsOffset",
        "rush.playerTimeDisplayMode",
        "rush.notchPlayerEnabled",
        "rush.notchShowsLyrics",
        "rush.notchShowsArtwork",
        "rush.notchShowsEqualizer",
        "rush.notchHideInFullScreen",
        "rush.notch.displayMode",
        "rush.notch.widthMode",
        "rush.notch.customWidth",
        "rush.notch.restingStyle",
        "rush.notch.surfaceStyle",
        "rush.notch.cornerRadius",
        "rush.notch.showsTranslation",
        "rush.notch.expandOnHover",
        "rush.notch.showProgressOnHover",
        "rush.notch.showLikeOnHover",
        "rush.notch.swipeToSkip",
        "rush.notch.scrollForVolume",
        "rush.notch.revealAtTopEdge",
        "rush.qs.placement",
        "rush.qs.maxResults",
        "rush.qs.includeYouTube",
        "rush.qs.includeLocal",
        "rush.qs.includeSubsonic",
        "rush.qs.showArtwork",
        "rush.qs.showDuration",
        "rush.qs.showSourceTags",
        "rush.qs.defaultAction",
        "rush.qs.autoClose",
        "rush.qs.debounceMs",
        "rush.qs.shortcutEnabled",
        "rush.rec.timeout",
        "rush.rec.pauseMusic",
        "rush.rec.resumeOnNoMatch",
        "rush.rec.onMatch",
        "rush.rec.autoCopy",
        "rush.rec.hudPlacement",
        "rush.ui.showExplicitBadges",
        "rush.ui.showQuickActionsInSidebar",
        "rush.home.hideRecents",
        "rush.home.hideTopPicks",
        "rush.home.hideFindYourMood",
        "rush.home.hideCategoryChips",
        "rush.home.hideVideosFromHome",
        "rush.player.layout",
        "rush.player.showBestPart",
        "rush.player.artTransition",
        "rush.player.hideVolumeBar",
        "rush.player.hideLyricsPreview",
        "rush.lyrics.blurUnfocused",
        "rush.playback.mixAlbumTracks",
        "rush.playback.skipStepSeconds",
        "rush.mini.alwaysOnTop",
        "rush.mini.compactDefault",
        "rush.mini.swipeToSkip",
        "rush.mini.scrollVolume",
        "rush.pet.showsSongBubble",
        "rush.lockScreen.dimStrength",
        "rush.lockScreen.showsLyrics",
        "rush.subsonic.maxBitrate",
        "rush.subsonic.recentAlbumsCount",
        "rush.shortcuts.enabled",
        "rush.audio.perDeviceProfilesEnabled"
    ]

    static func exportJSON(from defaults: UserDefaults = .standard) throws -> Data {
        var prefs: [String: BackupValue] = [:]
        for key in allowedKeys.sorted() {
            guard let raw = defaults.object(forKey: key) else { continue }
            if let num = raw as? NSNumber {
                if CFGetTypeID(num) == CFBooleanGetTypeID() {
                    prefs[key] = .bool(num.boolValue)
                } else {
                    let objCType = String(cString: num.objCType)
                    if objCType == "d" || objCType == "f" {
                        guard num.doubleValue.isFinite else { continue }
                        prefs[key] = .double(num.doubleValue)
                    } else {
                        prefs[key] = .int(num.intValue)
                    }
                }
            } else if let str = raw as? String {
                prefs[key] = .string(str)
            }
        }
        let payload = KresBackupPayload(schemaVersion: 1, exportedAt: Date(), preferences: prefs)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    @discardableResult
    static func importJSON(_ data: Data, into defaults: UserDefaults = .standard) throws -> Int {
        guard data.count <= maxPayloadBytes else {
            throw BackupError.payloadTooLarge
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(KresBackupPayload.self, from: data)
        guard payload.schemaVersion == supportedSchemaVersion else {
            throw BackupError.unsupportedSchemaVersion(payload.schemaVersion)
        }
        var restored = 0
        for (key, value) in payload.preferences where allowedKeys.contains(key) {
            switch value {
            case .bool(let v): defaults.set(v, forKey: key)
            case .int(let v): defaults.set(v, forKey: key)
            case .double(let v):
                guard v.isFinite else { continue }
                defaults.set(v, forKey: key)
            case .string(let v):
                guard v.count <= maxStringLength else { continue }
                defaults.set(v, forKey: key)
            }
            restored += 1
        }
        return restored
    }
}
