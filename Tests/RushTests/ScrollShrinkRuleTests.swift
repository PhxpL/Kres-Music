import RushCore
import Testing

@Suite("Player bar shrinks while scrolling")
struct ScrollShrinkRuleTests {
    /// Scrolls through the positions in turn and says whether the bar is small at the end.
    private func isSmall(after positions: [Double], pageLength: Double = 2_000) -> Bool {
        var rule = ScrollShrinkRule()
        var small = false
        for position in positions {
            small = rule.scrolled(to: position, furthest: pageLength)
        }
        return small
    }

    @Test func shrinksWhenScrollingDown() {
        #expect(isSmall(after: [10, 30]))
    }

    @Test func ignoresATinyNudge() {
        #expect(!isSmall(after: [5, 15, 20]))
    }

    /// The full bar has room only at the top; anywhere else it would lie over the page.
    @Test func staysSmallUntilTheTopIsReached() {
        #expect(isSmall(after: [200, 600, 300, 40]))
        #expect(isSmall(after: [600, 20]))
        #expect(!isSmall(after: [600, 10]))
    }

    @Test func isAlwaysFullAtTheTop() {
        #expect(!isSmall(after: [60, 0]))
        #expect(!isSmall(after: [60, -40]))
    }

    @Test func bouncingAtTheEndChangesNothing() {
        #expect(isSmall(after: [1_500, 2_120, 2_000], pageLength: 2_000))
        #expect(!isSmall(after: [0, 40, 5], pageLength: 0))
    }

    @Test func shrinksOnAShortPageToo() {
        #expect(isSmall(after: [20, 60, 90], pageLength: 90))
    }

    @Test func openedByHandItStaysOpenUntilTheNextScrollDown() {
        var rule = ScrollShrinkRule()
        _ = rule.scrolled(to: 600, furthest: 2_000)
        rule.reset(at: 600)
        let afterANudge = rule.scrolled(to: 610, furthest: 2_000)
        let afterScrolling = rule.scrolled(to: 660, furthest: 2_000)
        #expect(!afterANudge)
        #expect(afterScrolling)
    }
}
