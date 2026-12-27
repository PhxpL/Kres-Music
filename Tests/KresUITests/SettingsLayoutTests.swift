import SwiftUI
import Testing
@testable import KresUI

@MainActor
struct SettingsLayoutTests {
    @Test("A settings row with no control still shows its name")
    func rowWithoutControl() {
        let renderer = ImageRenderer(content: SideOrBelow { Color.white.frame(height: 20) }.frame(width: 100))
        renderer.scale = 1
        #expect(renderer.cgImage?.height == 20)
    }

    @Test("A guest is locked out of the extras, but can still turn off one that is on")
    func guestLimits() {
        #expect(SettingsPage.allCases.filter(\.needsSignIn) == [.remote, .connections])
        #expect(SettingsPage.remote.isLocked(signedIn: false, inUse: false))
        #expect(!SettingsPage.remote.isLocked(signedIn: false, inUse: true))
        #expect(!SettingsPage.remote.isLocked(signedIn: true, inUse: false))
        #expect(!SettingsPage.playback.isLocked(signedIn: false, inUse: false))
    }

    @Test("The sidebar marks the last section whose heading reached the top")
    func currentSection() {
        let shown: [SettingsPage] = [.account, .general, .appearance]
        #expect(SettingsPage.current(in: shown, passed: []) == .account)
        #expect(SettingsPage.current(in: shown, passed: [.account, .general]) == .general)
        #expect(SettingsPage.current(in: shown, passed: [.privacy]) == .account)
        #expect(SettingsPage.current(in: [], passed: [.account]) == nil)
    }

    @Test("Settings sidebar places Support at the top followed by core features")
    func sidebarOrderAndSupportSearch() {
        #expect(SettingsPage.sidebarOrder == [
            .update,
            .account,
            .support, .howToUse,
            .playback, .appearance, .lyrics, .desktopLyrics, .notch, .quickSearch, .miniPlayer, .desktopPet, .lockScreen,
            .connections, .remote, .shortcuts,
            .general, .privacy, .network
        ])
        #expect(SettingsPage.support.matches("donate", on: .mac))
        #expect(SettingsPage.support.matches("support", on: .mac))
        #expect(SettingsPage.support.matches("open source", on: .mac))
        #expect(SettingsPage.support.matches("free", on: .mac))
        #expect(SettingsPage.notch.matches("notch", on: .mac))
        #expect(SettingsPage.quickSearch.matches("shazam", on: .mac))
        #expect(SettingsPage.quickSearch.matches("quick search", on: .mac))
        #expect(SettingsPage.desktopLyrics.matches("wallpaper", on: .mac))
        #expect(SettingsPage.desktopPet.matches("pet", on: .mac))
        #expect(SettingsPage.miniPlayer.matches("mini player", on: .mac))
    }

    @Test("Software Update section appears at the very top only when an update exists")
    func updateSectionVisibility() {
        let withoutUpdate = SettingsPage.sidebarSections(for: SettingsPage.available(on: .mac, hasUpdate: false))
        #expect(!withoutUpdate.flatMap(\.items).contains(.update))
        #expect(withoutUpdate.first?.category == .about)
        #expect(withoutUpdate.first?.items == [.support, .howToUse])

        let withUpdate = SettingsPage.sidebarSections(for: SettingsPage.available(on: .mac, hasUpdate: true))
        #expect(withUpdate.first?.category == .updates)
        #expect(withUpdate.first?.items == [.update])
    }

    @Test("Account is never duplicated inside sidebar sections even when matched by search")
    func accountNotDuplicatedInSidebarSections() {
        let matched = SettingsPage.allCases.filter { $0.matches("Spotify", on: .mac) }
        #expect(matched.contains(.account))
        let sections = SettingsPage.sidebarSections(for: matched)
        #expect(!sections.flatMap(\.items).contains(.account))

        let allSections = SettingsPage.sidebarSections(for: SettingsPage.allCases)
        #expect(!allSections.flatMap(\.items).contains(.account))
        #expect(allSections.map(\.category) == [.updates, .about, .listening, .connected, .system])
        #expect(allSections.first?.items == [.update])
    }
}
