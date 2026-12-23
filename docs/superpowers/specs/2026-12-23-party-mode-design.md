# Party Mode: design

Date: 2026-12-23. Status: approved by the user on 2026-12-23.

Items marked **(my call)** were not discussed. They fill gaps found while reading the code.

## Why

Friends in the same room should be able to add songs to the queue from their own phones, without
installing anything and without getting control of the player. It is also the feature that is
easiest to show to someone new: lyrics on the big screen, everyone adding songs.

## Goals

- A guest goes from scanning the code to adding a song in a few taps.
- One guest cannot take over the queue or the player.
- A party leaves no mark on the host's Replay, search history or settings.

## Not included

- Voting, chat, and guests joining over the internet (that needs a server, and KresMusic has none).
- Guests browsing the host's library or playlists.
- A PIN for guests without a camera. Another guest can send them the link instead.

It has failed if a guest can do anything on the Mac beyond adding songs and removing their own.

## What people see

### Host, on the Mac

- **Start Party** is in the queue panel and the **Playback** menu **(my call)**.
- It opens a party window with a large QR code, the guest list, and **End Party**.
- In the queue, guest songs show "Added by Mia". The host can remove or move any song, as today.
- Removing a guest disconnects them, takes out their waiting songs, and replaces the QR code so the
  old one cannot let them back in. Other guests stay connected **(my call)**.
- **End Party** disconnects every guest. Songs still waiting stay in the queue **(my call)**.
  Quitting the app ends the party too.

### Guest, on the phone

```
 KresMusic Party                Mia
 ----------------------------------
 [cover]  Song that is playing
          Artist
 ----------------------------------
  Add Songs  |   Queue   |  Lyrics
 ----------------------------------
 [ Search for a song            ]
  Song one      Artist      [ + ]
  Song two      Artist     Added
```

- First visit: type a name (up to 20 characters), then the page above.
- The queue marks the guest's own waiting songs, each with a remove button.
- No play, skip, seek, volume, shuffle, repeat, like or private session controls.
- If the phone locks or loses Wi-Fi, it reconnects as the same guest.
- When the party ends, the page says so and stops trying to reconnect.

## Rules

### Queue order

Guest songs play after the current song and before the rest of the host's queue.

A new song is slotted in by turn. If it is a guest's *n*th song, it goes before the first waiting
song that is its owner's *(n+1)*th or later. The song playing now counts as its owner's first.
Existing songs are never re-sorted, so an order the host set by hand stays.

> Mia adds M1, M2, M3. Leo then adds L1 and L2. Result: M1, L1, M2, L2, M3.

### Cases the current queue would get wrong

| Case | What happens |
| --- | --- |
| Host starts another album or playlist | The queue is replaced today. Waiting guest songs are put back right after the new song. |
| Host turns shuffle on or off | Only the host's songs are shuffled or restored. Guest songs keep their order at the front. |
| Repeat One is on | Guest songs would never play, so starting a party switches it off. The host can turn it on again. |
| A crossfade is running | The song fading in keeps its place. Guest songs go after it. |
| The song is playing, or already waiting from a guest | The guest sees "Already in the queue". |
| The song is waiting in the host's own queue | It moves up into the guest's turn instead of appearing twice. |
| Nothing is playing | The first song added starts playing. |
| The queue has run out and autoplay is fetching more | A song added in that moment plays next. Today it would be skipped. |
| Host clears the upcoming queue | Guest songs are cleared too. |

### Limits (my call)

30 guests, 10 waiting songs per guest, one search per second per guest. Reaching a limit shows a
plain message on the phone.

### Privacy

- Guest searches use the signed-out song search the import feature already has, so they never reach
  the host's YouTube account or recent searches. They use the app's language.
- Songs played during a party, the host's included, stay out of Replay. A song that is partly
  played when the party starts or ends counts as a party song.
- The same songs are not sent to Last.fm or ListenBrainz **(my call)**. Discord is unchanged.
- Guests do not receive the host's volume, like or private session state.
- Guest names and keys are kept in memory only, and are gone when the party ends.

## Approaches

1. **A guest role in the existing phone remote (chosen).** One server and one address, with pairing,
   the guess limit and live updates reused. The trade-off is that every message must now be checked
   against who sent it.
2. **A separate guest server on its own port.** Stronger separation, but it duplicates the network
   code and means a second port for firewalls to block.
3. **Pair guests like normal phones.** Almost no work, but every guest gets full control and stays
   paired after the party.

## Building it

### Access

- `RemotePairing.Access` gains `guest(UUID)` and `thisMac`. Today a connection with *no* recorded
  access counts as the Mac itself, with full control. A guest message handled just after that guest
  is removed would therefore run as the host. After this change, no record means no access.
- Guests get an allowlist: search, add, remove own song, read the queue, read the lyrics. Any other
  action is ignored, including ones added to the remote later.
- `/api/state` returns the full player state to anyone with access, so it must refuse guests.
- Party state lives outside `RemotePairing`, which is rebuilt each time remote settings change.
- The party code is reusable until the party ends or a guest is removed. It goes behind the `#` in
  the link, like the pairing code, and is swapped for a key belonging to that guest.
- Guests send only a song id, and it must come from a search result the Mac gave them. Titles and
  cover addresses are never taken from a phone.

### Server

Starting a party needs the remote on and open to Wi-Fi. The party turns that on for its duration
without changing the two saved switches, and puts it back afterwards. Without Wi-Fi, the party
window says to connect first, as phone pairing does.

### Pieces

- `PartyGuests` (who may join) and `PartyQueue` (who added what, limits, the turn rule) in `RushCore`.
  Plain value types with no network or player code, so the rules can be tested alone.
- `RemoteControlServer`: guest joining, the allowlist, and messages sent to one guest.
- `DualDeckAudioEngine`: inserting at a given place, and the shuffle and replace cases above.
- `AppState`: starting and ending a party, connecting the pieces, and the history rule.
- `WebRemote/index.html`: the guest view. A guest key is stored separately from a paired phone's
  key, so the host scanning their own party code does not lose control of the player.
- New text goes into all 22 languages, on the Mac and in `RemotePage`.

## Testing

- `PartyGuests` and `PartyQueue`: turn order, host moves, duplicates, limits, removing a guest.
- Access: each control action refused for a guest, a removed guest, and an ended party.
- Queue: every row in the table above.
- History: a party song is not recorded, including one playing as the party starts or ends.
- By hand: two real phones on Wi-Fi, one of them locked and woken during the party.

## Left to the builder

Look of the party window and guest page (within the existing theme), wording, animation, and how
messages are named.

## Known limits

- Some guest Wi-Fi networks stop devices from reaching each other, and Party Mode cannot work there.
- Like the phone remote, the page uses plain HTTP on the local network.
