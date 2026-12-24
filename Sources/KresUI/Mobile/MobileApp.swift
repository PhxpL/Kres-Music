#if os(iOS)
import RushCore
import SwiftUI

/// The iPhone and iPad app: the Mac's main screen, filling the display.
public struct MobileApp: App {
    @State private var appState = AppState.shared

    public init() {
        SessionPrivacy.purgeSavedCopies()
    }

    public var body: some Scene {
        WindowGroup {
            RootSplitView()
                .appSettingsAccess()
                .partyAccess()
                .environment(appState)
                .environment(\.rustGlassTintLevel, appState.glassTintLevel)
                .environment(\.rushReduceMotionOverride, appState.reduceMotionOverride)
                .preferredColorScheme(.dark)
        }
    }
}
#endif
