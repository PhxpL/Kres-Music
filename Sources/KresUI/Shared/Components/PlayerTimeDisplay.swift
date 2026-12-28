import RushCore
import SwiftUI

/// What the right-hand time label on the scrubber shows. Clicking it cycles through the three modes.
enum PlayerTimeDisplayMode: String, CaseIterable, Codable, Sendable {
    case total
    case remaining
    case endTime

    static let storageKey = "rush.playerTimeDisplayMode"

    var next: Self {
        switch self {
        case .total: return .remaining
        case .remaining: return .endTime
        case .endTime: return .total
        }
    }

    var accessibilityHint: LocalizedStringKey {
        switch self {
        case .total: return "Click to show time remaining"
        case .remaining: return "Click to show end time"
        case .endTime: return "Click to show total duration"
        }
    }

    /// Formats the right-hand label for the given playback position, duration, playback rate, and wall-clock time.
    static func formatted(
        mode: PlayerTimeDisplayMode,
        position: TimeInterval,
        duration: TimeInterval,
        playbackRate: Double = 1.0,
        now: Date = Date(),
        endTimeFormatter: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
    ) -> String {
        guard duration > 0, duration.isFinite else { return "--:--" }
        let clampedPosition = min(max(0, position), duration)
        let remaining = max(0, duration - clampedPosition)
        switch mode {
        case .total:
            return formatTimeDuration(duration)
        case .remaining:
            return "-\(formatTimeDuration(remaining))"
        case .endTime:
            let effectiveRate = playbackRate > 0.05 ? playbackRate : 1.0
            let endsAt = now.addingTimeInterval(remaining / effectiveRate)
            return String(localized: "Ends \(endTimeFormatter(endsAt))")
        }
    }
}

/// Clickable duration / time-remaining / wall-clock end-time label shared across all player surfaces.
struct PlayerRemainingTimeButton: View {
    let position: TimeInterval
    let duration: TimeInterval
    var playbackRate: Double = 1.0
    var font: Font = .kres(11, weight: .medium)
    var foregroundColor: Color = .white.opacity(0.72)

    @AppStorage(PlayerTimeDisplayMode.storageKey) private var modeRaw: String = PlayerTimeDisplayMode.total.rawValue

    private var mode: PlayerTimeDisplayMode {
        PlayerTimeDisplayMode(rawValue: modeRaw) ?? .total
    }

    var body: some View {
        Button {
            modeRaw = mode.next.rawValue
        } label: {
            Text(PlayerTimeDisplayMode.formatted(
                mode: mode,
                position: position,
                duration: duration,
                playbackRate: playbackRate
            ))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(foregroundColor)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(duration <= 0)
        .help(mode.accessibilityHint)
        .accessibilityHint(mode.accessibilityHint)
    }
}
