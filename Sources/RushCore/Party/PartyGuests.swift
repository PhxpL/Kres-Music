import Foundation

/// Someone who joined the party from their phone.
public struct PartyGuest: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let canControl: Bool

    public init(id: UUID, name: String, canControl: Bool = false) {
        self.id = id
        self.name = name
        self.canControl = canControl
    }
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

    /// Replaces the join code without removing existing guests (they keep their keys).
    mutating func rotateCode() -> String {
        code = RemotePairing.randomText(bytes: 16)
        return code
    }

    func canControl(_ id: UUID) -> Bool {
        guests.first { $0.id == id }?.canControl ?? false
    }

    @discardableResult
    mutating func setCanControl(_ allowed: Bool, for id: UUID) -> Bool {
        guard let idx = guests.firstIndex(where: { $0.id == id }) else { return false }
        let current = guests[idx]
        guests[idx] = PartyGuest(id: current.id, name: current.name, canControl: allowed)
        return true
    }

    /// Nil when nothing readable is left.
    static func cleanName(_ raw: String) -> String? {
        let kept = raw.unicodeScalars.filter { !isUnwanted($0) }.drop { !isVisible($0) }
        guard !kept.isEmpty else { return nil }
        let trimmed = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespacesAndNewlines)
        let short = String(trimmed.prefix(maxNameLength)).unicodeScalars.prefix(maxNameScalars)
        return String(String.UnicodeScalarView(short))
    }

    /// Control characters, line breaks, and marks that flip the direction of the text around them.
    /// Joiners stay: family emoji and several scripts need them.
    private static func isUnwanted(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: true
        default: scalar.properties.isBidiControl
        }
    }

    private static func isVisible(_ scalar: Unicode.Scalar) -> Bool {
        let properties = scalar.properties
        return !properties.isWhitespace && !properties.isDefaultIgnorableCodePoint && scalar != "\u{2800}" // blank Braille
    }

    /// Names that look the same on screen look the same here.
    private static func visible(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.filter { isVisible($0) || $0.properties.isWhitespace }))
    }

    private func unusedName(like name: String) -> String {
        let taken = Set(guests.map { Self.visible($0.name) })
        let shown = Self.visible(name)
        guard taken.contains(shown) else { return name }
        var number = 2
        while taken.contains("\(shown) \(number)") { number += 1 }
        return "\(name) \(number)"
    }
}
