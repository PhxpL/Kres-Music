import RushCore
import SwiftUI

enum AppPlatform {
    case mac
    /// iPhone and iPad.
    case mobile

    static var current: AppPlatform {
        #if os(macOS)
        .mac
        #else
        .mobile
        #endif
    }
}

/// Features that not every device has. The one place that decides where they exist.
enum AppFeature: CaseIterable {
    case desktopLyrics, miniPlayer, menuBarControls, globalShortcuts, discord
    case phoneRemote, songNotifications, downloads, localLibrary, seeThroughWindow
    case party

    func isAvailable(on platform: AppPlatform = .current) -> Bool {
        switch self {
        case .party: true
        default: platform == .mac
        }
    }
}

extension RemoteControlConfig {
    /// A setting copied over from a Mac must not open a server on a phone.
    static func allowed(saved: Bool, on platform: AppPlatform = .current) -> Bool {
        saved && AppFeature.phoneRemote.isAvailable(on: platform)
    }
}

extension SidebarDestination {
    /// The pages under Library, in order.
    static func libraryPages(on platform: AppPlatform = .current) -> [SidebarDestination] {
        [.library, .likedMusic, .downloads, .localLibrary, .replay].filter { page in
            page.feature?.isAvailable(on: platform) ?? true
        }
    }

    private var feature: AppFeature? {
        switch self {
        case .downloads: .downloads
        case .localLibrary: .localLibrary
        default: nil
        }
    }
}

/// Where the player bar is.
enum PlayerBarPlace {
    /// Above the page. While the page scrolls it becomes a pill in the top corner.
    case top
    /// Below the page, within reach of a thumb. The pill goes into the sidebar, off the narrow page.
    case bottom

    /// A phone on its side is too low for a bar below the page, and its sidebar too short for the pill.
    static func on(phone: Bool, size: CGSize) -> PlayerBarPlace {
        phone && size.height > size.width ? .bottom : .top
    }
}

extension SpatialPreset {
    static func choices(canOpenFiles: Bool) -> [SpatialPreset] {
        canOpenFiles ? allCases : allCases.filter { $0 != .customIR }
    }
}
