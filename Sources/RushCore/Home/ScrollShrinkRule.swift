/// Decides when the player bar gets out of the way. The full bar has its own room only at the top of a
/// page, so it is full there and small everywhere else, unless it was opened by hand.
public struct ScrollShrinkRule: Sendable {
    private static let full = 12.0
    private static let small = 24.0
    /// How far to scroll down before a bar opened by hand closes again.
    private static let afterOpening = 40.0

    private var isSmall = false
    /// The highest point since the bar was opened by hand.
    private var openedAt: Double?

    public init() {}

    /// Gives the page's new position and returns whether the bar should be small.
    public mutating func scrolled(to offset: Double, furthest: Double) -> Bool {
        // Pulling past either end and bouncing back is not scrolling.
        let position = min(max(offset, 0), max(furthest, 0))
        if position <= Self.full {
            reset()
        } else if let start = openedAt {
            openedAt = min(start, position)
            if position - start >= Self.afterOpening {
                openedAt = nil
                isSmall = true
            }
        } else if position > Self.small {
            isSmall = true
        }
        return isSmall
    }

    /// Full again: on a new page, or opened by hand further down.
    public mutating func reset(at offset: Double = 0) {
        isSmall = false
        openedAt = offset > Self.full ? offset : nil
    }
}
