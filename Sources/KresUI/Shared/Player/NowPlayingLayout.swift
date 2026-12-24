import SwiftUI

/// What the full-screen player shows: the cover alone, or lyrics or the queue beside it.
enum NowPlayingPane: String, CaseIterable, Identifiable {
    case cover = "Cover"
    case lyrics = "Lyrics"
    case queue = "Queue"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cover: "photo"
        case .lyrics: "quote.bubble"
        case .queue: "list.bullet"
        }
    }

    init(saved: String?) {
        self = saved.flatMap(Self.init(rawValue:)) ?? .cover
    }
}

struct NowPlayingLayout: Equatable, Sendable {
    let isStacked: Bool
    let compactChrome: Bool
    let artSize: CGFloat
    let columnWidth: CGFloat
    let horizontalPadding: CGFloat
    let columnSpacing: CGFloat
    /// Not on a phone, which has buttons for it, nor in a window too short for all of the controls.
    let showsVolume: Bool

    init(size: CGSize, pane: NowPlayingPane) {
        compactChrome = size.width < 680
        showsVolume = !compactChrome && size.height >= 722
        // What is left once the top row, a title of two lines and the controls have their place.
        // A cover up to 256 points gets smaller gaps.
        let height = max(size.height - (showsVolume ? 462 : 418), min(256, size.height - 394))
        if pane == .cover {
            isStacked = false
            horizontalPadding = compactChrome ? 24 : 48
            let room = min(height, size.width - horizontalPadding * 2)
            artSize = max(200, min(720, (room / 16).rounded(.down) * 16))
            columnWidth = min(size.width - horizontalPadding * 2, max(320, min(artSize, 480)))
            columnSpacing = 0
        } else if size.width < 740 {
            isStacked = true
            artSize = 72
            columnWidth = max(280, size.width - 36)
            horizontalPadding = 18
            columnSpacing = 14
        } else {
            let room = min(height, (size.width - 140) * 0.38)
            isStacked = false
            artSize = max(200, min(364, (max(200, min(364, room)) / 16).rounded(.down) * 16))
            columnWidth = min(364, max(268, artSize + 8))
            horizontalPadding = size.width >= 1000 ? 48 : 28
            columnSpacing = size.width >= 1000 ? 56 : 28
        }
    }
}
