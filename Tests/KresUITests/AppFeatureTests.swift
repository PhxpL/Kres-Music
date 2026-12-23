import RushCore
import Testing
@testable import KresUI

@Suite("What each device offers")
struct AppFeatureTests {
    @Test("The Mac has everything")
    func theMacHasEverything() {
        #expect(AppFeature.allCases.allSatisfy { $0.isAvailable(on: .mac) })
    }

    @Test("A phone has none of the features that need a computer")
    func aPhoneHasNoneOfTheComputerFeatures() {
        #expect(!AppFeature.allCases.contains { $0.isAvailable(on: .mobile) })
    }

    @Test("A phone leaves out settings that would do nothing")
    func settingsPages() {
        #expect(SettingsPage.available(on: .mobile) == [
            .account, .general, .appearance, .playback, .lyrics, .privacy, .connections, .network
        ])
        #expect(SettingsPage.available(on: .mac) == SettingsPage.allCases)
    }

    @Test("A phone leaves out pages that would stay empty")
    func sidebarPages() {
        #expect(SidebarDestination.libraryPages(on: .mobile) == [.library, .likedMusic, .replay])
        #expect(SidebarDestination.libraryPages(on: .mac) == [.library, .likedMusic, .downloads, .localLibrary, .replay])
    }

    @Test("A saved setting cannot switch on the phone remote on a phone")
    func remoteStaysOff() {
        #expect(!RemoteControlConfig.allowed(saved: true, on: .mobile))
        #expect(RemoteControlConfig.allowed(saved: true, on: .mac))
        #expect(!RemoteControlConfig.allowed(saved: false, on: .mac))
    }

    @Test("Settings search does not lead to a switch that is not there")
    func searchOnAPhone() {
        #expect(!SettingsPage.lyrics.matches("Desktop Lyrics", on: .mobile))
        #expect(SettingsPage.lyrics.matches("Desktop Lyrics", on: .mac))
        #expect(!SettingsPage.connections.matches("Discord", on: .mobile))
        #expect(SettingsPage.lyrics.matches("Lyrics Timing", on: .mobile))
    }

    @Test("Only a phone held upright has the player at the bottom")
    func playerBarPlace() {
        #expect(PlayerBarPlace.on(phone: true, narrow: true) == .bottom)
        #expect(PlayerBarPlace.on(phone: true, narrow: false) == .top)
        #expect(PlayerBarPlace.on(phone: false, narrow: true) == .top)
        #expect(PlayerBarPlace.on(phone: false, narrow: false) == .top)
    }
}
