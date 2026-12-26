import Foundation
import Testing
@testable import RushCore

@Suite("Whose turn it is at a party")
struct PartyQueueTests {
    private let mia = PartyGuest(id: UUID(), name: "Mia")
    private let leo = PartyGuest(id: UUID(), name: "Leo")

    private func song(_ id: String) -> Track { Track(id: id, title: id) }

    /// Offers the song, adds it, and puts it where the party says.
    private func add(_ id: String, by guest: PartyGuest, to line: inout [String], in party: inout PartyQueue, lead: String? = nil) throws {
        party.offer([song(id)], to: guest)
        let result = party.add(id, by: guest, upcoming: line, lead: lead)
        line.insert(id, at: try result.get().offset)
    }

    private func refusal(_ result: Result<(track: Track, offset: Int), PartyRefusal>) -> PartyRefusal? {
        if case .failure(let refusal) = result { refusal } else { nil }
    }

    @Test("Guests take turns however many songs one of them adds")
    func turns() throws {
        var party = PartyQueue()
        var line: [String] = []
        for id in ["M1", "M2", "M3"] { try add(id, by: mia, to: &line, in: &party) }
        for id in ["L1", "L2"] { try add(id, by: leo, to: &line, in: &party) }
        #expect(line == ["M1", "L1", "M2", "L2", "M3"])
    }

    @Test("The song playing now counts as its owner's turn")
    func playingCounts() throws {
        var party = PartyQueue()
        var line: [String] = []
        try add("M1", by: mia, to: &line, in: &party)
        try add("M2", by: mia, to: &line, in: &party)
        party.offer([song("L1")], to: leo)
        let result = party.add("L1", by: leo, upcoming: ["M2"], lead: "M1")
        #expect(try result.get().offset == 0)
    }

    @Test("An order the host set by hand stays")
    func hostOrderStays() throws {
        var party = PartyQueue()
        var line: [String] = []
        for id in ["M1", "M2", "M3"] { try add(id, by: mia, to: &line, in: &party) }
        line = ["M3", "M1", "M2"]
        try add("L1", by: leo, to: &line, in: &party)
        #expect(line == ["M3", "L1", "M1", "M2"])
    }

    @Test("A guest can add only songs the Mac showed them")
    func onlyOfferedSongs() {
        var party = PartyQueue()
        party.offer([song("M1")], to: mia)
        let result = party.add("M1", by: leo, upcoming: [], lead: nil)
        #expect(refusal(result) == .unknownSong)
    }

    @Test("A song that is waiting or playing is not added twice")
    func duplicates() throws {
        var party = PartyQueue()
        var line: [String] = []
        try add("M1", by: mia, to: &line, in: &party)
        party.offer([song("M1"), song("H1")], to: leo)
        let waiting = party.add("M1", by: leo, upcoming: line, lead: nil)
        #expect(refusal(waiting) == .alreadyQueued)
        let playing = party.add("H1", by: leo, upcoming: line, lead: "H1")
        #expect(refusal(playing) == .alreadyQueued)
    }

    @Test("Ten songs may wait per guest, and one that played makes room")
    func limit() throws {
        var party = PartyQueue()
        var line: [String] = []
        for number in 1...10 { try add("M\(number)", by: mia, to: &line, in: &party) }
        party.offer([song("M11")], to: mia)
        let eleventh = party.add("M11", by: mia, upcoming: line, lead: nil)
        #expect(refusal(eleventh) == .tooManyWaiting)
        line.removeFirst()
        party.sync(upcoming: line, lead: nil)
        let retry = party.add("M11", by: mia, upcoming: line, lead: nil)
        #expect(refusal(retry) == nil)
    }

    @Test("One search a second for each guest")
    func searchPace() {
        var party = PartyQueue()
        let start = Date(timeIntervalSince1970: 1_000_000)
        let first = party.startSearch(by: mia, at: start)
        let tooSoon = party.startSearch(by: mia, at: start + 0.5)
        let other = party.startSearch(by: leo, at: start + 0.5)
        let later = party.startSearch(by: mia, at: start + 1.1)
        #expect(first && !tooSoon && other && later)
    }

    @Test("Guests can take back only their own waiting songs")
    func ownSongsOnly() throws {
        var party = PartyQueue()
        var line: [String] = []
        try add("M1", by: mia, to: &line, in: &party)
        #expect(!party.canRemove("M1", by: leo, upcoming: line))
        #expect(party.canRemove("M1", by: mia, upcoming: line))
        party.sync(upcoming: [], lead: "M1")
        #expect(party.owners["M1"] == mia)
        #expect(!party.canRemove("M1", by: mia, upcoming: []))
    }

    @Test("Forgetting a guest names their songs and nobody else's")
    func forgetting() throws {
        var party = PartyQueue()
        var line: [String] = []
        for id in ["M1", "M2"] { try add(id, by: mia, to: &line, in: &party) }
        try add("L1", by: leo, to: &line, in: &party)
        let ids = party.forget(mia)
        #expect(Set(ids) == ["M1", "M2"])
        #expect(party.owners.values.map(\.name) == ["Leo"])
        let gone = party.add("M1", by: mia, upcoming: ["L1"], lead: nil)
        #expect(refusal(gone) == .unknownSong)
    }
}
