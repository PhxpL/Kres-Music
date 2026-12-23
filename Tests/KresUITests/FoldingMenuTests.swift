import Testing
@testable import KresUI

struct FoldingMenuTests {
    @Test("A folded menu is as tall as its button, and an open one as tall as its icons")
    func height() {
        #expect(FoldingMenu<Never>.height(isOpen: false, icons: 400, reduceMotion: false) == FoldingMenu<Never>.width)
        #expect(FoldingMenu<Never>.height(isOpen: true, icons: 400, reduceMotion: false) == 400)
    }

    @Test("With less motion the menu only fades, so it keeps its height")
    func lessMotion() {
        #expect(FoldingMenu<Never>.height(isOpen: false, icons: 400, reduceMotion: true) == 400)
    }

    @Test("Icons that do not fit the screen are not cut off by the capsule")
    func shortScreen() {
        #expect(FoldingMenu<Never>.height(isOpen: true, icons: 700, room: 500, reduceMotion: false) == 500)
    }

    @Test("Explore and Search are beside the menu button, not in the menu")
    func cornerPages() {
        #expect(TouchMenuPages.corner == [.explore, .search])
        #expect(TouchMenuPages.folded.first == .home)
        #expect(Set(TouchMenuPages.folded).isDisjoint(with: TouchMenuPages.corner))
    }

    @Test("While the page is scrolled down, Explore is tucked into Search, and Search stays")
    func tucksAway() {
        #expect(TouchMenuPages.isTuckedAway(.explore, isScrolledDown: true))
        #expect(!TouchMenuPages.isTuckedAway(.explore, isScrolledDown: false))
        #expect(!TouchMenuPages.isTuckedAway(.search, isScrolledDown: true))
    }

    @Test("Both players below the page end near the screen's edge, at the same height")
    func playersNearEdge() {
        #expect(FloatingGlassPlayerBar.bottomGap(safeAreaBottom: 34) == -24)
        #expect(FloatingGlassPlayerBar.bottomGap(safeAreaBottom: 0) == FloatingGlassPlayerBar.topMargin)
    }

    @Test("The page keeps less room for a player that sits lower")
    func roomFollowsThePlayer() {
        #expect(FloatingGlassPlayerBar.sink(safeAreaBottom: 34) == 32)
        #expect(FloatingGlassPlayerBar.sink(safeAreaBottom: 0) == 0)
    }
}
