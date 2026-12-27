import Foundation
import Testing
@testable import KresUI

@Suite("Voluntary Support & Extra Settings")
struct SupportAndExtrasTests {
    @Test("SupportLinks exposes voluntary donation and GitHub links")
    @MainActor
    func supportLinks() {
        let links = SupportLinks()
        #expect(links.donateURL == SupportLinks.defaultDonateURL)
        #expect(SupportLinks.defaultDonateURL?.absoluteString == "https://buy.stripe.com/00w4gA3ft8c8b7Y4so5os04")
        #expect(SupportLinks.githubRepoURL.absoluteString == "https://github.com/PhxpL/Kres-Music")
        #expect(SupportLinks.issuesURL.scheme == "https")

        let disabled = SupportLinks(donateURL: nil)
        #expect(disabled.donateURL == nil)
    }

    @Test("ExtraSettings saves and reloads user visual and pet choices freely")
    @MainActor
    func extraSettingsPersist() {
        let suiteName = "kres.test.extras.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suiteName)!
        defer { store.removePersistentDomain(forName: suiteName) }

        let settings = ExtraSettings(store: store)
        #expect(settings.visualizer == .off)
        #expect(settings.movesWithSound == false)

        settings.visualizer = .waves
        settings.petSkin = .robot
        settings.isPetVisible = true
        #expect(settings.movesWithSound == true)

        let reloaded = ExtraSettings(store: store)
        #expect(reloaded.visualizer == .waves)
        #expect(reloaded.petSkin == .robot)
        #expect(reloaded.isPetVisible == true)
    }
}
