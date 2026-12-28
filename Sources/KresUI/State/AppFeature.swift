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
    case desktopLyrics, lockScreen, miniPlayer, menuBarControls, globalShortcuts, discord
    case phoneRemote, songNotifications, downloads, localLibrary, seeThroughWindow
    case party
    case visualizer, turntable, trackpadBass, desktopPet, karaokeScore, partyScreen, support

    func isAvailable(on platform: AppPlatform = .current) -> Bool {
        switch self {
        case .party: true
        // Nothing in the app can download a song yet, so its page would always be empty.
        case .downloads: false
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
    /// Below the page, within reach of a thumb. The pill stays in the bottom right corner.
    case bottom
}

extension SpatialPreset {
    static func choices(canOpenFiles: Bool) -> [SpatialPreset] {
        canOpenFiles ? allCases : allCases.filter { $0 != .customIR }
    }
}

/// Lyrics or the queue on a touch screen: a small box at the bottom left, above the player bar.
enum PanelBox {
    static let margin: CGFloat = 16

    static func frame(in page: CGRect) -> CGRect {
        var limit = CGSize(width: 300, height: 540)
        #if os(iOS)
        // An iPad has room for whole titles and a longer queue.
        if page.width >= 700, page.height >= 700 {
            limit = CGSize(width: 380, height: 760)
        }
        #endif
        let size = CGSize(
            width: max(0, min(limit.width, page.width - margin * 2)),
            height: max(0, min(limit.height, page.height - margin * 2))
        )
        return CGRect(
            origin: CGPoint(x: page.minX + margin, y: page.maxY - margin - size.height), size: size
        )
    }

    /// The point the box grows out of, which may be outside of it.
    static func anchor(from button: CGPoint?, in box: CGRect) -> UnitPoint {
        guard let button, box.width > 0, box.height > 0 else { return .bottomLeading }
        return UnitPoint(x: (button.x - box.minX) / box.width, y: (button.y - box.minY) / box.height)
    }
}

/// What a finger moving sideways from the edge of a touch screen does. Back is on the left, the menu on the right.
enum EdgeSwipe: Equatable {
    case back, openMenu, closeMenu

    static func action(
        startX: CGFloat,
        startY: CGFloat = 0,
        containerHeight: CGFloat = .infinity,
        containerWidth: CGFloat,
        bottomExclusion: CGFloat = 0,
        translation: CGSize,
        isMenuOpen: Bool,
        isInnerPage: Bool,
        canGoBack: Bool
    ) -> EdgeSwipe? {
        guard abs(translation.width) > 50, abs(translation.width) > abs(translation.height) * 2 else { return nil }
        if isMenuOpen { return translation.width > 0 ? .closeMenu : nil }
        // Ignore drags that begin over the bottom player bar (e.g. scrubbing from the left edge).
        if bottomExclusion > 0, containerHeight.isFinite, startY >= containerHeight - bottomExclusion { return nil }
        // From the edges only. Further in, rows of covers move sideways.
        if translation.width < 0 {
            return startX > containerWidth - RushTheme.collapsedSidebarWidth ? .openMenu : nil
        }
        return startX < RushTheme.collapsedSidebarWidth && isInnerPage && canGoBack ? .back : nil
    }
}

extension SidebarDestination {
    /// Opened from another page and not from the sidebar.
    var isInnerPage: Bool {
        switch self {
        case .playlist, .album, .artist: true
        default: false
        }
    }
}
