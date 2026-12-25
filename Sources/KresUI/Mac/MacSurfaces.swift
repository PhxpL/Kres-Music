#if os(macOS)
/// Global shortcuts, the widget, desktop lyrics, the lock screen and the mini player.
@MainActor
final class MacSurfaces: AppSurfaces {
    func start(appState: AppState) {
        ShortcutManager.shared.registerHandlers(appState: appState)
        PlayerCommands.shared.listen(appState: appState)
        LockScreenWallpaper.shared.start(appState: appState)
        lyricsChanged(appState: appState)
        songChanged(appState: appState)
    }

    func lyricsChanged(appState: AppState) {
        DesktopLyricsWindow.shared.update(appState: appState)
    }

    func songChanged(appState: AppState) {
        WidgetPublisher.shared.update(from: appState)
    }

    func toggleMiniPlayer(appState: AppState) {
        MiniPlayerWindowController.shared.toggle(appState: appState)
    }

    var canCoverLockScreen: Bool { LockScreenSpace.isAvailable }

    func previewLockScreen(appState: AppState) {
        LockScreenWallpaper.shared.preview(appState: appState)
    }
}
#endif
