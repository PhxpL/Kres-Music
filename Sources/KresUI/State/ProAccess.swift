import CryptoKit
import Foundation
import Observation
import RushCore

/// Whether the features of KresMusic Pro are open.
///
/// Pro is locked strictly behind a valid license key (`isSaleOpen = true`, `isTrialEnabled = false`).
@MainActor
@Observable
final class ProAccess {
    nonisolated static let isSaleOpen = true
    nonisolated static let isTrialEnabled = false
    /// Paste the deployed Google Apps Script Web App `/exec` URL here to record online activations (`?activate=<orderNumber>`).
    nonisolated static let activationEndpoint: URL? = nil
    /// Live Stripe Payment Link for KresMusic Pro.
    nonisolated static let shop = URL(string: "https://buy.stripe.com/14A7sM03h3VS5NEgb65os02")
    /// In base64. It only checks keys; the private one is with the script that sends them to buyers.
    nonisolated static let publicKey = "7ZXltfosUsoB/yyYKRFsdBvvdqs7oKIyy42xiXBl+dg="

    private(set) var license: ProLicense?
    /// 0 once the trial is over, and before there is a sale. Counted when the app starts, so nothing closes
    /// in the middle of a song.
    let trialDaysLeft: Int

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let isSaleOpen: Bool
    @ObservationIgnored private let publicKey: Curve25519.Signing.PublicKey?

    private static let keyName = "rush.proKey"

    init(
        store: UserDefaults = .standard,
        isSaleOpen: Bool = ProAccess.isSaleOpen,
        isTrialEnabled: Bool = ProAccess.isTrialEnabled,
        publicKey: String = ProAccess.publicKey,
        now: Date = Date()
    ) {
        self.store = store
        self.isSaleOpen = isSaleOpen
        if isSaleOpen && isTrialEnabled {
            let trial = ProTrial(
                start: store.object(forKey: "rush.proTrialStart") as? Date,
                latest: store.object(forKey: "rush.proTrialLatest") as? Date, now: now
            )
            store.set(trial.start, forKey: "rush.proTrialStart")
            store.set(trial.latest, forKey: "rush.proTrialLatest")
            trialDaysLeft = trial.daysLeft
        } else {
            trialDaysLeft = 0
        }
        self.publicKey = Data(base64Encoded: publicKey).flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
        license = store.string(forKey: Self.keyName).flatMap(read)
    }

    var isOpen: Bool { !isSaleOpen || license != nil || trialDaysLeft > 0 }
    var isPreview: Bool { !isSaleOpen }

    /// The way to the shop. While the sale is closed only someone who tests it sees it:
    /// `defaults write com.kresmusic.player rush.proShopTest -bool YES`.
    var shop: URL? { isSaleOpen || store.bool(forKey: "rush.proShopTest") ? Self.shop : nil }

    /// False when the key does not fit.
    func unlock(with key: String) -> Bool {
        guard let license = read(key) else { return false }
        self.license = license
        store.set(key.filter { !$0.isWhitespace }, forKey: Self.keyName)
        reportActivation(orderNumber: license.number)
        return true
    }

    private func reportActivation(orderNumber: UInt64) {
        guard let endpoint = Self.activationEndpoint,
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        else { return }
        components.queryItems = [URLQueryItem(name: "activate", value: String(orderNumber))]
        guard let url = components.url else { return }
        Task.detached(priority: .utility) {
            _ = try? await URLSession.shared.data(from: url)
        }
    }

    func removeKey() {
        license = nil
        store.removeObject(forKey: Self.keyName)
    }

    private func read(_ key: String) -> ProLicense? {
        publicKey.flatMap { ProLicense(key: key, publicKey: $0) }
    }
}
