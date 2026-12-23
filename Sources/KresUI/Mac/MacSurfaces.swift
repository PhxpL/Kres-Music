#if os(macOS)
/// Global shortcuts, the widget, desktop lyrics and the mini player.
@MainActor
final class MacSurfaces: AppSurfaces {
    func start(appState: AppState) {
        ShortcutManager.shared.registerHandlers(appState: appState)
        PlayerCommands.shared.listen(appState: appState)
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

    func showParty() {
        PartyWindow.show()
    }
}
#endif
