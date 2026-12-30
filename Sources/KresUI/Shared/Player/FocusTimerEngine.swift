import Foundation
import Observation

/// Built-in Focus / Pomodoro session timer designed to run alongside music and `AmbientSoundscapeEngine`.
@MainActor
@Observable
public final class FocusTimerEngine {
    public static let shared = FocusTimerEngine()

    public enum Preset: String, CaseIterable, Identifiable, Sendable {
        case short = "15 / 3"
        case classic = "25 / 5"
        case deep = "50 / 10"

        public var id: String { rawValue }
        public var focusSeconds: Int {
            switch self {
            case .short: return 15 * 60
            case .classic: return 25 * 60
            case .deep: return 50 * 60
            }
        }
        public var breakSeconds: Int {
            switch self {
            case .short: return 3 * 60
            case .classic: return 5 * 60
            case .deep: return 10 * 60
            }
        }
    }

    public enum Phase: String, Sendable {
        case focus = "Focus"
        case rest = "Break"
    }

    public var preset: Preset = .classic {
        didSet {
            if !isRunning {
                reset()
            }
        }
    }
    public private(set) var phase: Phase = .focus
    public private(set) var remainingSeconds: Int = Preset.classic.focusSeconds
    public private(set) var isRunning = false
    public private(set) var completedSessions = 0

    @ObservationIgnored private var tickTask: Task<Void, Never>?

    public init() {}

    public var totalPhaseSeconds: Int {
        phase == .focus ? preset.focusSeconds : preset.breakSeconds
    }

    public var progress: Double {
        let total = Double(max(1, totalPhaseSeconds))
        return min(1.0, max(0.0, 1.0 - Double(remainingSeconds) / total))
    }

    public var formattedRemaining: String {
        let clamped = max(0, remainingSeconds)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    public func toggleRunning() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.isRunning else { break }
                self.advanceOneSecond()
            }
        }
    }

    public func pause() {
        isRunning = false
        tickTask?.cancel()
        tickTask = nil
    }

    public func skipPhase() {
        if phase == .focus {
            completedSessions += 1
            phase = .rest
            remainingSeconds = preset.breakSeconds
        } else {
            phase = .focus
            remainingSeconds = preset.focusSeconds
        }
    }

    public func reset() {
        pause()
        phase = .focus
        remainingSeconds = preset.focusSeconds
    }

    private func advanceOneSecond() {
        if remainingSeconds > 1 {
            remainingSeconds -= 1
        } else {
            skipPhase()
        }
    }
}
