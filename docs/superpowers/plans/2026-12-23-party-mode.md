# Party Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Guests scan a code and add songs to the host's queue from their phones, with no control over the player.

**Architecture:** Guests are a new, limited role in the existing `RemoteControlServer`. The rules live in small value types in `RushCore` (`PartyGuests`, `PartyQueue`), where tests can reach them. The engine learns to keep a set of "held" songs directly after the current one. `AppState` connects the pieces.

**Tech Stack:** Swift 6.2, SwiftUI, Network.framework, Swift Testing, and plain HTML/JS for the phone page. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-23-party-mode-design.md`

## Global Constraints

- macOS 26 or later, Apple silicon. No servers, no analytics.
- A guest can only search, add, remove their own waiting song, and read the queue and lyrics. Unknown actions are ignored.
- Limits: 30 guests, 10 waiting songs per guest, one search per second per guest, names up to 20 characters.
- Guest names and keys stay in memory only.
- Party songs stay out of Replay, Last.fm and ListenBrainz. Discord is unchanged.
- Network traffic in Swift goes through `AppNetwork`.
- New text exists in English and all 22 languages in `Resources/Localizable.xcstrings`.
- `Tests/RushTests` can import `RushCore` but not the app target, so rules belong in `RushCore`.
- Work on a new branch `feature/party-mode`, cut from `feature/v1.3`. Commit locally; never push. End commit messages with the attribution line the session gives.
- Baseline before starting: 165 Swift tests pass.

## Decisions made while planning

- The design's `PartySession` becomes two types: `PartyGuests` (who may come in) lives in the server actor, and `PartyQueue` (whose song is whose) lives in `AppState` on the main actor.
- Play counting moves out of `AppState` into `PlayTracker`, because the design asks for history tests.
- The song playing now also counts as "Already in the queue".
- While the network is open *only* because of a party, paired phones and the PIN are still refused.

## Review Focus

1. The host clicks a song further down the queue: waiting guest songs must follow the new current song, not be left behind as "played". (Task 3)
2. The queue ran out and playback stopped, then a guest adds a song: it should start by itself. A song the host *paused* must stay paused. (Task 3)
3. Someone had phone control switched off and starts a party: an old PIN or paired phone must not work. (Task 5)
4. Names that are Thai, emoji, blank, very long, or full of line breaks. (Tasks 1 and 5)
5. Two guests with the same name must be tellable apart. (Task 1)

---

### Task 1: Who may join (`PartyGuests`)

**Files:** Create `Sources/RushCore/Party/PartyGuests.swift`, `Tests/RushTests/PartyGuestsTests.swift`. Modify `Sources/RushCore/Integrations/RemotePairing.swift` (make `hash` and `randomText` internal, so they are reused).

**Produces:**

```swift
public struct PartyGuest: Sendable, Identifiable, Equatable { public let id: UUID; public let name: String }
public enum PartyRefusal: String, Error, Sendable {
    case wrongCode, partyFull, nameNeeded, tooManyWaiting, alreadyQueued, searchingTooFast, searchFailed, unknownSong
}
struct PartyGuests: Sendable {
    static let maxGuests = 30
    private(set) var code: String
    private(set) var guests: [PartyGuest]
    init()
    mutating func join(code: String, name: String) -> Result<(guest: PartyGuest, key: String), PartyRefusal>
    func guest(withKey key: String) -> PartyGuest?
    mutating func remove(_ id: UUID)              // also replaces `code`
    static func cleanName(_ raw: String) -> String?
}
```

- [ ] **Step 1: Write the failing tests**
  - `codeIsReusable`: two joins with the same code both succeed, and the keys differ.
  - `wrongCode`: `join(code: "nope", name: "Mia")` fails with `.wrongCode`.
  - `keyFindsGuest`: `guest(withKey: key)?.name == "Mia"`; `guest(withKey: party.code) == nil`.
  - `removalChangesCode`: after `remove(mia.id)`, Mia's key returns nil, the old code fails with `.wrongCode`, and Leo's key still works.
  - `full`: the 31st join fails with `.partyFull`.
  - `names`: `cleanName("  Mia\n") == "Mia"`; `cleanName(" \n ") == nil`; `cleanName("มีอา🎉") == "มีอา🎉"`; `cleanName(String(repeating: "a", count: 50))?.count == 20`; a single letter followed by 500 combining accents gives at most 80 unicode scalars. A blank name makes `join` fail with `.nameNeeded`.
  - `sameName`: two guests named "Mia" become "Mia" and "Mia 2".
- [ ] **Step 2:** Run `swift test --filter PartyGuestsTests`. Expected: build fails, `PartyGuests` not found.
- [ ] **Step 3:** Implement. Store key hashes, not keys, as `RemotePairing` does. `cleanName` drops control characters and newlines, trims, then cuts to 20 characters and 80 scalars.
- [ ] **Step 4:** Run `swift test --filter "PartyGuestsTests|RemotePairingTests"`. Expected: all pass.
- [ ] **Step 5:** Commit `feat: party guests join with a reusable code`.

### Task 2: Whose turn it is (`PartyQueue`)

**Files:** Create `Sources/RushCore/Party/PartyQueue.swift`, `Tests/RushTests/PartyQueueTests.swift`.

**Consumes:** `PartyGuest`, `PartyRefusal`.

**Produces:**

```swift
public struct PartyQueue: Sendable {
    public static let maxWaiting = 10
    public private(set) var owners: [String: PartyGuest]       // by song id: waiting guest songs and the playing one
    public init()
    public mutating func startSearch(by guest: PartyGuest, at now: Date) -> Bool
    public mutating func offer(_ results: [Track], to guest: PartyGuest)
    /// `upcoming` holds the ids of waiting guest songs in order, `lead` the song playing or fading in.
    public mutating func add(_ songId: String, by guest: PartyGuest, upcoming: [String], lead: String?)
        -> Result<(track: Track, offset: Int), PartyRefusal>
    public func canRemove(_ songId: String, by guest: PartyGuest, upcoming: [String]) -> Bool
    public mutating func sync(upcoming: [String], lead: String?)
    public mutating func forget(_ guest: PartyGuest) -> [String]   // that guest's song ids
}
```

- [ ] **Step 1: Write the failing tests**
  - `turns`: Mia adds M1, M2, M3, then Leo adds L1, L2, applying each returned offset to an array. Result `["M1", "L1", "M2", "L2", "M3"]`.
  - `playingCounts`: with M1 as `lead` and `upcoming` `["M2"]`, Leo's first song gets offset 0.
  - `hostOrderStays`: with `upcoming` moved by the host to `["M3", "M1", "M2"]`, adding L1 gives `["M3", "L1", "M1", "M2"]`.
  - `onlyOfferedSongs`: an id never passed to `offer` for *that* guest fails with `.unknownSong`.
  - `duplicates`: an id in `upcoming`, or equal to `lead`, fails with `.alreadyQueued`.
  - `limit`: the 11th waiting song fails with `.tooManyWaiting`; it succeeds after `sync` drops one.
  - `searchPace`: searches at 0 s, 0.5 s and 1.1 s return true, false, true. Another guest at 0.5 s returns true.
  - `ownSongsOnly`: Leo cannot remove M1; Mia can; Mia cannot once M1 is `lead`.
  - `forgetting`: returns exactly Mia's ids and clears her from `owners`.
- [ ] **Step 2:** Run `swift test --filter PartyQueueTests`. Expected: build fails.
- [ ] **Step 3:** Implement. The offset rule, which the tests alone do not fully fix:

```swift
let line = upcoming.compactMap { owners[$0]?.id }
var songs: [UUID: Int] = [:]
if let lead, let owner = owners[lead] { songs[owner.id] = 1 }
let turn = (songs[guest.id] ?? 0) + line.count { $0 == guest.id } + 1
for (index, owner) in line.enumerated() {
    songs[owner, default: 0] += 1
    if songs[owner, default: 0] > turn { return index }
}
return line.count
```

- [ ] **Step 4:** Run the same command. Expected: all pass.
- [ ] **Step 5:** Commit `feat: guest songs take turns`.

### Task 3: The engine keeps guest songs in place

**Files:** Create `Sources/RushCore/Playback/HeldSongs.swift`, `Tests/RushTests/HeldSongsTests.swift`. Modify `Sources/RushCore/Playback/DualDeckAudioEngine.swift` (`play`, `playQueueItem`, `toggleShuffle`, `next`, `appendAutoPlayAndAdvance`).

**Produces:**

```swift
enum HeldSongs {   // pure queue arithmetic
    /// The song playing, or the one fading in during a crossfade (which may have wrapped to the start).
    static func leadIndex(queue: [Track], currentIndex: Int, incoming: Track?) -> Int
    static func upcoming(queue: [Track], leadIndex: Int, held: Set<String>) -> [Track]
    static func inserting(_ track: Track, at offset: Int, queue: [Track], currentIndex: Int, held: Set<String>, incoming: Track?) -> (queue: [Track], currentIndex: Int)
    /// Takes `songs` out of `queue` and puts them, in order, right after `index`'s song.
    static func placing(_ songs: [Track], in queue: [Track], after index: Int) -> (queue: [Track], currentIndex: Int)
}
// DualDeckAudioEngine
public var heldTrackIds: Set<String>
public var leadTrack: Track?
public var upcomingHeld: [Track]
public func insertHeld(_ track: Track, at offset: Int)
```

- [ ] **Step 1: Write the failing `HeldSongs` tests** (host songs `a b c d`, guest songs `m l`)
  - Offset 0 in `[a* b c]` gives `a m b c`; offset 1 with `m` held gives `a m l b c`.
  - A copy of `m` anywhere else in the queue, before or after the current song, is removed, and `currentIndex` still points at the same song.
  - During a crossfade from `a` to `b`, `m` lands after `b`. When Repeat All wraps to the first song, it lands at index 1 and `currentIndex` moves by one.
  - `placing([m, l], in: [x, y, m], after: 0)` gives `x m l y`.
- [ ] **Step 2: Write the failing engine tests**, using the stub-stream setup from `PlaybackRegressionTests` (make `StubStreams` internal and reuse it)
  - `replacing`: queue `a* m b`, then `play(track: x, inQueue: [x, y])` gives `x m y`. `play(track: z)` with no queue gives `z m`.
  - `shuffling`: with `m l` waiting, shuffle on and then off keeps `m l` right after the current song both times. After "off", the host's songs are back in their original order.
  - `jumping`: queue `a* m b c`, `playQueueItem(at: 3)`: `m` comes right after `c`.
  - `jumpingToGuestSong`: queue `a* m l b`, `playQueueItem(at: 2)`: `m` comes right after `l`.
  - `emptyQueue`: `insertHeld(m, at: 0)` on an empty engine starts `m`.
  - `ranOut`: AutoPlay off, last song, `next()` stops playback, then `insertHeld(m, at: 0)` starts `m`.
  - `paused`: the host pauses `a`, then `insertHeld(m, at: 0)` leaves `a` current and paused.
  - `clearing`: `clearUpcomingQueue()` removes guest songs too.
- [ ] **Step 3:** Run `swift test --filter HeldSongs`. Expected: build fails.
- [ ] **Step 4:** Implement. A private `hasRunOut` flag is set where `next()` and `appendAutoPlayAndAdvance` give up, and cleared by `startActiveLoad`, `resume` and `seek`; `insertHeld` calls `next()` when it is set. Set the flag after those paths' own `seek(to: 0)`. Apply the same changes to `originalQueue`, so turning shuffle off does not lose or repeat guest songs.
- [ ] **Step 5:** In `appendAutoPlayAndAdvance`, advance to `currentIndex + 1` whenever it exists after the fetch, including when no similar songs came back. Today it jumps to the first fetched song and would skip one a guest added meanwhile. Test it through a pure helper, `static func indexAfterAutoPlay(currentIndex: Int, count: Int) -> Int?`: `(0, 3)` gives 1, `(0, 1)` gives nil.
- [ ] **Step 6:** Run `swift test --filter "HeldSongs|Playback|Paging"`. Expected: all pass, old ones included.
- [ ] **Step 7:** Commit `feat: keep guest songs next through shuffle, jumps and new playlists`.

### Task 4: Play counting that knows about parties (`PlayTracker`)

**Files:** Create `Sources/RushCore/Playback/PlayTracker.swift`, `Tests/RushTests/PlayTrackerTests.swift`. Modify `Sources/KresUI/State/AppState.swift` (replace the `playTracking…` properties, `flushTrackedPlay`, `beginTrackedPlay`, and the counting in `handlePlaybackStateChanged` and `clearListeningHistory`).

**Produces:**

```swift
public struct PlayTracker: Sendable {
    public struct Play: Sendable, Equatable { public let track: Track; public let listenedMs: UInt64; public let completed: Bool }
    public private(set) var track: Track?
    public private(set) var isPartySong: Bool
    public init()
    public mutating func begin(_ track: Track, isPlaying: Bool, isPrivate: Bool, isParty: Bool, at now: Date)
    public mutating func update(duration: TimeInterval, isPlaying: Bool, isPrivate: Bool, isParty: Bool, at now: Date)
    public mutating func restartCounting(isPlaying: Bool, at now: Date)
    public mutating func finish(isPrivate: Bool, isParty: Bool, at now: Date) -> Play?   // nil when it must not be recorded
}
```

- [ ] **Step 1: Write the failing tests.** Advance time in steps of 1 s, since one step counts for at most 5 s.
  - `counts`: 40 s of a 200 s song gives `listenedMs == 40_000, completed == false`; 29 s gives nil; 26 s of a 30 s song gives `completed == true`.
  - `pausing`: paused time is not counted.
  - `privateSession`: private at any moment of the song gives nil.
  - `partyStartsMidSong` and `partyEndsMidSong`: `isParty` true for only part of the song gives nil, and `isPartySong` stays true until the next `begin`.
  - `afterParty`: the next song is recorded normally.
- [ ] **Step 2:** Run `swift test --filter PlayTrackerTests`. Expected: build fails.
- [ ] **Step 3:** Implement by moving the existing arithmetic unchanged, with the same thresholds (30 s, or 85% of a song of at least 15 s).
- [ ] **Step 4:** Use it in `AppState` with `isParty: false` for now. Run `swift test --filter PlayTrackerTests && swift build`. Expected: both succeed.
- [ ] **Step 5:** Commit `refactor: move play counting where tests can reach it`.

### Task 5: Guests in the server

**Files:** Modify `Sources/RushCore/Integrations/RemoteControlServer.swift`, `Sources/RushCore/Integrations/RemotePairing.swift`. Create `Sources/RushCore/Integrations/RemoteControlServer+Party.swift`, `Tests/RushTests/PartyAccessTests.swift`.

**Consumes:** Task 1.

**Produces:**

```swift
public enum GuestRequest: Sendable, Equatable { case search(String), add(String), remove(String) }
public enum GuestReply: Sendable { case results([Track]), added(String), removed(String), refused(PartyRefusal) }

// RemotePairing.Access gains: case guest(UUID), case thisMac
// RemoteControlConfig gains `isParty: Bool = false` and:
var listens: Bool            // isEnabled || isParty
var opensLAN: Bool           // (isEnabled && allowLAN) || isParty
var acceptsPhones: Bool      // isEnabled && allowLAN
var acceptsThisMac: Bool     // isEnabled

// RemoteControlServer
nonisolated static func isAllowed(_ action: String, for access: RemotePairing.Access?) -> Bool
nonisolated static func guestRequest(from json: [String: Any]) -> GuestRequest?
nonisolated static func queuePayload(_ tracks: [Track], currentIndex: Int, owners: [String: PartyGuest], viewer: UUID?) -> [[String: Any]]
public func startParty(onGuestsChanged: @escaping @Sendable ([PartyGuest]) async -> Void,
                       onRequest: @escaping @Sendable (PartyGuest, GuestRequest) async -> GuestReply) -> String   // the code
public func removeGuest(_ id: UUID) async -> String?      // the new code
public func endParty() async
public func updateQueue(_ tracks: [Track], currentIndex: Int, owners: [String: PartyGuest] = [:])
```

Messages:

| Direction | Content |
| --- | --- |
| Join | `POST /api/party/join`, headers `X-KresMusic-Party` (code) and `X-KresMusic-Name` (percent-encoded). Replies 200 `{"key":…,"name":…}`, or 401 for a wrong code and 409 otherwise, both with `{"error":"<PartyRefusal>"}` |
| Still in? | `GET /api/party/me`, header `X-KresMusic-Token`. Replies 200 or 401 |
| Guest to Mac | `{"action":"party-search","query":…}`, `{"action":"party-add","id":…}`, `{"action":"party-remove","id":…}` |
| Mac to guest | types `party-results` (list), `party-added` (id), `party-removed` (id), `party-refused` (refusal), `party-over`, `party-kicked` |

- [ ] **Step 1: Write the failing tests**
  - `guestAllowlist`: for a guest, `isAllowed` is true for exactly `party-search, party-add, party-remove, get-queue, get-lyrics, get-status, get-currentmediaitem`. It is false for `play, pause, playpause, next, previous, seek, volume, shuffle, repeat, like, toggle-like, private, toggle-private, rate, playback-rate, play-queue-index` and `anything-new`.
  - `noRecordNoAccess`: `isAllowed("play", for: nil) == false`.
  - `controllers`: `.pin`, `.phone` and `.thisMac` may `play` but not `party-add`.
  - `partyOnlyNetwork`: a config with `isEnabled: false, allowLAN: true, isParty: true` has `listens` and `opensLAN` true, `acceptsPhones` and `acceptsThisMac` false. With `isEnabled: true, allowLAN: false, isParty: true`, `acceptsPhones` is false and `acceptsThisMac` true.
  - `requests`: missing, blank or non-text `query` and `id` give nil; queries are cut to 100 characters.
  - `queueForViewer`: each guest song has `addedBy`, `isMine` is true only for its owner, and `isMine` is absent when `viewer` is nil.
- [ ] **Step 2:** Run `swift test --filter PartyAccessTests`. Expected: build fails.
- [ ] **Step 3:** Implement access.
  - Record access for every WebSocket, this Mac included. `handleWebSocketText` starts by calling `isAllowed` with the recorded access and stops when it is false.
  - Check guest keys first, then phones and PIN only if `acceptsPhones`. A connection from this Mac without a key is `.thisMac` only if `acceptsThisMac`.
  - `/api/state` answers 401 to guests. `/api/pair` answers 401 unless `acceptsPhones`.
  - Failed joins count in the existing `GuessLimiter`.
  - `configure` restarts only when `listens`, `opensLAN` or `port` change, and closes sockets that are no longer accepted.
- [ ] **Step 4:** Implement sending. Guests get a reduced `playbackStateUpdate` with only title, artist, artworkURL, isPlaying, position and duration. Queue messages are built per viewer. `endParty` and `removeGuest` wait for `party-over` or `party-kicked` to be sent before closing the socket.
- [ ] **Step 5:** Run `swift test --filter "PartyAccess|RemotePairing|RushCoreTests"`. Expected: all pass.
- [ ] **Step 6:** Commit `feat: guests can reach the player, and nothing but the queue`.

### Task 6: Connecting it in `AppState`

**Files:** Create `Sources/KresUI/State/AppState+Party.swift`. Modify `Sources/KresUI/State/AppState.swift`.

**Consumes:** Tasks 2 to 5.

**Produces:**

```swift
private(set) var party: PartyQueue?
private(set) var partyGuests: [PartyGuest]
private(set) var partyLink: String?      // "http://<ip>:<port>/#party=<code>", nil without Wi-Fi
var isPartyActive: Bool
func startParty() async
func endParty() async
func removeGuest(_ guest: PartyGuest) async
func partyOwner(of track: Track) -> String?
```

(`private(set)` becomes `fileprivate(set)` or internal where the extension file needs to write.)

- [ ] **Step 1:** `startParty`: switch Repeat One to off, set the state, start the server's party, then `syncRemoteServer()` with `isParty: true`. The two saved remote settings are not touched. Refresh the Wi-Fi address every 5 s while a party runs, so the link recovers after a network change.
- [ ] **Step 2:** Handle guest requests on the main actor.
  - Search: check `startSearch`, then `InnerTubeClient.shared.searchSongs(query:language:)` with the app's language through `interfaceLanguage(for:)` (make it public). Send at most 25 songs. A thrown error gives `.searchFailed`. After the wait, check that the party still runs and the guest is still in it.
  - Add: `PartyQueue.add`, then `engine.insertHeld`. Remove: `canRemove`, then `removeFromQueue` at the index of the *upcoming* copy.
- [ ] **Step 3:** In `pushRemoteState`, first call `party.sync` with the engine's `upcomingHeld` and `leadTrack`, and set `engine.heldTrackIds` to the owners' ids. Send while `remoteServerEnabled || isPartyActive`. Add owner ids to the queue-change key, so a changed name tag is sent.
- [ ] **Step 4:** `endParty`: wait for the server's `endParty`, clear the party state and `heldTrackIds`, keep the queue as it is, then `syncRemoteServer()`. `removeGuest` takes out the ids from `forget` and stores the new code.
- [ ] **Step 5:** Pass `isParty: isPartyActive` to `PlayTracker`. Last.fm and ListenBrainz are on only if `!isPartyActive && !playTracker.isPartySong`. Leave Discord alone. Call `syncIntegrations()` when a party starts, and before its state is cleared at the end.
- [ ] **Step 6:** Run `swift build && swift test --filter "Party|HeldSongs|PlayTracker"`. Expected: both succeed.
- [ ] **Step 7:** Commit `feat: start and end a party`.

### Task 7: The host's side on the Mac

**Files:** Create `Sources/KresUI/Mac/PartyWindow.swift`, `Sources/KresUI/Shared/Components/QRCodeView.swift` (moved from `SettingsPages.swift`, with a `size` parameter). Modify `RushApp.swift`, `MainWindow.swift`, `FloatingGlassPlayerBar.swift`, `SettingsPages.swift`.

**Consumes:** Task 6.

- [ ] **Step 1:** Move `RemoteQRCodeView` to `QRCodeView(text: String, size: CGFloat = 128)`. Settings looks the same as before.
- [ ] **Step 2:** Add a `Window("Party", id: "party")` scene of about 420 × 620 with `PartyWindow`. Not started: one line on what it does and **Start Party**. Running: a 260-point code, "Scan to add songs", "Guests must be on the same Wi-Fi", **Copy Link**, the guest list with **Remove**, and **End Party**. Without Wi-Fi: "Connect this Mac to Wi-Fi first" in place of the code. Closing the window does not end the party.
- [ ] **Step 3:** Add the ways in: a Playback menu item ("Start Party…", or "Show Party" while one runs) and a capsule button beside AutoPlay in the queue panel, which must also show when the queue is empty. Both open the window through the same bridge `MainWindowCommands` uses.
- [ ] **Step 4:** In `QueueTrackRow`, show "Added by Mia" after the artist when `partyOwner(of:)` has a name. Only the current and upcoming rows show it.
- [ ] **Step 5:** Run `./Scripts/bundle-app.sh`, open the app, and look at: party not started, running with no guests, running with several, and Settings › Phone Remote.
- [ ] **Step 6:** Commit `feat: party window and guest names in the queue`.

### Task 8: The guest's phone page

**Files:** Modify `WebRemote/index.html`, `Sources/KresUI/State/RemotePage.swift`.

**Consumes:** the message table in Task 5.

- [ ] **Step 1:** Guest mode. A `#party=` code, or a saved `kresmusic_party_key`, turns it on. The key is saved under that name and never touches `kresmusic_token`. If the phone already has a `kresmusic_token`, ask: "Join as Guest" or "Open My Remote".
- [ ] **Step 2:** A name form (maximum 20), then the view from the design: now playing on top, with tabs Add Songs, Queue and Lyrics. The player controls are removed from the page, not just hidden, and queue rows are not clickable.
- [ ] **Step 3:** Search 400 ms after typing stops, and never sooner than 1 s after the last one. Each result has an add button that becomes "Added". Refusals show in one status line. Own waiting songs have a remove button. Every title, artist and name goes through `escapeHtml`.
- [ ] **Step 4:** Leaving. `party-over` and `party-kicked` clear the key, show the message and stop reconnecting. When a connection closes for another reason, ask `/api/party/me`: 401 means the party is over, no answer means try again in 2.5 s.
- [ ] **Step 5:** Add every new text to `RemotePage.texts`.
- [ ] **Step 6:** Check in the browser at phone size with the app running and a party started: join, search, add, remove, and end. Also check a right-to-left language, and that the normal remote still works.
- [ ] **Step 7:** Commit `feat: guest page for parties`.

### Task 9: Languages, docs and the full check

**Files:** Modify `Resources/Localizable.xcstrings`, `README.md`, `docs/ARCHITECTURE.md`.

- [ ] **Step 1:** Translate the new texts into all 22 languages. Then check with a short script that every `String(localized:)` and new `Text`/`Button` text from Tasks 7 and 8 is in the catalog with 22 translations and matching `%@` placeholders. Expected: nothing missing.
- [ ] **Step 2:** Add a short Party Mode paragraph to the README, the guest line to its Privacy section, and `Sources/RushCore/Party` to the architecture page.
- [ ] **Step 3:** Run the full checks side by side, since Swift and Rust build in separate folders: `swift test`, and `(cd rust && cargo test --workspace && cargo clippy --workspace)`. Expected: all pass, with the Swift count above 165.
- [ ] **Step 4:** Run `./Scripts/bundle-app.sh` and, with a party running and the remote switched off, confirm with `curl` that the current PIN gets 401 from `/api/state` and a guest key gets 401 from `/api/state` and 200 from `/api/party/me`. After ending the party, confirm the port no longer answers.
- [ ] **Step 5:** With the user and two real phones: scan, add songs in turns, lock and wake one phone, remove one guest, and end the party. Report anything not checked.
- [ ] **Step 6:** Commit `docs: Party Mode`.
