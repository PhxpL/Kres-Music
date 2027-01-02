import Foundation
import Observation

/// Voluntary donation and community links for KresMusic.
/// KresMusic is 100% free and open-source under the MIT License.
@MainActor
@Observable
final class SupportLinks {
    /// Public GitHub Sponsors profile (0% platform fee, monthly or one-time).
    nonisolated static let githubSponsorsURL = URL(string: "https://github.com/sponsors/PhxpL")!

    /// Optional voluntary donation link (Stripe Payment Link: Support KresMusic, Card/Link/PromptPay).
    nonisolated static let defaultDonateURL: URL? = URL(string: "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")!

    /// Public GitHub repository for KresMusic.
    nonisolated static let githubRepoURL = URL(string: "https://github.com/PhxpL/Kres-Music")!

    /// Public issue tracker for bug reports and feature requests.
    nonisolated static let issuesURL = URL(string: "https://github.com/PhxpL/Kres-Music/issues/new/choose")!

    /// Public Terms of Use document.
    nonisolated static let termsURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/docs/TERMS.md")!

    /// Public Privacy Policy document.
    nonisolated static let privacyURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/docs/PRIVACY.md")!

    /// Public MIT License document.
    nonisolated static let licenseURL = URL(string: "https://github.com/PhxpL/Kres-Music/blob/main/LICENSE")!

    /// Optional voluntary donation link configured for this build.
    let donateURL: URL?

    init(donateURL: URL? = SupportLinks.defaultDonateURL) {
        self.donateURL = donateURL
    }
}
