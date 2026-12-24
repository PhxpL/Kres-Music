import CoreGraphics
import Testing
@testable import KresUI

@Suite("The full-screen player's sizes")
struct NowPlayingLayoutTests {
    private static let screens = [
        CGSize(width: 402, height: 778), CGSize(width: 375, height: 647), // iPhone
        CGSize(width: 1032, height: 1330), CGSize(width: 1376, height: 990), // iPad
        CGSize(width: 1512, height: 940), CGSize(width: 940, height: 600) // Mac
    ]

    @Test("Alone, the cover and its controls fit on every screen", arguments: screens)
    func coverFits(size: CGSize) {
        let layout = NowPlayingLayout(size: size, pane: .cover)
        #expect(layout.artSize + layout.horizontalPadding * 2 <= size.width)
        // Measured in the running app, with a title of two lines.
        let gaps: CGFloat = layout.artSize < 260 ? 14 : 22
        let controls = 307 + gaps * 3 + (layout.showsVolume ? 22 + gaps : 0)
        #expect(layout.artSize + controls + 36 <= size.height)
        #expect(layout.columnWidth + layout.horizontalPadding * 2 <= size.width)
        #expect(!layout.isStacked)
    }

    @Test("Alone, the cover is larger than beside lyrics", arguments: screens)
    func coverIsLarger(size: CGSize) {
        #expect(NowPlayingLayout(size: size, pane: .cover).artSize >= NowPlayingLayout(size: size, pane: .lyrics).artSize)
    }

    @Test("The cover grows with the screen")
    func coverSizes() {
        #expect(NowPlayingLayout(size: CGSize(width: 402, height: 778), pane: .cover).artSize == 352)
        #expect(NowPlayingLayout(size: CGSize(width: 1512, height: 940), pane: .cover).artSize == 464)
        #expect(NowPlayingLayout(size: CGSize(width: 2560, height: 1400), pane: .cover).artSize == 720)
    }

    @Test("Beside lyrics or the queue, the sizes are what they were")
    func oldSizes() {
        let wide = NowPlayingLayout(size: CGSize(width: 1512, height: 940), pane: .lyrics)
        #expect(wide.artSize == 352 && wide.columnWidth == 360 && wide.horizontalPadding == 48)
        let narrow = NowPlayingLayout(size: CGSize(width: 402, height: 780), pane: .queue)
        #expect(narrow.isStacked && narrow.compactChrome && narrow.artSize == 72)
    }

    @Test("A saved choice that no longer exists opens the cover")
    func savedPane() {
        #expect(NowPlayingPane(saved: nil) == .cover)
        #expect(NowPlayingPane(saved: "Lyrics") == .lyrics)
        #expect(NowPlayingPane(saved: "Something") == .cover)
    }
}
