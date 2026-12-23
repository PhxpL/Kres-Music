import SwiftUI

/// Opens Settings: a window on a Mac, a sheet on a phone.
/// One object for the life of the window, so handing it down never redraws a screen.
@MainActor
final class SettingsOpener {
    var action: () -> Void = {}

    nonisolated init() {}

    func callAsFunction() {
        action()
    }
}

private struct SettingsOpenerKey: EnvironmentKey {
    static let defaultValue = SettingsOpener()
}

extension EnvironmentValues {
    var showAppSettings: SettingsOpener {
        get { self[SettingsOpenerKey.self] }
        set { self[SettingsOpenerKey.self] = newValue }
    }
}

enum SystemDevice {
    /// Not an iPad, which has room for the Mac's layout.
    @MainActor
    static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }
}
