import CoreGraphics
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
        #expect(PlayerBarPlace.on(phone: true, size: CGSize(width: 402, height: 874)) == .bottom)
        #expect(PlayerBarPlace.on(phone: false, size: CGSize(width: 402, height: 874)) == .top)
        // Sideways, with and without the parts of the screen that nothing may cover.
        for size in [CGSize(width: 667, height: 375), CGSize(width: 750, height: 353), CGSize(width: 956, height: 440)] {
            #expect(PlayerBarPlace.on(phone: true, size: size) == .top)
        }
    }

    @Test("A phone cannot open a sound file, so it does not offer to")
    func roomSounds() {
        #expect(SpatialPreset.choices(canOpenFiles: false) == [.off, .studio, .wideStage, .concertHall])
        #expect(SpatialPreset.choices(canOpenFiles: true) == SpatialPreset.allCases)
    }

    @MainActor
    @Test("The small player stays on the page when lyrics or the queue leave no room beside them")
    func pillBesidePanel() {
        let panel: CGFloat = 372
        #expect(FloatingGlassPlayerBar.pillTrailing(pageWidth: 900, margin: 12, panelWidth: panel) == 384)
        #expect(FloatingGlassPlayerBar.pillTrailing(pageWidth: 900, margin: 12, panelWidth: 0) == 12)
        // An iPad window as narrow as a phone. The pill is 66 wide.
        #expect(FloatingGlassPlayerBar.pillTrailing(pageWidth: 315, margin: 12, panelWidth: panel) == 237)
    }
}
