import Foundation

/// One time a song was heard for long enough to count.
public struct HeardSong: Equatable, Sendable {
    public let trackId: String
    public let title: String
    public let artist: String?
    public let startedAt: Date
    public let seconds: Double
    public let isWhole: Bool

    public init(trackId: String, title: String, artist: String?, startedAt: Date, seconds: Double, isWhole: Bool) {
        self.trackId = trackId
        self.title = title
        self.artist = artist?.isEmpty == true ? nil : artist
        self.startedAt = startedAt
        self.seconds = seconds
        self.isWhole = isWhole
    }
}

/// When and how someone listens, for one stretch of days.
public struct ListeningHabits: Equatable, Sendable {
    public struct Day: Identifiable, Equatable, Sendable {
        public let date: Date
        public let minutes: Double
        public var id: Date { date }

        public init(date: Date, minutes: Double) {
            self.date = date
            self.minutes = minutes
        }
    }

    /// Oldest first, without gaps, up to today.
    public let days: [Day]
    /// From midnight on.
    public let minutesByHour: [Double]
    /// In the order of the calendar's week.
    public let minutesByWeekday: [Double]
    public let minutes: Double
    /// The same number of days just before. Nil when the history does not reach back that far.
    public let minutesBefore: Double?
    /// Days in a row with music, up to today or yesterday.
    public let streak: Int
    public let longestStreak: Int
    /// Artists never heard before these days.
    public let newArtists: [String]
    /// The share of songs heard to the end.
    public let wholeShare: Double

    public var busiestHour: Int? { minutes > 0 ? minutesByHour.indices.max { minutesByHour[$0] < minutesByHour[$1] } : nil }

    /// `dayCount` nil takes the whole history.
    public init(_ history: [HeardSong], dayCount: Int?, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let first = history.map(\.startedAt).min().map(calendar.startOfDay) ?? today
        let start = dayCount.flatMap { calendar.date(byAdding: .day, value: 1 - $0, to: today) } ?? min(first, today)
        let heard = history.filter { $0.startedAt >= start && $0.startedAt <= now }

        var byDay: [Date: Double] = [:]
        var hours = [Double](repeating: 0, count: 24)
        var weekdays = [Double](repeating: 0, count: 7)
        for song in heard {
            let parts = calendar.dateComponents([.hour, .weekday], from: song.startedAt)
            byDay[calendar.startOfDay(for: song.startedAt), default: 0] += song.seconds / 60
            hours[parts.hour ?? 0] += song.seconds / 60
            weekdays[((parts.weekday ?? 1) - calendar.firstWeekday + 7) % 7] += song.seconds / 60
        }
        var days: [Day] = []
        var day = start
        while day <= today {
            days.append(Day(date: day, minutes: byDay[day] ?? 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            // A clock change must not move the day away from midnight.
            day = calendar.startOfDay(for: next)
        }
        self.days = days
        minutesByHour = hours
        minutesByWeekday = weekdays
        minutes = heard.reduce(0) { $0 + $1.seconds } / 60
        wholeShare = heard.isEmpty ? 0 : Double(heard.count { $0.isWhole }) / Double(heard.count)

        if let dayCount, let before = calendar.date(byAdding: .day, value: -dayCount, to: start), first <= before {
            minutesBefore = history.filter { $0.startedAt >= before && $0.startedAt < start }.reduce(0) { $0 + $1.seconds } / 60
        } else {
            minutesBefore = nil
        }

        let known = Set(history.filter { $0.startedAt < start }.compactMap(\.artist))
        var new: [String] = []
        for artist in heard.sorted(by: { $0.startedAt < $1.startedAt }).compactMap(\.artist)
        where !known.contains(artist) && !new.contains(artist) {
            new.append(artist)
        }
        newArtists = new

        // Streaks count over the whole history, or a short stretch would cut them.
        let musicDays = Set(history.map { calendar.startOfDay(for: $0.startedAt) })
        func previous(_ day: Date) -> Date {
            calendar.date(byAdding: .day, value: -1, to: day).map(calendar.startOfDay) ?? .distantPast
        }
        func run(endingAt day: Date) -> Int {
            var day = day, count = 0
            while musicDays.contains(day) {
                count += 1
                day = previous(day)
            }
            return count
        }
        streak = max(run(endingAt: today), run(endingAt: previous(today)))
        longestStreak = musicDays
            .filter { day in calendar.date(byAdding: .day, value: 1, to: day).map { !musicDays.contains(calendar.startOfDay(for: $0)) } ?? true }
            .map(run)
            .max() ?? 0
    }
}

/// What someone listened to around this day a while ago.
public struct TimeMachine: Equatable, Sendable {
    public enum When: Equatable, Hashable, Sendable {
        case weekAgo, monthsAgo(Int), yearsAgo(Int)
        /// Loved once, and not heard for two months.
        case forgotten
    }

    public struct Song: Identifiable, Equatable, Sendable {
        public let trackId: String
        public let title: String
        public let artist: String?
        public let plays: Int
        public var id: String { trackId }
    }

    public struct Stop: Identifiable, Equatable, Sendable {
        public let when: When
        /// The day in the middle. Nil for songs from any time.
        public let date: Date?
        public let songs: [Song]
        public var id: When { when }
    }

    /// Furthest back first. Stops with too little music are left out.
    public let stops: [Stop]

    private static let fewest = 3
    private static let most = 30

    public init(_ history: [HeardSong], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let first = history.map(\.startedAt).min() ?? now
        let years = max(calendar.dateComponents([.year], from: first, to: now).year ?? 0, 0) + 1

        // Three days to each side of a day long ago, and only the day itself for last week.
        var places: [(when: When, date: Date?, reach: Int)] = (1...years).reversed().map {
            (.yearsAgo($0), calendar.date(byAdding: .year, value: -$0, to: today), 3)
        }
        places += [6, 3, 1].map { (.monthsAgo($0), calendar.date(byAdding: .month, value: -$0, to: today), 3) }
        places.append((.weekAgo, calendar.date(byAdding: .day, value: -7, to: today), 0))

        var stops: [Stop] = places.compactMap { place in
            guard let date = place.date,
                  let start = calendar.date(byAdding: .day, value: -place.reach, to: date),
                  let end = calendar.date(byAdding: .day, value: place.reach + 1, to: date)
            else { return nil }
            let songs = Self.ranked(history.filter { $0.startedAt >= start && $0.startedAt < end })
            return songs.count < Self.fewest ? nil : Stop(when: place.when, date: date, songs: songs)
        }

        if let limit = calendar.date(byAdding: .day, value: -60, to: today) {
            let recent = Set(history.filter { $0.startedAt >= limit }.map(\.trackId))
            let songs = Self.ranked(history.filter { !recent.contains($0.trackId) }).filter { $0.plays >= 3 }
            if songs.count >= Self.fewest { stops.append(Stop(when: .forgotten, date: nil, songs: songs)) }
        }
        self.stops = stops
    }

    /// The most played first, and among equals the one heard first.
    private static func ranked(_ history: [HeardSong]) -> [Song] {
        let groups = Dictionary(grouping: history, by: \.trackId).values.compactMap { plays -> (Song, Date)? in
            guard let first = plays.min(by: { $0.startedAt < $1.startedAt }) else { return nil }
            return (Song(trackId: first.trackId, title: first.title, artist: first.artist, plays: plays.count), first.startedAt)
        }
        return groups
            .sorted { a, b in
                if a.0.plays != b.0.plays { return a.0.plays > b.0.plays }
                return a.1 != b.1 ? a.1 < b.1 : a.0.trackId < b.0.trackId
            }
            .prefix(most)
            .map(\.0)
    }
}

/// A card for an artist, which gets more precious the more they are heard.
public struct ArtistCard: Identifiable, Equatable, Sendable {
    public enum Tier: Int, CaseIterable, Comparable, Sendable {
        case bronze, silver, gold, diamond

        /// Songs of the artist that were played, counting each time.
        public var plays: Int {
            switch self {
            case .bronze: 5
            case .silver: 25
            case .gold: 100
            case .diamond: 300
            }
        }

        public static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }
    }

    public let artist: String
    public let plays: Int
    public let minutes: Int
    public let firstHeard: Date
    public let topSongId: String
    public let topSong: String
    /// Nil while there are too few plays for a card.
    public let tier: Tier?

    public var id: String { artist }

    public var next: Tier? { Tier.allCases.first { $0.plays > plays } }

    /// How far it is from this tier to the next.
    public var progress: Double {
        guard let next else { return 1 }
        let from = tier?.plays ?? 0
        return Double(plays - from) / Double(next.plays - from)
    }

    /// The most precious first.
    public static func collection(from history: [HeardSong]) -> [ArtistCard] {
        var byArtist: [String: [HeardSong]] = [:]
        for song in history {
            if let artist = song.artist { byArtist[artist, default: []].append(song) }
        }
        let cards: [ArtistCard] = byArtist.compactMap { ArtistCard(artist: $0.key, plays: $0.value) }
        return cards.sorted { a, b in
            a.plays == b.plays ? a.artist < b.artist : a.plays > b.plays
        }
    }

    private init?(artist: String, plays: [HeardSong]) {
        guard var first = plays.first?.startedAt else { return nil }
        var counts: [String: Int] = [:]
        var seconds = 0.0
        for song in plays {
            first = min(first, song.startedAt)
            counts[song.trackId, default: 0] += 1
            seconds += song.seconds
        }
        let most = counts.values.max() ?? 0
        guard let top = plays.first(where: { counts[$0.trackId] == most }) else { return nil }
        let count = plays.count
        self.artist = artist
        self.plays = count
        minutes = Int(seconds / 60)
        firstHeard = first
        topSongId = top.trackId
        topSong = top.title
        tier = Tier.allCases.last { $0.plays <= count }
    }
}
