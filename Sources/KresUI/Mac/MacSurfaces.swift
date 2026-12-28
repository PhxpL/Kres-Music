#if os(macOS)
import RushCore

/// Global shortcuts, the widget, desktop lyrics, the desktop pet, the trackpad, the lock screen and the mini player.
@MainActor
final class MacSurfaces: AppSurfaces {
    func start(appState: AppState) {
        ShortcutManager.shared.registerHandlers(appState: appState)
        PlayerCommands.shared.listen(appState: appState)
        LockScreenWallpaper.shared.start(appState: appState)
        DesktopPetWindow.shared.start(appState: appState)
        TrackpadBass.shared.start(appState: appState)
        NotchPlayerWindowController.shared.start(appState: appState)
        QuickSearchWindowController.shared.setExtraSearchProvider { [weak appState] query in
            guard let config = await MainActor.run(body: { appState?.subsonicConfig }) else { return [] }
            return (try? await SubsonicClient.search(config: config, query: query, songCount: 6)) ?? []
        }
        lyricsChanged(appState: appState)
        songChanged(appState: appState)
    }

    func lyricsChanged(appState: AppState) {
        DesktopLyricsWindow.shared.update(appState: appState)
        NotchPlayerWindowController.shared.update(appState: appState)
    }

    func songChanged(appState: AppState) {
        WidgetPublisher.shared.update(from: appState)
        NotchPlayerWindowController.shared.update(appState: appState)
    }

    func toggleMiniPlayer(appState: AppState) {
        MiniPlayerWindowController.shared.toggle(appState: appState)
    }

    func toggleQuickSearch(appState: AppState) {
        QuickSearchWindowController.shared.toggle(appState: appState)
    }

    func toggleNotchPlayer(appState: AppState) {
        NotchPlayerWindowController.shared.toggle(appState: appState)
    }

    func notchSettingsChanged(appState: AppState) {
        NotchPlayerWindowController.shared.update(appState: appState)
    }

    func toggleSongRecognition(appState: AppState) {
        SongRecognitionWindowController.shared.toggle(appState: appState)
    }

    func partyStageChanged(appState: AppState) { PartyStageWindow.shared.update(appState: appState) }

    func tryTrackpadBass(strength: Double) { TrackpadBass.shared.tryOut(strength: strength) }

    var canCoverLockScreen: Bool { LockScreenSpace.isAvailable }

    func previewLockScreen(appState: AppState) {
        LockScreenWallpaper.shared.preview(appState: appState)
    }
}
#endif
