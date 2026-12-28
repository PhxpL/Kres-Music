import Foundation
import Network

public enum GuestRequest: Sendable, Equatable {
    case search(String)
    case add(String)
    case remove(String)
    case cheer(PartyCheer)
}

/// What a guest can send up to the big screen.
public enum PartyCheer: String, CaseIterable, Sendable {
    case clap = "👏", heart = "❤️", fire = "🔥", party = "🎉", laugh = "😂"
}

public enum GuestReply: Sendable {
    case results([Track])
    case added(String)
    case removed(String)
    case refused(PartyRefusal)
    /// The guest sees nothing: the cheer is on the big screen, or came too fast.
    case nothing
}

/// Guests at a party: a role that can search, add songs and read, and never control the player.
extension RemoteControlServer {
    struct Party {
        var guests = PartyGuests()
        let onGuestsChanged: @Sendable ([PartyGuest]) async -> Void
        let onRequest: @Sendable (PartyGuest, GuestRequest) async -> GuestReply
    }

    private static let partyActions: Set<String> = ["party-search", "party-add", "party-remove", "party-cheer"]
    private static let djActions: Set<String> = ["play", "pause", "playpause", "next", "previous", "queue-move", "queue-remove"]
    private static let readActions: Set<String> = ["get-queue", "get-lyrics", "get-status", "get-currentmediaitem"]
    private static let maxQueryLength = 100
    /// Guests see what comes next, not the whole library someone put in the queue.
    private static let maxQueueForGuests = 100

    /// Guests get a list of what they may do, so an action added to the remote later is not theirs.
    nonisolated static func isAllowed(_ action: String, for access: RemotePairing.Access?, guestCanControl: Bool = false) -> Bool {
        switch access {
        case nil: false
        case .guest:
            partyActions.contains(action)
                || readActions.contains(action)
                || (guestCanControl && djActions.contains(action))
        case .tvStage:
            readActions.contains(action)
        case .phone, .pin, .thisMac: !partyActions.contains(action)
        }
    }

    func isGuestAllowedControl(_ access: RemotePairing.Access?) -> Bool {
        guard case .guest(let id) = access else { return false }
        return party?.guests.canControl(id) ?? false
    }

    nonisolated static func guestRequest(from json: [String: Any]) -> GuestRequest? {
        func text(_ key: String) -> String? {
            let value = (json[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }
        return switch (json["action"] as? String)?.lowercased() {
        case "party-search": text("query").map { .search(String($0.prefix(maxQueryLength))) }
        case "party-add": text("id").map { .add($0) }
        case "party-remove": text("id").map { .remove($0) }
        case "party-cheer": text("cheer").flatMap(PartyCheer.init).map { .cheer($0) }
        default: nil
        }
    }

    /// `viewer` is the guest the list is for, or nil for someone who controls the player.
    nonisolated static func queuePayload(
        _ tracks: [Track],
        currentIndex: Int,
        owners: [String: PartyGuest],
        viewer: UUID?,
        forTV: Bool = false
    ) -> [[String: Any]] {
        var rows = Array(zip(tracks.indices, tracks))
        if viewer != nil || forTV { rows = Array(rows.dropFirst(max(0, currentIndex)).prefix(maxQueueForGuests)) }
        return rows.map { index, track in
            var row = songPayload(track)
            row["index"] = index
            row["isCurrent"] = index == currentIndex
            // A song that has played may be in the queue a second time, waiting.
            let owner = index >= currentIndex ? owners[track.id] : nil
            if let owner { row["addedBy"] = owner.name }
            if let viewer { row["isMine"] = owner?.id == viewer }
            return row
        }
    }

    private nonisolated static func songPayload(_ track: Track) -> [String: Any] {
        // Never leak Subsonic credentials (`u`, `t`, `s` query params) to party guests or TV browsers.
        let safeArt = track.isSubsonicTrack ? "" : (track.mediumArtworkURL?.absoluteString ?? "")
        return [
            "id": track.id,
            "title": track.title,
            "artist": track.artistDisplay,
            "artworkURL": safeArt,
            "duration": track.durationSeconds ?? 0
        ]
    }

    // MARK: - Starting and ending

    public var guestsAtParty: [PartyGuest] { party?.guests.guests ?? [] }

    /// Returns the code that guests join with. The network opens with `configure` and `isParty`.
    public func startParty(
        onGuestsChanged: @escaping @Sendable ([PartyGuest]) async -> Void,
        onRequest: @escaping @Sendable (PartyGuest, GuestRequest) async -> GuestReply
    ) -> String {
        let party = Party(onGuestsChanged: onGuestsChanged, onRequest: onRequest)
        self.party = party
        tvToken = Self.generateTVToken()
        return party.guests.code
    }

    /// Returns the new code; the old one no longer lets anyone in.
    public func removeGuest(_ id: UUID) -> String? {
        party?.guests.remove(id)
        dismissGuests(message: "party-kicked") { $0 == .guest(id) }
        reportGuests()
        return party?.guests.code
    }

    /// Rotates the join code so old QR screenshots stop working, while current guests stay connected.
    public func rotatePartyCode() -> String? {
        party?.guests.rotateCode()
    }

    /// Grants or revokes temporary playback remote controls for a single guest during this party.
    public func setGuestRemoteAccess(_ id: UUID, allowed: Bool) {
        guard party?.guests.setCanControl(allowed, for: id) == true else { return }
        reportGuests()
        for (wsId, access) in webSocketAccess where access == .guest(id) {
            guard let conn = webSockets[wsId] else { continue }
            sendJSON(to: conn, object: ["status": 0, "type": "party-remote-access", "data": ["allowed": allowed]])
        }
    }

    public func endParty() {
        party = nil
        tvPartyInfo = (nil, 0, nil)
        tvToken = Self.generateTVToken()
        dismissGuests(message: "party-over") {
            switch $0 {
            case .guest, .tvStage: true
            case .phone, .pin, .thisMac: false
            }
        }
    }

    /// Access ends at once. The connection stays only until the goodbye is on its way.
    private func dismissGuests(message: String, where matches: (RemotePairing.Access) -> Bool) {
        let goodbye = try? JSONSerialization.data(withJSONObject: ["status": 0, "type": message])
        for (id, access) in webSocketAccess where matches(access) {
            guard let conn = detachWebSocketForDrain(id: id) else { continue }
            var frames = Self.encodeWebSocketFrame(opcode: 0x1, payload: goodbye ?? Data())
            frames.append(Self.encodeWebSocketFrame(opcode: 0x8, payload: Data()))
            conn.send(content: frames, completion: .contentProcessed { _ in conn.cancel() })
            Task { // A sleeping phone may never take the message.
                try? await Task.sleep(for: .seconds(2))
                conn.cancel()
            }
        }
    }

    private func reportGuests() {
        guard let party else { return }
        Task { await party.onGuestsChanged(party.guests.guests) }
    }

    // MARK: - Requests

    func joinParty(headers: [String: String], conn: NWConnection) {
        let host = Self.address(of: conn)
        let code = headers["x-kresmusic-party"] ?? ""
        let name = headers["x-kresmusic-name"]?.removingPercentEncoding ?? ""
        let result = guesses.isLocked(host) ? nil : party?.guests.join(code: code, name: name)
        switch result ?? .failure(.wrongCode) {
        case .success(let (guest, key)):
            // Wrong guesses stay on record: the PIN opens more than this code does.
            reportGuests()
            sendPartyReply(["key": key, "name": guest.name], status: "200 OK", conn: conn)
        case .failure(let refusal):
            if refusal == .wrongCode { guesses.recordFailure(from: host, offered: [code]) }
            let status = refusal == .wrongCode ? "401 Unauthorized" : "409 Conflict"
            sendPartyReply(["error": refusal.rawValue], status: status, conn: conn)
        }
    }

    /// Lets a page that lost its connection tell a finished party from bad Wi-Fi.
    func confirmGuest(_ access: RemotePairing.Access?, conn: NWConnection) {
        guard case .guest(let id) = access, let guest = party?.guests.guest(withId: id) else {
            sendUnauthorized(conn)
            return
        }
        let body = (try? JSONSerialization.data(withJSONObject: ["name": guest.name, "canControl": guest.canControl])) ?? Data("{}".utf8)
        sendHTTP(conn: conn, status: "200 OK", contentType: "application/json", body: body)
    }

    private func sendPartyReply(_ object: [String: String], status: String, conn: NWConnection) {
        let body = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        sendHTTP(conn: conn, status: status, contentType: "application/json", body: body)
    }

    func handleGuestRequest(_ request: GuestRequest, from guestId: UUID, conn: NWConnection) async {
        guard let party, let guest = party.guests.guest(withId: guestId) else { return }
        let reply = await party.onRequest(guest, request)
        // The guest may have been removed, or the party ended, while a search was running.
        guard webSocketAccess[ObjectIdentifier(conn)] == .guest(guestId) else { return }
        let (type, data): (String, Any)
        switch reply {
        case .nothing: return
        case .results(let tracks): (type, data) = ("party-results", tracks.map(Self.songPayload))
        case .added(let id): (type, data) = ("party-added", id)
        case .removed(let id): (type, data) = ("party-removed", id)
        case .refused(let refusal): (type, data) = ("party-refused", refusal.rawValue)
        }
        sendJSON(to: conn, object: ["status": 0, "type": type, "message": "OK", "data": data])
    }
}
