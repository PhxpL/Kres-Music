import Foundation
import Testing
@testable import KresUI

@Suite("Home & Player Customization")
struct HomeAndPlayerCustomizationTests {
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "com.kresmusic.tests.homeplayer.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test("Home, player, lyrics, and playback defaults and persistence")
    @MainActor
    func defaultsAndPersistence() {
        let defaults = makeDefaults("persist")
        let store = FeatureCustomizationStore(defaults: defaults)

        #expect(store.hideRecents == false)
        #expect(store.hideTopPicks == false)
        #expect(store.hideFindYourMood == false)
        #expect(store.hideCategoryChips == false)
        #expect(store.hideVideosFromHome == false)
        #expect(store.playerLayout == .classic)
        #expect(store.showBestPart == true)
        #expect(store.artTransition == true)
        #expect(store.hideVolumeBar == false)
        #expect(store.hideLyricsPreview == false)
        #expect(store.blurUnfocusedLyrics == true)
        #expect(store.mixAlbumTracks == false)

        store.hideRecents = true
        store.hideTopPicks = true
        store.hideFindYourMood = true
        store.hideCategoryChips = true
        store.hideVideosFromHome = true
        store.playerLayout = .centered
        store.showBestPart = false
        store.artTransition = false
        store.hideVolumeBar = true
        store.hideLyricsPreview = true
        store.blurUnfocusedLyrics = false
        store.mixAlbumTracks = true

        let reloaded = FeatureCustomizationStore(defaults: defaults)
        #expect(reloaded.hideRecents == true)
        #expect(reloaded.hideTopPicks == true)
        #expect(reloaded.hideFindYourMood == true)
        #expect(reloaded.hideCategoryChips == true)
        #expect(reloaded.hideVideosFromHome == true)
        #expect(reloaded.playerLayout == .centered)
        #expect(reloaded.showBestPart == false)
        #expect(reloaded.artTransition == false)
        #expect(reloaded.hideVolumeBar == true)
        #expect(reloaded.hideLyricsPreview == true)
        #expect(reloaded.blurUnfocusedLyrics == false)
        #expect(reloaded.mixAlbumTracks == true)
    }

    @Test("BackupManager round-trips all 12 new keys and excludes Spotify cookie")
    func backupRoundTripAndSecretExclusion() throws {
        let source = makeDefaults("backup-src")
        source.set(true, forKey: "rush.home.hideRecents")
        source.set(true, forKey: "rush.home.hideTopPicks")
        source.set(true, forKey: "rush.home.hideFindYourMood")
        source.set(true, forKey: "rush.home.hideCategoryChips")
        source.set(true, forKey: "rush.home.hideVideosFromHome")
        source.set("centered", forKey: "rush.player.layout")
        source.set(false, forKey: "rush.player.showBestPart")
        source.set(false, forKey: "rush.player.artTransition")
        source.set(true, forKey: "rush.player.hideVolumeBar")
        source.set(true, forKey: "rush.player.hideLyricsPreview")
        source.set(false, forKey: "rush.lyrics.blurUnfocused")
        source.set(true, forKey: "rush.playback.mixAlbumTracks")
        // Secret Spotify cookie must never be backed up or restored.
        source.set("SECRET_SP_DC", forKey: "rush.spotify.spDc")

        #expect(!BackupManager.allowedKeys.contains("rush.spotify.spDc"))

        let data = try BackupManager.exportJSON(from: source)
        let raw = String(bytes: data, encoding: .utf8) ?? ""
        #expect(!raw.contains("SECRET_SP_DC"))
        #expect(!raw.contains("rush.spotify.spDc"))

        let target = makeDefaults("backup-dst")
        let restored = try BackupManager.importJSON(data, into: target)
        #expect(restored == 12)
        #expect(target.bool(forKey: "rush.home.hideRecents") == true)
        #expect(target.bool(forKey: "rush.home.hideTopPicks") == true)
        #expect(target.bool(forKey: "rush.home.hideFindYourMood") == true)
        #expect(target.bool(forKey: "rush.home.hideCategoryChips") == true)
        #expect(target.bool(forKey: "rush.home.hideVideosFromHome") == true)
        #expect(target.string(forKey: "rush.player.layout") == "centered")
        #expect(target.bool(forKey: "rush.player.showBestPart") == false)
        #expect(target.bool(forKey: "rush.player.artTransition") == false)
        #expect(target.bool(forKey: "rush.player.hideVolumeBar") == true)
        #expect(target.bool(forKey: "rush.player.hideLyricsPreview") == true)
        #expect(target.bool(forKey: "rush.lyrics.blurUnfocused") == false)
        #expect(target.bool(forKey: "rush.playback.mixAlbumTracks") == true)
        #expect(target.string(forKey: "rush.spotify.spDc") == nil)
    }

    @Test("FeatureCustomizationStore.resetAll restores defaults and persists them")
    @MainActor
    func resetAllRestoresDefaults() {
        let defaults = makeDefaults("reset")
        let store = FeatureCustomizationStore(defaults: defaults)

        store.hideRecents = true
        store.hideTopPicks = true
        store.hideFindYourMood = true
        store.hideCategoryChips = true
        store.hideVideosFromHome = true
        store.playerLayout = .centered
        store.showBestPart = false
        store.artTransition = false
        store.hideVolumeBar = true
        store.hideLyricsPreview = true
        store.blurUnfocusedLyrics = false
        store.mixAlbumTracks = true
        store.notchDisplayMode = .activeScreen
        store.quickSearchMaxResults = 20
        store.recognitionOnMatch = .autoPlay
        store.globalShortcutsEnabled = true

        store.resetAll()

        let reloaded = FeatureCustomizationStore(defaults: defaults)
        #expect(reloaded.hideRecents == false)
        #expect(reloaded.hideTopPicks == false)
        #expect(reloaded.hideFindYourMood == false)
        #expect(reloaded.hideCategoryChips == false)
        #expect(reloaded.hideVideosFromHome == false)
        #expect(reloaded.playerLayout == .classic)
        #expect(reloaded.showBestPart == true)
        #expect(reloaded.artTransition == true)
        #expect(reloaded.hideVolumeBar == false)
        #expect(reloaded.hideLyricsPreview == false)
        #expect(reloaded.blurUnfocusedLyrics == true)
        #expect(reloaded.mixAlbumTracks == false)
        #expect(reloaded.notchDisplayMode == .auto)
        #expect(reloaded.quickSearchMaxResults == 12)
        #expect(reloaded.recognitionOnMatch == .showCard)
        #expect(reloaded.globalShortcutsEnabled == false)
    }
}
