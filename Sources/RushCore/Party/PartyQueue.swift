import Foundation

/// Whose song is whose at a party, and where a guest's next song goes.
///
/// Guests take turns: a guest's nth song goes before anyone's (n+1)th. Songs already waiting are
/// never re-sorted, so an order the host set by hand stays.
public struct PartyQueue: Sendable {
    public static let maxWaiting = 10
    private static let secondsBetweenSearches: TimeInterval = 1
    /// A tap can arrive just after newer results did.
    private static let rememberedSearches = 4

    /// By song id: the guest songs that wait, and the one playing.
    public private(set) var owners: [String: PartyGuest] = [:]
    /// What each guest was shown. Titles and covers come from here, never from a phone.
    private var offered: [UUID: [[Track]]] = [:]
    private var lastSearch: [UUID: Date] = [:]
    private static let secondsBetweenCheers: TimeInterval = 0.4
    private var lastCheer: [UUID: Date] = [:]

    public init() {}

    /// False when this guest searched less than a second ago.
    public mutating func startSearch(by guest: PartyGuest, at now: Date) -> Bool {
        if let last = lastSearch[guest.id], now.timeIntervalSince(last) < Self.secondsBetweenSearches { return false }
        lastSearch[guest.id] = now
        return true
    }

    /// False when this guest cheered a moment ago, so one phone can't cover the screen.
    public mutating func cheer(by guest: PartyGuest, at now: Date) -> Bool {
        if let last = lastCheer[guest.id], now.timeIntervalSince(last) < Self.secondsBetweenCheers { return false }
        lastCheer[guest.id] = now
        return true
    }

    public mutating func offer(_ results: [Track], to guest: PartyGuest) {
        offered[guest.id] = (offered[guest.id] ?? []).suffix(Self.rememberedSearches - 1) + [results]
    }

    /// `upcoming` holds the ids of waiting guest songs in order, `lead` the song playing or fading in.
    /// The offset counts from the first waiting guest song.
    public mutating func add(
        _ songId: String,
        by guest: PartyGuest,
        upcoming: [String],
        lead: String?
    ) -> Result<(track: Track, offset: Int), PartyRefusal> {
        guard let track = offered[guest.id]?.joined().first(where: { $0.id == songId }) else {
            return .failure(.unknownSong)
        }
        guard songId != lead, !upcoming.contains(songId) else { return .failure(.alreadyQueued) }
        guard upcoming.count(where: { owners[$0]?.id == guest.id }) < Self.maxWaiting else {
            return .failure(.tooManyWaiting)
        }
        let offset = offset(for: guest, upcoming: upcoming, lead: lead)
        owners[songId] = guest
        return .success((track, offset))
    }

    public func canRemove(_ songId: String, by guest: PartyGuest, upcoming: [String]) -> Bool {
        upcoming.contains(songId) && owners[songId]?.id == guest.id
    }

    /// Drops the names from songs that have played or were taken out.
    public mutating func sync(upcoming: [String], lead: String?) {
        let present = Set(upcoming).union([lead].compactMap(\.self))
        owners = owners.filter { present.contains($0.key) }
    }

    /// Returns the ids of that guest's songs.
    public mutating func forget(_ guest: PartyGuest) -> [String] {
        offered[guest.id] = nil
        lastSearch[guest.id] = nil
        lastCheer[guest.id] = nil
        let ids = owners.filter { $0.value.id == guest.id }.map(\.key)
        for id in ids { owners[id] = nil }
        return ids
    }

    private func offset(for guest: PartyGuest, upcoming: [String], lead: String?) -> Int {
        let line = upcoming.map { owners[$0]?.id }
        var songs: [UUID: Int] = [:]
        if let lead, let owner = owners[lead] { songs[owner.id] = 1 }
        let turn = (songs[guest.id] ?? 0) + line.count { $0 == guest.id } + 1
        for (index, owner) in line.enumerated() {
            guard let owner else { continue }
            songs[owner, default: 0] += 1
            if songs[owner, default: 0] > turn { return index }
        }
        return line.count
    }
}
