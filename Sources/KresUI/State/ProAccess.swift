import CryptoKit
import Foundation
import Observation
import RushCore
#if os(macOS)
import AppKit
#endif

/// Whether the features of KresMusic Pro are open.
///
/// Pro is locked strictly behind a valid license key or an opt-in 7-day free trial (`isSaleOpen = true`, `isTrialEnabled = true`).
@MainActor
@Observable
final class ProAccess {
    nonisolated static let isSaleOpen = true
    nonisolated static let isTrialEnabled = true
    /// Paste the deployed Google Apps Script Web App `/exec` URL here to record online activations (`?activate=<orderNumber>`).
    nonisolated static let activationEndpoint: URL? = nil
    /// Live Stripe Payment Link for KresMusic Pro.
    nonisolated static let shop = URL(string: "https://buy.stripe.com/14A7sM03h3VS5NEgb65os02")
    /// In base64. It only checks keys; the private one is with the script that sends them to buyers.
    nonisolated static let publicKey = "7ZXltfosUsoB/yyYKRFsdBvvdqs7oKIyy42xiXBl+dg="

    private(set) var license: ProLicense?
    /// 0 before the trial starts, after it ends, and when trials are off.
    private(set) var trialDaysLeft: Int
    private(set) var trialHoursLeft: Int
    private(set) var trialEndDate: Date?
    private(set) var hasUsedTrial: Bool

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let isSaleOpen: Bool
    @ObservationIgnored private let isTrialEnabled: Bool
    @ObservationIgnored private let publicKey: Curve25519.Signing.PublicKey?
    @ObservationIgnored private var trialLatestDate: Date?
    @ObservationIgnored nonisolated(unsafe) private var trialExpiryTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored var onStatusChange: (() -> Void)?

    deinit {
        trialExpiryTask?.cancel()
        #if os(macOS)
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        #endif
    }

    private static let keyName = "rush.proKey"
    private static let trialStartKey = "rush.proTrialStart"
    private static let trialLatestKey = "rush.proTrialLatest"

    init(
        store: UserDefaults = .standard,
        isSaleOpen: Bool = ProAccess.isSaleOpen,
        isTrialEnabled: Bool = ProAccess.isTrialEnabled,
        publicKey: String = ProAccess.publicKey,
        now: Date = Date()
    ) {
        self.store = store
        self.isSaleOpen = isSaleOpen
        self.isTrialEnabled = isTrialEnabled
        let savedStart = store.object(forKey: Self.trialStartKey) as? Date
        self.hasUsedTrial = savedStart != nil
        if isSaleOpen && isTrialEnabled, let savedStart {
            let trial = ProTrial(
                start: savedStart,
                latest: store.object(forKey: Self.trialLatestKey) as? Date,
                now: now
            )
            store.set(trial.start, forKey: Self.trialStartKey)
            store.set(trial.latest, forKey: Self.trialLatestKey)
            trialDaysLeft = trial.daysLeft
            trialHoursLeft = trial.hoursLeft
            trialEndDate = trial.start.addingTimeInterval(Double(ProTrial.days * 86_400))
            trialLatestDate = trial.latest
        } else {
            trialDaysLeft = 0
            trialHoursLeft = 0
            trialEndDate = nil
            trialLatestDate = nil
        }
        self.publicKey = Data(base64Encoded: publicKey).flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
        license = store.string(forKey: Self.keyName).flatMap(read)
        scheduleTrialExpiry()
    }

    var isOpen: Bool { !isSaleOpen || license != nil || trialDaysLeft > 0 }
    var isPreview: Bool { !isSaleOpen }
    var canStartTrial: Bool { isSaleOpen && isTrialEnabled && license == nil && !hasUsedTrial }

    /// Starts the opt-in 7-day free trial once per Mac.
    @discardableResult
    func startTrial(now: Date = Date()) -> Bool {
        guard canStartTrial else { return false }
        let trial = ProTrial(start: nil, latest: nil, now: now)
        store.set(trial.start, forKey: Self.trialStartKey)
        store.set(trial.latest, forKey: Self.trialLatestKey)
        hasUsedTrial = true
        trialDaysLeft = trial.daysLeft
        trialHoursLeft = trial.hoursLeft
        trialEndDate = trial.start.addingTimeInterval(Double(ProTrial.days * 86_400))
        trialLatestDate = trial.latest
        scheduleTrialExpiry()
        onStatusChange?()
        return true
    }

    @discardableResult
    func refreshTrial(now: Date = Date()) -> Bool {
        guard trialDaysLeft > 0 else { return false }
        let remaining = remainingTrialSeconds(at: now)
        if remaining == 0 {
            trialDaysLeft = 0
            trialHoursLeft = 0
            trialExpiryTask?.cancel()
            trialExpiryTask = nil
            onStatusChange?()
            return true
        }
        return false
    }

    private func scheduleTrialExpiry() {
        trialExpiryTask?.cancel()
        trialExpiryTask = nil
        #if os(macOS)
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        #endif
        guard trialDaysLeft > 0, let end = trialEndDate else { return }
        let delay = max(1, end.timeIntervalSince(max(Date(), trialLatestDate ?? Date())))
        trialExpiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.refreshTrial()
        }
        #if os(macOS)
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            _ = MainActor.assumeIsolated {
                self?.refreshTrial()
            }
        }
        #endif
    }

    func remainingTrialSeconds(at now: Date = Date()) -> Int {
        guard trialDaysLeft > 0, let end = trialEndDate else { return 0 }
        let effectiveNow = max(now, trialLatestDate ?? now)
        return max(0, Int(end.timeIntervalSince(effectiveNow).rounded(.up)))
    }

    nonisolated static func formatCountdown(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3_600
        let minutes = (clamped % 3_600) / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    /// The way to the shop. While the sale is closed only someone who tests it sees it:
    /// `defaults write com.kresmusic.player rush.proShopTest -bool YES`.
    var shop: URL? { isSaleOpen || store.bool(forKey: "rush.proShopTest") ? Self.shop : nil }

    /// False when the key does not fit.
    func unlock(with key: String) -> Bool {
        guard let license = read(key) else { return false }
        self.license = license
        store.set(key.filter { !$0.isWhitespace }, forKey: Self.keyName)
        reportActivation(orderNumber: license.number)
        onStatusChange?()
        return true
    }

    private func reportActivation(orderNumber: UInt64) {
        guard let endpoint = Self.activationEndpoint,
              endpoint.scheme?.lowercased() == "https",
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        else { return }
        components.queryItems = [URLQueryItem(name: "activate", value: String(orderNumber))]
        guard let url = components.url else { return }
        Task.detached(priority: .utility) {
            _ = try? await ProxiedSession.shared.data(from: url)
        }
    }

    func removeKey() {
        license = nil
        store.removeObject(forKey: Self.keyName)
        onStatusChange?()
    }

    private func read(_ key: String) -> ProLicense? {
        publicKey.flatMap { ProLicense(key: key, publicKey: $0) }
    }
}
