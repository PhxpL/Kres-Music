import Foundation
import Observation

/// Access state for KresMusic's extra features and voluntary support link.
///
/// KresMusic is free and open-source (MIT): every feature is unlocked for everyone
/// without payment, trials, license keys, or sign-in gates.
@MainActor
@Observable
final class ProAccess {
    /// Live voluntary donation / support link (Stripe Payment Link: Support KresMusic, ฿50/unit, default ฿100, Card/Link/PromptPay).
    nonisolated static let defaultSupportURL: URL? = URL(string: "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")!

    /// Convenience alias for the live voluntary support link.
    nonisolated static let shop: URL = URL(string: "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")!

    /// Public GitHub repository for KresMusic.
    nonisolated static let githubRepoURL = URL(string: "https://github.com/PhxpL/Kres-Music")!

    /// Public issue tracker for bug reports and feature requests.
    nonisolated static let issuesURL = URL(string: "https://github.com/PhxpL/Kres-Music/issues/new/choose")!

    /// All features are unconditionally open for every user.
    var isOpen: Bool { true }

    /// Optional voluntary donation link configured for this build.
    let supportURL: URL?

    @ObservationIgnored var onStatusChange: (() -> Void)?

    init(supportURL: URL? = ProAccess.defaultSupportURL) {
        self.supportURL = supportURL
    }
}
