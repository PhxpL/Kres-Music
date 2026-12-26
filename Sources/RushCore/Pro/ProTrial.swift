import Foundation

/// The days in which everything in KresMusic Pro can be tried without a key.
public struct ProTrial: Equatable, Sendable {
    public static let days = 7

    public let start: Date
    /// The latest time this Mac has shown, so that turning its clock back does not add days.
    public let latest: Date

    /// Nil dates begin a trial now.
    public init(start: Date?, latest: Date?, now: Date) {
        self.start = min(start ?? now, now)
        self.latest = max(latest ?? now, now)
    }

    /// From 7 on the first day to 1 on the last, and 0 after it.
    public var daysLeft: Int {
        let left = Double(Self.days) - latest.timeIntervalSince(start) / 86_400
        return min(max(Int(left.rounded(.up)), 0), Self.days)
    }

    /// From 168 on the first hour down to 1 on the last, and 0 after it.
    public var hoursLeft: Int {
        let left = Double(Self.days * 24) - latest.timeIntervalSince(start) / 3_600
        return min(max(Int(left.rounded(.up)), 0), Self.days * 24)
    }
}
