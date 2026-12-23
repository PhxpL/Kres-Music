# KresMusic click-test report, 2026-12-24

Branch `feature/mobile` (HEAD 1a91b9f). No source code was changed.

| Platform | Device | Critical | High | Medium | Low | Details |
|---|---|---|---|---|---|---|
| iPhone | iPhone 18 Pro simulator | 1 | 7 | 20 | 14 | [findings-iphone.md](findings-iphone.md) |
| iPad | iPad Pro 13-inch (M5) simulator | 2 | 7 | 13 | 11 | [findings-ipad.md](findings-ipad.md) |
| Mac | This MacBook, isolated test copy | 1 | 6 | 13 | 9 | [findings-mac.md](findings-mac.md) |

The same bug seen on two platforms is counted on both.

**Coverage is not complete.** All three runs were signed out, so library sync, liked songs, your playlists, like and unlike, and account switching were not tested. Right-click menus, key presses and hover states were not tested on Mac. VoiceOver was not run live. No physical iPhone or iPad was used. Each detail file lists what was skipped.

Source paths below are under `Sources/KresUI/`.

## Fix first

| # | Bug | Platforms | Where | Fix |
|---|---|---|---|---|
| 1 | **Queue "Clear" crashes the app** (index out of range). iPad 2 of 2, Mac once. Not tried on iPhone, which runs the same code. | Mac, iPad | `Shared/Player/FloatingGlassPlayerBar.swift:772-775`; check the "Previously Played" loop near line 832 | Iterate a snapshot with stable IDs instead of indexing `engine.queue[idx]` |
| 2 | **Karaoke cannot be left by touch.** Controls hide after 3 s and only hover brings them back. | iPhone, iPad | `Shared/Player/KaraokeView.swift` (`.onContinuousHover`) | Show controls on tap; keep Close visible on touch |
| 3 | **Swiping a row also plays a song.** Remove jumps to another track; a playlist Like swipe plays that song. | iPhone, iPad | `Shared/Components/GesturePrimitives.swift` (`RushSwipeActionRow`, `.simultaneousGesture`) | Ignore the row tap during a horizontal drag |
| 4 | **Equalizer bands and sliders are unusable with VoiceOver or keyboard.** | All | `Shared/Player/AudioLabsSheet.swift:329`, `Shared/Theme/RustGlassEngine.swift:576` | Add labels, values and adjustable actions; arrow keys on Mac |
| 5 | **Lyrics translation shows a raw internal error.** | iPhone, iPad | `Shared/Player/WordSyncedLyricsView.swift:409` | Show a short, plain message |

## Other high-severity bugs

| Bug | Platform | Where |
|---|---|---|
| Scrolled pages draw header buttons and the player rail over titles and text | iPhone | `Shared/RootSplitView.swift`, `Shared/Player/PlayerPill.swift` |
| Cookie sign-in is unusable with the keyboard open | iPhone | `Shared/Settings/YouTubeLoginSheet.swift:218-234` |
| Share Lyrics uses the Mac two-column layout; the picker is about 94 pt wide | iPhone | `Shared/Sharing/LyricShareSheet.swift:45-60` |
| Karaoke "Quieter Vocals" label breaks into six lines | iPhone | `Shared/Player/KaraokeView.swift:120-133` |
| Full-screen cover art does not fill its frame | iPad | `Shared/Player/PlayerCover.swift:17-32` (cause not proven) |
| Audio quality popover opens off screen | iPad | `Shared/Player/ImmersiveNowPlayingView.swift:205` |
| Settings > Privacy > "Clear…" does nothing. On iPhone it worked after a fresh open, but failed twice after Audio Labs had been used. | iPad, iPhone (intermittent) | `Shared/Settings/SettingsPages.swift:486-500` |
| Song Info shows duration 0:00 | iPad (iPhone: medium) | `Shared/Player/TrackInfoSheet.swift:59` |
| Volume, shuffle, repeat, AirPlay and mini player are missing at the default 1200x800 window with the sidebar open | Mac | `Shared/Player/FloatingGlassPlayerBar.swift:21` |
| Full-screen player hides the close, minimise and zoom buttons | Mac | `Mac/MacWindowViews.swift:69` |
| ⌘F opens Search but does not focus the field | Mac | `Shared/Screens/SearchView.swift:8,60` |
| A closed main window cannot be reopened from the menus, and two relaunches opened no window (Dock click not tested) | Mac | `Mac/MainWindow.swift:34` |

## Does not match the platform

- **iPhone and iPad:** Karaoke and its exit rely on hover. Settings has no Close button. Text fields respond only on the text line. Port and Host fields use the wrong keyboard. Many targets are under 44 pt. Cookie sign-in instructions assume desktop developer tools. The language setting says "Quit and reopen".
- **iPad:** The queue and lyrics panel is only 270x490 pt on a 13-inch screen. The side capsule covers page content.
- **Mac:** ⌘← and ⌘→ are taken for Previous and Next, which breaks text editing. ⌘P plays instead of printing. Two menu items do the same thing. The side panel covers content instead of reflowing. Some targets are 10 to 20 px.
- **All:** The app is dark even in light appearance. This may be intended.

## Common medium and low issues

- Search suggestions stay above the results after Return.
- A filter with no match shows a blank page.
- Signed-out Liked Music has no Sign In button.
- Replay rows look clickable but do nothing.
- Lyrics source label is cut to one letter in the narrow panel.
- Audio Labs "Done" also closes Settings on iPhone and iPad.
- The internal client name "VISIONOS" is shown to users.
- A disabled "Skip Silence, Coming soon" control ships.

## Test incident and leftovers

- After the Mac crash, a second test copy started **without isolation**, probably launched by the automation tool (not confirmed). It briefly opened your real `~/Library/Application Support/KresMusic/kres.db` and may have written to `~/Library/Caches/com.rush.artwork-urlcache`. It was killed. `kres.db` and `kres.db-wal` were not modified; only `kres.db-shm` and the folder timestamp changed.
- The test copy left `~/Library/Preferences/com.kresmusic.clicktest.plist`. It is safe to delete.
- The two simulators have test recent searches and history. Both started a Party session and ended it.
- This folder is about 172 MB, mostly screenshots. Do not commit it as is.
