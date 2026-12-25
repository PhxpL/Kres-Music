import CoreGraphics
import RushCore
import Testing
@testable import KresUI

@Suite("Player fixes from the click test")
struct PlayerFixesTests {
    private func queue(_ ids: String) -> [Track] {
        ids.split(separator: " ").map { Track(id: String($0), title: String($0)) }
    }

    @Test("A queue row keeps its identity when the songs before it leave")
    func queueIdentity() {
        let before = QueueEntry.list(queue("a b c"))
        let after = QueueEntry.list(queue("b c"))
        #expect(after.map(\.id) == Array(before.map(\.id).dropFirst()))
        #expect(after.map(\.index) == [0, 1])
    }

    @Test("A song queued twice has two identities")
    func queueCopies() {
        #expect(Set(QueueEntry.list(queue("a b a")).map(\.id)).count == 3)
    }

    @Test("Speeds are not rounded to two digits")
    func speed() {
        #expect(playbackRateText(1.25) == "1.25x")
        #expect(playbackRateText(1) == "1x")
        #expect(playbackRateText(0.75) == "0.75x")
    }

    @Test("A level that rounds to nothing has no sign")
    func gain() {
        #expect(equalizerGainText(-0.3) == "0")
        #expect(equalizerGainText(0) == "0")
        #expect(equalizerGainText(3) == "+3")
        #expect(equalizerGainText(-2) == "-2")
    }

    @Test("The Mac's default window keeps every player control")
    func mediumBar() {
        #expect(FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 984, isTouch: false))
        #expect(!FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 900, isTouch: false))
        #expect(!FloatingGlassPlayerBar.mediumShowsAll(pageWidth: 984, isTouch: true))
    }

    @Test("A shelf's arrows go on from what is on screen")
    @MainActor
    func shelfPaging() {
        let paging = ShelfPaging()
        #expect(!paging.canGoBack)
        #expect(paging.next(count: 1) == 0)

        // Two wide columns of three: the third must stay within reach.
        paging.update(shown: [0, 1])
        #expect(paging.canGoForward(count: 3))
        #expect(paging.next(count: 3) == 2)

        // Scrolled by hand to the middle of the row.
        paging.update(shown: [8, 6, 7])
        #expect(paging.next(count: 20) == 9)
        #expect(paging.previous() == 3)

        // Between two items neither is whole.
        paging.update(shown: [])
        #expect(paging.shown == 6...8)

        paging.update(shown: [18, 19])
        #expect(paging.canGoBack && !paging.canGoForward(count: 20))
    }

    @Test("A card makes room for a second line of its title")
    func cardTitleLines() {
        let one = HomeCardSize(side: 160, textScale: 2, isTouch: true)
        let two = HomeCardSize(side: 160, textScale: 2, titleLines: 2, isTouch: true)
        #expect(two.height - one.height == 44)
        #expect(HomeCardSize(side: 160, textScale: 1, isTouch: true).textHeight == 42)
    }
}
