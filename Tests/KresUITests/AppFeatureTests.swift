import CoreGraphics
import RushCore
import SwiftUI
import Testing
@testable import KresUI

@Suite("What each device offers")
struct AppFeatureTests {
    @Test("The Mac has everything")
    func theMacHasEverything() {
        #expect(AppFeature.allCases.filter { !$0.isAvailable(on: .mac) } == [.downloads])
    }

    @Test("A phone can host a party, and has none of the features that need a computer")
    func aPhoneHasNoneOfTheComputerFeatures() {
        #expect(AppFeature.allCases.filter { $0.isAvailable(on: .mobile) } == [.party])
    }

    @Test("A phone leaves out settings that would do nothing")
    func settingsPages() {
        #expect(SettingsPage.available(on: .mobile) == [
            .account, .general, .appearance, .playback, .lyrics, .privacy, .connections, .network, .howToUse
        ])
        #expect(SettingsPage.available(on: .mac, hasUpdate: true) == SettingsPage.allCases)
    }

    @Test("A phone leaves out pages that would stay empty")
    func sidebarPages() {
        #expect(SidebarDestination.libraryPages(on: .mobile) == [.library, .likedMusic, .replay])
        #expect(SidebarDestination.libraryPages(on: .mac) == [.library, .likedMusic, .localLibrary, .replay])
    }

    @Test("A saved setting cannot switch on the phone remote on a phone")
    func remoteStaysOff() {
        #expect(!RemoteControlConfig.allowed(saved: true, on: .mobile))
        #expect(RemoteControlConfig.allowed(saved: true, on: .mac))
        #expect(!RemoteControlConfig.allowed(saved: false, on: .mac))
    }

    @Test("Settings search does not lead to a switch that is not there")
    func searchOnAPhone() {
        #expect(!SettingsPage.desktopLyrics.matches("Desktop Lyrics", on: .mobile))
        #expect(SettingsPage.desktopLyrics.matches("Desktop Lyrics", on: .mac))
        #expect(!SettingsPage.lockScreen.matches("Music Wallpaper", on: .mobile))
        #expect(SettingsPage.lockScreen.matches("Music Wallpaper", on: .mac))
        #expect(!SettingsPage.connections.matches("Discord", on: .mobile))
        #expect(SettingsPage.lyrics.matches("Lyrics Timing", on: .mobile))
    }

    @Test("Settings search finds the new Mac features, and only on the Mac")
    func searchFindsMacFeatures() {
        #expect(SettingsPage.desktopPet.matches("Desktop Pet", on: .mac))
        #expect(SettingsPage.miniPlayer.matches("Feel the Bass", on: .mac))
        #expect(SettingsPage.notch.matches("Notch Player", on: .mac))
        #expect(!SettingsPage.desktopPet.matches("Desktop Pet", on: .mobile))
    }

    @Test("A phone cannot open a sound file, so it does not offer to")
    func roomSounds() {
        #expect(SpatialPreset.choices(canOpenFiles: false) == [.off, .studio, .wideStage, .concertHall])
        #expect(SpatialPreset.choices(canOpenFiles: true) == SpatialPreset.allCases)
    }

    @Test("The player bar settles on one layout at every width")
    func playerBarSettles() {
        // An upright 13-inch iPad leaves 808 points beside the sidebar. The bar used to flip between two
        // layouts from 804 to 819, and the app never finished opening.
        for width in 804...819 {
            #expect(PlayerBarLayoutTier(pageWidth: CGFloat(width)) == .compact)
        }
        // Everywhere else the bar changes where its own width passes 430, 780 and 1080.
        for width in 300...1600 where !(804...819).contains(width) {
            let tier = PlayerBarLayoutTier(pageWidth: CGFloat(width))
            let bar = CGFloat(width) - tier.sideMargin * 2
            let expected: PlayerBarLayoutTier = bar < 430 ? .ultraCompact : bar < 780 ? .compact : bar < 1080 ? .medium : .wide
            #expect(tier == expected)
        }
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

    @Test("On a touch screen, a swipe from the left edge goes back, and one from the right edge opens the menu")
    func edgeSwipe() {
        func swipe(from x: CGFloat = 10, _ dx: CGFloat, _ dy: CGFloat = 0, menu: Bool = false, inner: Bool = false) -> EdgeSwipe? {
            EdgeSwipe.action(
                startX: x, containerWidth: 402, translation: CGSize(width: dx, height: dy), isMenuOpen: menu, isInnerPage: inner, canGoBack: inner
            )
        }
        #expect(swipe(80, inner: true) == .back)
        #expect(swipe(from: 390, -80) == .openMenu)
        #expect(swipe(80) == nil)
        #expect(swipe(from: 200, 80, menu: true) == .closeMenu)
        // Too short, mostly up and down, or in the middle of the page, where rows of covers move sideways.
        #expect(swipe(30) == nil)
        #expect(swipe(80, 90) == nil)
        #expect(swipe(from: 200, 80) == nil)
        #expect(swipe(-80) == nil)
        #expect(swipe(-80, menu: true) == nil)
        // A drag starting inside the bottom player bar (e.g. scrubber) does not open the menu.
        #expect(
            EdgeSwipe.action(
                startX: 30,
                startY: 760,
                containerHeight: 844,
                containerWidth: 402,
                bottomExclusion: 100,
                translation: CGSize(width: 80, height: 0),
                isMenuOpen: false,
                isInnerPage: false,
                canGoBack: false
            ) == nil
        )
        #expect(
            EdgeSwipe.action(
                startX: 390,
                startY: 400,
                containerHeight: 844,
                containerWidth: 402,
                bottomExclusion: 100,
                translation: CGSize(width: -80, height: 0),
                isMenuOpen: false,
                isInnerPage: false,
                canGoBack: false
            ) == .openMenu
        )
    }

    @Test("Navigating to the same album or artist by browseId counts as the same page")
    func samePageByBrowseId() {
        let fromSearch = PlaylistSummary(id: "MPRE1", title: "OK Computer", subtitle: "Album • 1997", artworkURL: nil, isAlbum: true, browseId: "MPRE1")
        let fromTrackMenu = PlaylistSummary(id: "MPRE1", title: "OK Computer", subtitle: "Radiohead", artworkURL: URL(string: "https://example.com/a.jpg"), isAlbum: true, browseId: "MPRE1")
        let otherAlbum = PlaylistSummary(id: "MPRE2", title: "Kid A", subtitle: "Radiohead", artworkURL: nil, isAlbum: true, browseId: "MPRE2")
        #expect(SidebarDestination.album(fromSearch).isSamePage(as: .album(fromTrackMenu)))
        #expect(!SidebarDestination.album(fromSearch).isSamePage(as: .album(otherAlbum)))
        #expect(!SidebarDestination.album(fromSearch).isSamePage(as: .playlist(fromTrackMenu)))
    }

    @Test("On a touch screen, lyrics and the queue open in a small box above the player")
    func panelBox() {
        // The page of an upright 13-inch iPad, above the player bar.
        let iPad = PanelBox.frame(in: CGRect(x: 56, y: 24, width: 896, height: 1128))
        #expect(iPad == CGRect(x: 72, y: 596, width: 300, height: 540))
        // An iPhone, and an iPad on its side with little height left: never larger than the page.
        #expect(PanelBox.frame(in: CGRect(x: 56, y: 60, width: 346, height: 640)).size == CGSize(width: 300, height: 540))
        let low = PanelBox.frame(in: CGRect(x: 56, y: 24, width: 264, height: 300))
        #expect(low == CGRect(x: 72, y: 40, width: 232, height: 268))
    }

    @Test("The box grows out of the button that was tapped")
    func panelGrowsFromItsButton() {
        let box = CGRect(x: 600, y: 500, width: 300, height: 500)
        #expect(PanelBox.anchor(from: CGPoint(x: 750, y: 1100), in: box) == UnitPoint(x: 0.5, y: 1.2))
        // Opened from elsewhere, like the library: out of the corner next to the player.
        #expect(PanelBox.anchor(from: nil, in: box) == .bottomLeading)
    }

    @Test("Playlists, albums and artists are inner pages")
    func innerPages() {
        let summary = PlaylistSummary(id: "1", title: "Low Tide")
        #expect(SidebarDestination.playlist(summary).isInnerPage)
        #expect(SidebarDestination.album(summary).isInnerPage)
        #expect(!SidebarDestination.home.isInnerPage)
        #expect(!SidebarDestination.search.isInnerPage)
    }
}
