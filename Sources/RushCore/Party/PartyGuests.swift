import Foundation

/// Someone who joined the party from their phone.
public struct PartyGuest: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let name: String
}

/// Why a guest's request was turned down. The phone page has a sentence for each.
public enum PartyRefusal: String, Error, Sendable {
    case wrongCode, partyFull, nameNeeded, tooManyWaiting, alreadyQueued, searchingTooFast, searchFailed, unknownSong
}

/// Decides who is at the party.
///
/// Unlike a pairing code, the party code works for everyone who scans it, until a guest is removed.
/// Nothing here is saved: guests and keys are gone when the party ends.
struct PartyGuests: Sendable {
    static let maxGuests = 30
    private static let maxNameLength = 20
    /// One visible character can hide hundreds of accents.
    private static let maxNameScalars = 80

    private(set) var code = RemotePairing.randomText(bytes: 16)
    private(set) var guests: [PartyGuest] = []
    private var guestIds: [String: UUID] = [:] // by fingerprint of the guest's key

    init() {}

    mutating func join(code: String, name: String) -> Result<(guest: PartyGuest, key: String), PartyRefusal> {
        guard code == self.code else { return .failure(.wrongCode) }
        guard let name = Self.cleanName(name) else { return .failure(.nameNeeded) }
        guard guests.count < Self.maxGuests else { return .failure(.partyFull) }
        let guest = PartyGuest(id: UUID(), name: unusedName(like: name))
        let key = RemotePairing.randomText(bytes: 32)
        guests.append(guest)
        guestIds[RemotePairing.hash(key)] = guest.id
        return .success((guest, key))
    }

    func guest(withKey key: String) -> PartyGuest? {
        guard let id = guestIds[RemotePairing.hash(key)] else { return nil }
        return guest(withId: id)
    }

    func guest(withId id: UUID) -> PartyGuest? {
        guests.first { $0.id == id }
    }

    /// Also replaces the code, so the removed guest cannot scan the old one again.
    mutating func remove(_ id: UUID) {
        guests.removeAll { $0.id == id }
        guestIds = guestIds.filter { $0.value != id }
        code = RemotePairing.randomText(bytes: 16)
    }

    /// Nil when nothing readable is left.
    static func cleanName(_ raw: String) -> String? {
        let kept = raw.unicodeScalars.filter { !isUnwanted($0) }
        let trimmed = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespacesAndNewlines)
        let isReadable = trimmed.unicodeScalars.contains {
            !$0.properties.isWhitespace && $0.properties.generalCategory != .format
        }
        guard isReadable else { return nil }
        let short = String(trimmed.prefix(maxNameLength)).unicodeScalars.prefix(maxNameScalars)
        return String(String.UnicodeScalarView(short))
    }

    /// Control characters, line breaks, and marks that flip the direction of the text around them.
    /// Joiners stay: family emoji and several scripts need them.
    private static func isUnwanted(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: true
        default: (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        }
    }

    private func unusedName(like name: String) -> String {
        let taken = Set(guests.map(\.name))
        guard taken.contains(name) else { return name }
        var number = 2
        while taken.contains("\(name) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}
