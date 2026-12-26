import Foundation
import Testing
@testable import RushCore

@Suite("Joining a party")
struct PartyGuestsTests {
    private func join(_ party: inout PartyGuests, _ name: String) throws -> (guest: PartyGuest, key: String) {
        let result = party.join(code: party.code, name: name)
        return try result.get()
    }

    private func refusal(_ result: Result<(guest: PartyGuest, key: String), PartyRefusal>) -> PartyRefusal? {
        if case .failure(let refusal) = result { refusal } else { nil }
    }

    @Test("Everyone can use the same code, and each guest gets a key of their own")
    func codeIsReusable() throws {
        var party = PartyGuests()
        let mia = try join(&party, "Mia")
        let leo = try join(&party, "Leo")
        #expect(mia.key != leo.key)
        #expect(party.guests.map(\.name) == ["Mia", "Leo"])
    }

    @Test("A wrong code lets nobody in")
    func wrongCode() {
        var party = PartyGuests()
        let result = party.join(code: "nope", name: "Mia")
        #expect(refusal(result) == .wrongCode)
        #expect(party.guests.isEmpty)
    }

    @Test("Only a guest's key is recognised, not the code")
    func keyFindsGuest() throws {
        var party = PartyGuests()
        let mia = try join(&party, "Mia")
        #expect(party.guest(withKey: mia.key)?.name == "Mia")
        #expect(party.guest(withKey: party.code) == nil)
    }

    @Test("Removing a guest replaces the code and leaves the others in")
    func removalChangesCode() throws {
        var party = PartyGuests()
        let mia = try join(&party, "Mia")
        let leo = try join(&party, "Leo")
        let oldCode = party.code
        party.remove(mia.guest.id)
        #expect(party.guest(withKey: mia.key) == nil)
        let again = party.join(code: oldCode, name: "Mia")
        #expect(refusal(again) == .wrongCode)
        #expect(party.guest(withKey: leo.key)?.name == "Leo")
    }

    @Test("Rotating the code invalidates old QR scans while keeping current guests connected")
    func rotateCodeKeepsGuests() throws {
        var party = PartyGuests()
        let mia = try join(&party, "Mia")
        let oldCode = party.code
        let newCode = party.rotateCode()
        #expect(newCode != oldCode)
        #expect(party.guest(withKey: mia.key)?.name == "Mia")
        let withOld = party.join(code: oldCode, name: "Leo")
        #expect(refusal(withOld) == .wrongCode)
        let withNew = try party.join(code: newCode, name: "Leo").get()
        #expect(party.guest(withKey: withNew.key)?.name == "Leo")
    }

    @Test("Guests cannot control playback unless explicitly granted temporary DJ access")
    func guestRemoteAccessDefaultOffAndToggleable() throws {
        var party = PartyGuests()
        let mia = try join(&party, "Mia")
        let leo = try join(&party, "Leo")

        #expect(!party.canControl(mia.guest.id))
        #expect(!party.canControl(leo.guest.id))
        #expect(!RemoteControlServer.isAllowed("next", for: .guest(mia.guest.id), guestCanControl: false))
        #expect(!RemoteControlServer.isAllowed("playpause", for: .guest(mia.guest.id), guestCanControl: false))
        #expect(!RemoteControlServer.isAllowed("queue-move", for: .guest(mia.guest.id), guestCanControl: false))
        #expect(!RemoteControlServer.isAllowed("queue-remove", for: .guest(mia.guest.id), guestCanControl: false))

        let granted = party.setCanControl(true, for: mia.guest.id)
        #expect(granted)
        #expect(party.canControl(mia.guest.id))
        #expect(!party.canControl(leo.guest.id))
        #expect(RemoteControlServer.isAllowed("next", for: .guest(mia.guest.id), guestCanControl: true))
        #expect(RemoteControlServer.isAllowed("playpause", for: .guest(mia.guest.id), guestCanControl: true))
        #expect(RemoteControlServer.isAllowed("queue-move", for: .guest(mia.guest.id), guestCanControl: true))
        #expect(RemoteControlServer.isAllowed("queue-remove", for: .guest(mia.guest.id), guestCanControl: true))
        // Sensitive host actions remain blocked even for DJ guests.
        #expect(!RemoteControlServer.isAllowed("toggle-private-session", for: .guest(mia.guest.id), guestCanControl: true))

        let revoked = party.setCanControl(false, for: mia.guest.id)
        #expect(revoked)
        #expect(!party.canControl(mia.guest.id))
    }

    @Test("The 31st guest is told the party is full")
    func full() throws {
        var party = PartyGuests()
        for number in 1...30 { _ = try join(&party, "Guest \(number)") }
        let result = party.join(code: party.code, name: "Late")
        #expect(refusal(result) == .partyFull)
    }

    @Test("Names are tidied, and blank ones refused")
    func names() {
        #expect(PartyGuests.cleanName("  Mia\n") == "Mia")
        #expect(PartyGuests.cleanName("Mi\u{0}a\r\n\u{2028}") == "Mia")
        #expect(PartyGuests.cleanName(" \n ") == nil)
        #expect(PartyGuests.cleanName("\u{200B}\u{200D}") == nil)
        #expect(PartyGuests.cleanName("\u{202E}aiM") == "aiM")
        #expect(PartyGuests.cleanName("มีอา🎉") == "มีอา🎉")
        #expect(PartyGuests.cleanName("👩‍👩‍👧‍👦") == "👩‍👩‍👧‍👦")
        #expect(PartyGuests.cleanName(String(repeating: "a", count: 50))?.count == 20)
        #expect(PartyGuests.cleanName("\u{3164}") == nil)
        #expect(PartyGuests.cleanName("\u{2800}") == nil)
        #expect(PartyGuests.cleanName(String(repeating: "\u{2060}", count: 20) + "Mia") == "Mia")
        #expect(PartyGuests.cleanName("\u{200F}\u{061C}Mia\u{200E}") == "Mia")
        let stacked = PartyGuests.cleanName("a" + String(repeating: "\u{0301}", count: 500))
        #expect((stacked?.unicodeScalars.count ?? .max) <= 80)

        var party = PartyGuests()
        let result = party.join(code: party.code, name: "  ")
        #expect(refusal(result) == .nameNeeded)
    }

    @Test("Two guests with one name can be told apart")
    func sameName() throws {
        var party = PartyGuests()
        _ = try join(&party, "Mia")
        _ = try join(&party, "Mia")
        #expect(party.guests.map(\.name) == ["Mia", "Mia 2"])
        _ = try join(&party, "Mi\u{200B}a")
        #expect(party.guests.last?.name.hasSuffix(" 3") == true)
    }
}
