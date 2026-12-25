/// What follows the player outside the main screen. A Mac has several; a phone has none.
@MainActor
protocol AppSurfaces: AnyObject {
    func start(appState: AppState)
    func lyricsChanged(appState: AppState)
    func songChanged(appState: AppState)
    func toggleMiniPlayer(appState: AppState)
    var canCoverLockScreen: Bool { get }
    func previewLockScreen(appState: AppState)
    func partyStageChanged(appState: AppState)
    /// One tap of the trackpad, as strong as chosen.
    func tryTrackpadBass(strength: Double)
}
