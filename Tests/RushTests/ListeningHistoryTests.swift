import Foundation
import Testing
@testable import RushCore

@Suite("Listening history")
struct ListeningHistoryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = 2
        return calendar
    }()

    /// Wednesday, 15:00.
    private var now: Date { date(2027, 12, 29, 15) }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func song(_ id: String, _ when: Date, artist: String? = "Mira", seconds: Double = 180, isWhole: Bool = true) -> HeardSong {
        HeardSong(trackId: id, title: id, artist: artist, startedAt: when, seconds: seconds, isWhole: isWhole)
    }

    @Test("Hours, weekdays and days add up")
    func habits() {
        let history = [
            song("a", date(2027, 12, 29, 9)), song("b", date(2027, 12, 28, 9), isWhole: false),
            song("c", date(2027, 12, 27, 22), artist: "Ola"), song("old", date(2027, 11, 1), artist: "Ola")
        ]
        let habits = ListeningHabits(history, dayCount: 7, now: now, calendar: calendar)
        #expect(habits.days.count == 7)
        #expect(habits.minutes == 9)
        #expect(habits.minutesByHour[9] == 6)
        #expect(habits.busiestHour == 9)
        #expect(habits.minutesByWeekday == [3, 3, 3, 0, 0, 0, 0])
        #expect(habits.newArtists == ["Mira"])
        #expect(abs(habits.wholeShare - 2.0 / 3) < 0.001)
        #expect(habits.minutesBefore == 0)
        #expect(habits.streak == 3)
    }

    @Test("A streak holds until the end of the next day, and clock changes do not break it")
    func streaks() {
        // The clocks change on 31 October 2027.
        let october = (27...31).map { song("a", date(2027, 10, $0)) } + (1...3).map { song("a", date(2027, 11, $0)) }
        let before = ListeningHabits(october, dayCount: 30, now: date(2027, 11, 4, 8), calendar: calendar)
        #expect(before.streak == 8)
        #expect(before.days.count == 30)
        let later = ListeningHabits(october, dayCount: 7, now: date(2027, 11, 5, 8), calendar: calendar)
        #expect(later.streak == 0)
        #expect(later.longestStreak == 8)
    }

    @Test("Nothing heard gives zeros and no comparison")
    func empty() {
        let habits = ListeningHabits([], dayCount: nil, now: now, calendar: calendar)
        #expect(habits.days.count == 1)
        #expect(habits.busiestHour == nil)
        #expect(habits.minutesBefore == nil)
        #expect(TimeMachine([], now: now, calendar: calendar).stops.isEmpty)
        #expect(ArtistCard.collection(from: []).isEmpty)
    }

    @Test("Goes back a year, with the most played song first")
    func yearAgo() throws {
        var history = ["a", "b", "c"].map { song($0, date(2026, 12, 28)) }
        history.append(song("c", date(2026, 12, 31)))
        history.append(song("far", date(2026, 12, 20)))
        let stop = try #require(TimeMachine(history, now: now, calendar: calendar).stops.first)
        #expect(stop.when == .yearsAgo(1))
        #expect(stop.songs.map(\.trackId) == ["c", "a", "b"])
        #expect(stop.songs[0].plays == 2)
    }

    @Test("Leaves out days with too few songs, and finds favourites that were forgotten")
    func forgotten() {
        var history = [song("x", date(2027, 11, 29)), song("y", date(2027, 11, 29))]
        for id in ["a", "b", "c"] {
            history += (1...3).map { song(id, date(2027, 5, $0)) }
        }
        history.append(song("a", date(2027, 12, 20)))
        history += (1...3).map { song("d", date(2027, 5, $0)) }
        let stops = TimeMachine(history, now: now, calendar: calendar).stops
        #expect(stops.map(\.when) == [.forgotten])
        #expect(Set(stops[0].songs.map(\.trackId)) == ["b", "c", "d"])
    }

    @Test("Cards grow with the plays")
    func cards() {
        let mira = (0..<30).map { song($0 < 20 ? "hit" : "other", date(2027, 12, 1).addingTimeInterval(Double($0) * 600)) }
        let ola = (0..<2).map { song("s\($0)", date(2027, 12, 2), artist: "Ola") }
        let cards = ArtistCard.collection(from: mira + ola + [song("n", now, artist: "")])
        #expect(cards.map(\.artist) == ["Mira", "Ola"])
        #expect(cards[0].tier == .silver)
        #expect(cards[0].topSong == "hit")
        #expect(cards[0].next == .gold)
        #expect(abs(cards[0].progress - 5.0 / 75) < 0.001)
        #expect(cards[1].tier == nil)
        #expect(cards[1].progress == 0.4)
    }
}
