import Foundation
import Testing
@testable import KresUI

@Suite("Feature Customization & Desktop Lyrics Settings")
struct FeatureCustomizationTests {
    @Test("FeatureCustomizationStore defaults, clamping, persistence, and reset")
    @MainActor
    func customizationPersistence() {
        let suiteName = "kres.test.custom.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureCustomizationStore(defaults: defaults)
        // Global shortcuts are off by default — every feature is accessible directly from Settings/UI.
        #expect(store.globalShortcutsEnabled == false)
        #expect(store.showQuickActionsInSidebar == true)

        store.notchDisplayMode = .activeScreen
        store.notchWidthMode = .custom
        store.notchCustomWidth = 999 // clamped to 560
        #expect(store.notchCustomWidth == 560)

        store.quickSearchMaxResults = 15
        store.quickSearchDefaultAction = .playNext
        store.recognitionTimeoutSeconds = 18
        store.recognitionOnMatch = .autoPlay
        store.showExplicitBadges = false
        store.subsonicMaxBitrate = 320

        let reloaded = FeatureCustomizationStore(defaults: defaults)
        #expect(reloaded.notchDisplayMode == .activeScreen)
        #expect(reloaded.notchWidthMode == .custom)
        #expect(reloaded.notchCustomWidth == 560)
        #expect(reloaded.quickSearchMaxResults == 15)
        #expect(reloaded.quickSearchDefaultAction == .playNext)
        #expect(reloaded.recognitionTimeoutSeconds == 18)
        #expect(reloaded.recognitionOnMatch == .autoPlay)
        #expect(reloaded.showExplicitBadges == false)
        #expect(reloaded.subsonicMaxBitrate == 320)

        reloaded.resetNotchDefaults()
        #expect(reloaded.notchDisplayMode == .auto)
        #expect(reloaded.notchWidthMode == .autoFitPerSong)
    }

    @Test("DesktopLyricsSettings persists typography, alignment, shadow, and second-line options")
    @MainActor
    func desktopLyricsCustomization() {
        let suiteName = "kres.test.dlyrics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = DesktopLyricsSettings(defaults: defaults)
        settings.placement = .wallpaper
        settings.fontDesign = .serif
        settings.fontWeight = .heavy
        settings.fontSize = 48
        settings.textAlignment = .leading
        settings.colorMode = .softMint
        settings.shadowStrength = .subtle
        settings.secondLineMode = .translation
        settings.verticalOffset = 90
        settings.maxWidth = 1040

        let reloaded = DesktopLyricsSettings(defaults: defaults)
        #expect(reloaded.placement == .wallpaper)
        #expect(reloaded.fontDesign == .serif)
        #expect(reloaded.fontWeight == .heavy)
        #expect(reloaded.fontSize == 48)
        #expect(reloaded.textAlignment == .leading)
        #expect(reloaded.colorMode == .softMint)
        #expect(reloaded.shadowStrength == .subtle)
        #expect(reloaded.secondLineMode == .translation)
        #expect(reloaded.verticalOffset == 90)
        #expect(reloaded.maxWidth == 1040)
    }

    @Test("Cover & Lyrics Full Screen enters lyrics pane, collapses on Escape/exit, and resets when Now Playing closes")
    @MainActor
    func coverLyricsFullScreenLifecycle() {
        let state = AppState()
        #expect(state.isCoverLyricsFullScreen == false)

        state.nowPlayingPane = .queue
        state.enterCoverLyricsFullScreen()
        #expect(state.isCoverLyricsFullScreen == true)
        #expect(state.isNowPlayingExpanded == true)
        #expect(state.nowPlayingPane == .lyrics)

        state.exitCoverLyricsFullScreen()
        #expect(state.isCoverLyricsFullScreen == false)
        #expect(state.isNowPlayingExpanded == true)

        state.enterCoverLyricsFullScreen()
        #expect(state.isCoverLyricsFullScreen == true)
        state.isNowPlayingExpanded = false
        #expect(state.isCoverLyricsFullScreen == false)
    }
}
