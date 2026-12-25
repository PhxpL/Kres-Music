import CryptoKit
import Foundation
import Observation
import RushCore

/// Whether the features of KresMusic Pro are open.
///
/// The sale has not started, so they are open to everyone. To start it: replace the test link with the live
/// one and turn on `isSaleOpen`. Everyone then has a trial of `ProTrial.days` from the first start of that
/// version. The keys come from the private key that `Scripts/pro-keys.swift` made.
@MainActor
@Observable
final class ProAccess {
    nonisolated static let isSaleOpen = false
    /// A Stripe page in test mode. It takes no real money.
    nonisolated static let shop = URL(string: "https://buy.stripe.com/test_aFadR93q42KndTmfB34Ni00")
    /// In base64. It only checks keys; the private one that makes them is on the owner's Mac.
    nonisolated static let publicKey = "fUNxKiFxA4K36XwPVVUi0bOe6Rq1GL+cgFfoXToEFdo="

    private(set) var license: ProLicense?
    /// 0 once the trial is over, and before there is a sale. Counted when the app starts, so nothing closes
    /// in the middle of a song.
    let trialDaysLeft: Int

    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let isSaleOpen: Bool
    @ObservationIgnored private let publicKey: Curve25519.Signing.PublicKey?

    private static let keyName = "rush.proKey"

    init(store: UserDefaults = .standard, isSaleOpen: Bool = ProAccess.isSaleOpen, publicKey: String = ProAccess.publicKey, now: Date = Date()) {
        self.store = store
        self.isSaleOpen = isSaleOpen
        if isSaleOpen {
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
        return true
    }

    func removeKey() {
        license = nil
        store.removeObject(forKey: Self.keyName)
    }

    private func read(_ key: String) -> ProLicense? {
        publicKey.flatMap { ProLicense(key: key, publicKey: $0) }
    }
}
