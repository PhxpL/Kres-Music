import Foundation
import Observation

/// Steps of the optional KresMusic setup assistant. Progress is saved so quitting or restarting mid-way
/// resumes on the exact step the user left off.
enum SetupStep: Int, CaseIterable, Codable, Identifiable, Sendable {
    case welcome = 0
    case account = 1
    case surfaces = 2
    case shortcuts = 3

    var id: Int { rawValue }

    var next: SetupStep? {
        SetupStep(rawValue: rawValue + 1)
    }

    var previous: SetupStep? {
        SetupStep(rawValue: rawValue - 1)
    }
}

@MainActor
@Observable
final class SetupFlowStore {
    static let stepKey = "rush.setup.currentStep"
    static let completedKey = "rush.setup.completed"
    static let inProgressKey = "rush.setup.inProgress"

    private let defaults: UserDefaults

    var currentStep: SetupStep {
        didSet {
            defaults.set(currentStep.rawValue, forKey: Self.stepKey)
        }
    }

    var isCompleted: Bool {
        didSet {
            defaults.set(isCompleted, forKey: Self.completedKey)
            if isCompleted {
                isInProgress = false
            }
        }
    }

    /// True once the user has started setup and not yet finished or skipped it.
    /// If the app closes or restarts while this is true, setup automatically resumes at `currentStep`.
    var isInProgress: Bool {
        didSet {
            defaults.set(isInProgress, forKey: Self.inProgressKey)
        }
    }

    var isPresented: Bool = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let savedStep = defaults.integer(forKey: Self.stepKey)
        self.currentStep = SetupStep(rawValue: savedStep) ?? .welcome
        self.isCompleted = defaults.bool(forKey: Self.completedKey)
        self.isInProgress = defaults.bool(forKey: Self.inProgressKey)
    }

    /// Called once on launch after terms acceptance. Resumes automatically if setup was left mid-way.
    func resumeIfNeeded() {
        guard !isCompleted else { return }
        if isInProgress {
            isPresented = true
        }
    }

    func begin() {
        if isCompleted {
            currentStep = .welcome
            isCompleted = false
        }
        isInProgress = true
        isPresented = true
    }

    func advance() {
        isInProgress = true
        if let next = currentStep.next {
            currentStep = next
        } else {
            finish()
        }
    }

    func goBack() {
        if let prev = currentStep.previous {
            currentStep = prev
        }
    }

    func finish() {
        isCompleted = true
        isInProgress = false
        isPresented = false
    }

    func skip() {
        finish()
    }

    /// Closes the sheet while preserving `isInProgress = true` and `currentStep` so it can resume later.
    func suspend() {
        isInProgress = !isCompleted
        isPresented = false
    }
}
