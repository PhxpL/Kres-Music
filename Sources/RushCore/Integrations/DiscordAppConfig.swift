import Foundation

/// Controls which field Discord displays in the member list status header ("Listening to ...").
public enum DiscordStatusDisplay: Int, CaseIterable, Sendable {
    case appName = 0
    case artist = 1
    case songTitle = 2
}

/// Centralizes KresMusic's shared Discord Application ID and Rich Presence links.
public enum DiscordAppConfig {
    /// KresMusic's official Discord Application ID (17–20 digit snowflake).
    public static let bundledDefaultApplicationId = "1586328925989244982"

    /// Public icon URL used for the small KresMusic badge and fallback album art.
    public static let appIconURL = "https://raw.githubusercontent.com/PhxpL/Kres-Music/main/Resources/AppIcon.png"

    /// Public repository URL used by the "Get KresMusic" button.
    public static let downloadURL = "https://github.com/PhxpL/Kres-Music"

    /// Whether a valid shared Discord Application ID is bundled in this build.
    public static var hasBundledDefault: Bool {
        isValidSnowflake(bundledDefaultApplicationId)
    }

    /// Discord snowflake IDs are 17 to 20 ASCII digits.
    public static func isValidSnowflake(_ id: String) -> Bool {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (17...20).contains(trimmed.count) else { return false }
        return trimmed.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }

    /// Prefers a valid user override, otherwise falls back to the bundled shared ID.
    public static func resolvedApplicationId(
        userOverride: String?,
        bundledDefault: String = bundledDefaultApplicationId
    ) -> String? {
        if let userOverride, isValidSnowflake(userOverride) {
            return userOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if isValidSnowflake(bundledDefault) {
            return bundledDefault.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }
}
