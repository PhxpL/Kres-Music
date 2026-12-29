import Foundation
import RushCore

/// Holds the active rotatable TV stage token and derived QR/LAN cache outside `AppState.swift`
/// so we don't store tokens in `UserDefaults` or regenerate unchanged QR PNGs on guest churn.
@MainActor
private enum PartyTVTokenState {
    static var active: String?
    static var cachedQRLink: String?
    static var cachedQRPNG: Data?
    static var lastLANCheckAt: ContinuousClock.Instant?
    static let lanCheckTTL: Duration = .seconds(10)

    static func clearCaches() {
        cachedQRLink = nil
        cachedQRPNG = nil
        lastLANCheckAt = nil
    }
}

/// Party Mode: guests add songs from their phones, without control over the player.
extension AppState {
    private static let maxPartyResults = 25
    private static let maxCheers = 30

    var isPartyActive: Bool { party != nil }

    /// What the QR picture holds. Nil without Wi-Fi. The code sits behind the #, which browsers
    /// never send along.
    var partyLink: String? {
        guard let partyCode, let remoteLANIP else { return nil }
        return "http://\(remoteLANIP):\(Self.remotePort)/#party=\(partyCode)"
    }

    var partyTVLink: String? {
        guard let remoteLANIP else { return nil }
        // Read `partyCode` so SwiftUI invalidates this link when a party starts or ends.
        if partyCode != nil, let tvToken = PartyTVTokenState.active, !tvToken.isEmpty {
            return "http://\(remoteLANIP):\(Self.remotePort)/tv#tv=\(tvToken)"
        }
        return "http://\(remoteLANIP):\(Self.remotePort)/tv"
    }

    func rotatePartyTVToken() async {
        guard isPartyActive else { return }
        PartyTVTokenState.active = await RemoteControlServer.shared.rotateTVToken()
        // Re-trigger observation for views displaying `partyTVLink`.
        let code = partyCode
        partyCode = code
    }

    func syncPartyTVInfo() {
        let link = partyLink
        let count = partyGuests.count
        let png: Data?
        if let link {
            if PartyTVTokenState.cachedQRLink == link {
                png = PartyTVTokenState.cachedQRPNG
            } else {
                let generated = QRCodeView.pngData(for: link)
                PartyTVTokenState.cachedQRLink = link
                PartyTVTokenState.cachedQRPNG = generated
                png = generated
            }
        } else {
            PartyTVTokenState.cachedQRLink = nil
            PartyTVTokenState.cachedQRPNG = nil
            png = nil
        }
        Task {
            await RemoteControlServer.shared.updatePartyTVInfo(joinLink: link, guestCount: count, qrPNG: png)
        }
    }

    func partyOwner(of track: Track) -> String? {
        party?.owners[track.id]?.name
    }

    func startParty() async {
        guard AppFeature.party.isAvailable(), !isPartyActive else { return }
        // Guest songs would wait forever behind a song that repeats.
        if engine.repeatMode == .one { engine.repeatMode = .off }
        party = PartyQueue()
        partyGuests = []
        removedPartyGuests = []
        syncIntegrations()

        let code = await RemoteControlServer.shared.startParty(
            onGuestsChanged: { [weak self] guests in await self?.partyGuestsChanged(guests) },
            onRequest: { [weak self] guest, request in
                await self?.answer(request, from: guest) ?? .refused(.unknownSong)
            }
        )
        PartyTVTokenState.active = await RemoteControlServer.shared.currentTVToken()
        partyCode = code
        remoteLANIP = await RemoteControlServer.shared.localLANIPAddress()
        PartyTVTokenState.lastLANCheckAt = .now
        syncRemoteServer()
        syncPartyTVInfo()
        followNetworkDuringParty()
    }

    /// Songs that are still waiting stay in the queue.
    func endParty() async {
        guard isPartyActive else { return }
        closePartyStage()
        await RemoteControlServer.shared.endParty()
        // Marks the song playing now as a party song while there still is a party.
        syncIntegrations()
        partyNetworkTask?.cancel()
        partyNetworkTask = nil
        party = nil
        partyGuests = []
        PartyTVTokenState.active = nil
        PartyTVTokenState.clearCaches()
        partyCode = nil
        engine.heldTrackIds = []
        syncRemoteServer()
    }

    // MARK: - The big screen

    /// Karaoke for the room, on a TV or another display.
    func openPartyStage() {
        guard AppFeature.partyScreen.isAvailable(), isPartyActive else { return }
        if !isPartyStageOpen {
            stopKaraoke()
            isPartyStageOpen = true
            singing.clearBoard()
            engine.dspSettings.reducesVocals = true
        }
        Self.surfaces?.partyStageChanged(appState: self)
    }

    func closePartyStage() {
        guard isPartyStageOpen else { return }
        isPartyStageOpen = false
        partyCheers = []
        engine.dspSettings.reducesVocals = false
        engine.dspSettings.keyShift = 0
        singing.end()
        Self.surfaces?.partyStageChanged(appState: self)
    }

    /// iOS closes the connections of an app it puts to sleep. Guests' pages come back by themselves.
    func reopenParty() {
        guard isPartyActive else { return }
        Task { await RemoteControlServer.shared.reopen() }
    }

    /// Refreshes the local Wi-Fi IP so the Party screen can show network readiness before starting.
    /// Avoids redundant checks on every mount while the LAN IP is fresh or actively monitored.
    func refreshPartyNetwork(force: Bool = false) async {
        if !force, remoteLANIP != nil {
            if isPartyActive && partyNetworkTask != nil {
                return
            }
            if let last = PartyTVTokenState.lastLANCheckAt, last.duration(to: .now) < PartyTVTokenState.lanCheckTTL {
                return
            }
        }
        let address = await RemoteControlServer.shared.localLANIPAddress()
        PartyTVTokenState.lastLANCheckAt = .now
        if remoteLANIP != address { remoteLANIP = address }
    }

    /// Generates a fresh QR code for new guests without kicking anyone already in the party.
    func rotatePartyCode() async {
        guard isPartyActive else { return }
        if let code = await RemoteControlServer.shared.rotatePartyCode() {
            partyCode = code
            syncPartyTVInfo()
        }
    }

    /// Grants or revokes temporary playback remote controls for a single guest during this party.
    func setGuestRemoteAccess(_ guest: PartyGuest, allowed: Bool) async {
        guard isPartyActive else { return }
        await RemoteControlServer.shared.setGuestRemoteAccess(guest.id, allowed: allowed)
    }

    /// Also takes out the guest's waiting songs, and replaces the code so the old one is no way back.
    func removeGuest(_ guest: PartyGuest) async {
        removedPartyGuests.insert(guest.id)
        partyGuests.removeAll { $0.id == guest.id }
        if let ids = party?.forget(guest) { engine.removeHeld(Set(ids)) }
        pushRemoteState()
        let code = await RemoteControlServer.shared.removeGuest(guest.id)
        if isPartyActive, let code {
            partyCode = code
            syncPartyTVInfo()
        }
    }

    /// Follows what happened in the queue: songs that played or were taken out lose their name.
    func syncPartyQueue() {
        guard isPartyActive else { return }
        party?.sync(upcoming: engine.upcomingHeld.map(\.id), lead: engine.leadTrack?.id)
        let held = Set((party?.owners ?? [:]).keys)
        if engine.heldTrackIds != held { engine.heldTrackIds = held }
    }

    private func partyGuestsChanged(_ guests: [PartyGuest]) {
        guard isPartyActive else { return }
        partyGuests = guests.filter { !removedPartyGuests.contains($0.id) }
        syncPartyTVInfo()
    }

    /// The Mac's address changes with the network, and the code on screen must change with it.
    private func followNetworkDuringParty() {
        partyNetworkTask?.cancel()
        partyNetworkTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                let address = await RemoteControlServer.shared.localLANIPAddress()
                guard let self, !Task.isCancelled else { return }
                PartyTVTokenState.lastLANCheckAt = .now
                if remoteLANIP != address {
                    remoteLANIP = address
                    syncPartyTVInfo()
                }
            }
        }
    }

    // MARK: - Guest requests

    private func answer(_ request: GuestRequest, from guest: PartyGuest) async -> GuestReply {
        switch request {
        case .search(let query): await search(query, for: guest)
        case .add(let id): add(id, for: guest)
        case .remove(let id): takeBack(id, for: guest)
        case .cheer(let cheer): show(cheer, from: guest)
        }
    }

    private func search(_ query: String, for guest: PartyGuest) async -> GuestReply {
        guard party?.startSearch(by: guest, at: .now) == true else { return .refused(.searchingTooFast) }
        // Signed out, so guests' searches never reach the host's account.
        let language = InnerTubeClient.interfaceLanguage(for: Locale.current.language)
        guard let found = try? await InnerTubeClient.shared.searchSongs(query: query, language: language) else {
            return .refused(.searchFailed)
        }
        let results = Array(found.prefix(Self.maxPartyResults))
        if !removedPartyGuests.contains(guest.id) { party?.offer(results, to: guest) }
        return .results(results)
    }

    private func add(_ id: String, for guest: PartyGuest) -> GuestReply {
        guard !removedPartyGuests.contains(guest.id),
              let result = party?.add(
                  id, by: guest, upcoming: engine.upcomingHeld.map(\.id), lead: engine.leadTrack?.id
              ) else { return .refused(.unknownSong) }
        switch result {
        case .success(let (track, offset)):
            engine.insertHeld(track, at: offset)
            return .added(id)
        case .failure(let refusal):
            return .refused(refusal)
        }
    }

    private func show(_ cheer: PartyCheer, from guest: PartyGuest) -> GuestReply {
        guard isPartyActive, party?.cheer(by: guest, at: .now) == true else { return .nothing }
        let place = Double.random(in: 0.08...0.92)
        Task {
            await RemoteControlServer.shared.broadcastPartyCheer(cheer: cheer.rawValue, name: guest.name, place: place)
        }
        if isPartyStageOpen, partyCheers.count < Self.maxCheers {
            let shown = ShownCheer(cheer: cheer, name: guest.name, place: place)
            partyCheers.append(shown)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(ShownCheer.seconds))
                self?.partyCheers.removeAll { $0.id == shown.id }
            }
        }
        return .nothing
    }

    private func takeBack(_ id: String, for guest: PartyGuest) -> GuestReply {
        guard party?.canRemove(id, by: guest, upcoming: engine.upcomingHeld.map(\.id)) == true else {
            return .refused(.unknownSong)
        }
        engine.removeHeld([id])
        return .removed(id)
    }
}

/// A cheer on its way up the big screen.
struct ShownCheer: Identifiable, Equatable {
    static let seconds = 3.2

    let id = UUID()
    let cheer: PartyCheer
    let name: String
    /// 0 at the left and 1 at the right.
    let place: Double
}
