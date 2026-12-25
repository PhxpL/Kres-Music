import Foundation
import Testing
@testable import RushCore

@Suite("Trying KresMusic Pro")
struct ProTrialTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func after(_ days: Double) -> Date { start.addingTimeInterval(days * 86_400) }

    @Test("Seven full days, counted down", arguments: [(0.0, 7), (0.5, 7), (1.5, 6), (6.99, 1), (7.0, 0), (400.0, 0)])
    func countsDown(days: Double, left: Int) {
        #expect(ProTrial(start: start, latest: nil, now: after(days)).daysLeft == left)
    }

    @Test("It begins on first use, and turning the clock back adds nothing")
    func clock() {
        #expect(ProTrial(start: nil, latest: nil, now: start).daysLeft == 7)
        #expect(ProTrial(start: start, latest: after(8), now: after(1)).daysLeft == 0)
        #expect(ProTrial(start: start, latest: after(8), now: after(-30)).daysLeft == 0)
    }
}
