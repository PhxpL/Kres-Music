import Foundation
import Testing
@testable import KresUI

@MainActor
@Suite("Open-source ProAccess and voluntary support")
struct ProAccessTests {
    @Test("All features are unconditionally open without sign-in, trial, or license key")
    func alwaysOpen() {
        let access = ProAccess()
        #expect(access.isOpen)
        #expect(access.supportURL == ProAccess.defaultSupportURL)
        #expect(access.supportURL?.absoluteString == "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")
        #expect(ProAccess.shop.absoluteString == "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")
    }

    @Test("Voluntary support URL is cleanly configurable")
    func configurableSupportURL() {
        let customURL = URL(string: "https://buy.stripe.com/example-donation")!
        let custom = ProAccess(supportURL: customURL)
        #expect(custom.isOpen)
        #expect(custom.supportURL == customURL)

        let disabled = ProAccess(supportURL: nil)
        #expect(disabled.isOpen)
        #expect(disabled.supportURL == nil)
    }

    @Test("Public GitHub repository and issue URLs use HTTPS")
    func publicLinks() {
        #expect(ProAccess.githubRepoURL.scheme == "https")
        #expect(ProAccess.githubRepoURL.absoluteString == "https://github.com/PhxpL/Kres-Music")
        #expect(ProAccess.issuesURL.scheme == "https")
    }
}
