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
        #expect(SettingsPage.allCases.filter(\.needsSignIn) == [.lockScreen, .remote, .connections])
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
}
