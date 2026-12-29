import Foundation

/// Planned crossfade behavior for the transition from the current track to the next track.
public struct SmartTransitionPlan: Sendable, Equatable {
    public enum Reason: String, Sendable, Equatable {
        case lyricOutroIntro
        case sameAlbumGapless
        case fallbackCrossfade
    }

    public let crossfadeSeconds: Double
    public let reason: Reason

    public init(crossfadeSeconds: Double, reason: Reason) {
        self.crossfadeSeconds = crossfadeSeconds
        self.reason = reason
    }
}

/// Computes vocal-clash-free transition durations using synced lyric timestamps while
/// respecting consecutive same-album tracks (gapless) and falling back gracefully.
public enum SmartTransitionPlanner {
    private static let minSmartCrossfade: Double = 1.5
    private static let maxSmartCrossfade: Double = 12.0
    private static let defaultSmartMax: Double = 6.0
    private static let fallbackLineDurationMs: Int = 3500

    public static func plan(
        configuredCrossfadeSeconds: Double,
        smartMixEnabled: Bool,
        currentDuration: TimeInterval,
        currentLyrics: LyricDocument?,
        nextLyrics: LyricDocument?,
        isSameAlbumSequential: Bool
    ) -> SmartTransitionPlan {
        let clampedConfigured = min(max(configuredCrossfadeSeconds, 0.0), maxSmartCrossfade)
        guard smartMixEnabled else {
            return SmartTransitionPlan(crossfadeSeconds: clampedConfigured, reason: .fallbackCrossfade)
        }

        // Preserve artist-intended gapless flow between consecutive tracks of the same album.
        if isSameAlbumSequential {
            return SmartTransitionPlan(crossfadeSeconds: 0.0, reason: .sameAlbumGapless)
        }

        guard currentDuration > 4.0 else {
            return SmartTransitionPlan(crossfadeSeconds: 0.0, reason: .fallbackCrossfade)
        }

        let maxAllowed = min(
            clampedConfigured >= 1.0 ? clampedConfigured : defaultSmartMax,
            max(minSmartCrossfade, currentDuration * 0.25)
        )

        let outroWindow = safeOutroSeconds(duration: currentDuration, lyrics: currentLyrics)
        let introWindow = safeIntroSeconds(lyrics: nextLyrics)

        switch (outroWindow, introWindow) {
        case let (.some(outro), .some(intro)):
            let safeWindow = min(outro, intro)
            let planned = min(max(safeWindow, minSmartCrossfade), maxAllowed)
            return SmartTransitionPlan(crossfadeSeconds: planned, reason: .lyricOutroIntro)

        case let (.some(outro), .none):
            let planned = min(max(outro, minSmartCrossfade), maxAllowed)
            return SmartTransitionPlan(crossfadeSeconds: planned, reason: .lyricOutroIntro)

        case let (.none, .some(intro)):
            let planned = min(max(intro, minSmartCrossfade), maxAllowed)
            return SmartTransitionPlan(crossfadeSeconds: planned, reason: .lyricOutroIntro)

        case (.none, .none):
            let fallback = clampedConfigured >= 1.0 ? min(clampedConfigured, maxAllowed) : min(4.0, maxAllowed)
            return SmartTransitionPlan(crossfadeSeconds: fallback, reason: .fallbackCrossfade)
        }
    }

    private static func safeOutroSeconds(duration: TimeInterval, lyrics: LyricDocument?) -> Double? {
        guard let lyrics, lyrics.isSynced else { return nil }
        guard let lastLine = lyrics.lines.last(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }
        let endMs = lastLine.endMs > lastLine.startMs
            ? lastLine.endMs
            : lastLine.startMs + fallbackLineDurationMs
        return max(0.0, duration - (Double(endMs) / 1000.0))
    }

    private static func safeIntroSeconds(lyrics: LyricDocument?) -> Double? {
        guard let lyrics, lyrics.isSynced else { return nil }
        guard let firstLine = lyrics.lines.first(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }
        return max(0.0, Double(firstLine.startMs) / 1000.0)
    }
}
