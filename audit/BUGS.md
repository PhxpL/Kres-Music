# Bugs (logged, not fixed in the design audit)

One list for all rounds, no duplicates. Bugs already fixed in commit a1e0edd are listed at the end with what the
re-test showed. "Cause" is from reading code unless it says proven.

## Open

| ID | Severity | Device | Steps | Expected | Actual | Where | Likely cause | Suggested fix |
|---|---|---|---|---|---|---|---|---|
| BUG-001 | Medium | Mac | Settings > Playback > Open… | Audio Labs opens | Nothing appears (3 tries, app in the background, so needs one click by hand) | Shared/Settings/SettingsPages.swift:408 | A sheet owned by the Settings window does not present in the background; may be the test method | Check by hand first |
| BUG-002 | High | iPad, Mac | Settings > Privacy > Clear… | Confirmation | Nothing appears. On iPad also on a fresh launch, and afterwards Settings > Playback > Audio Labs > Open… does nothing until Settings is reopened | Shared/Settings/SettingsPages.swift:497 | Not proven: the `.alert` sits on `SettingsGroup`, never presents and blocks the next sheet. Seen on iPad in normal use, so not only the Mac background method | Put the alert on the button or the page, then test |
| BUG-003 | Medium | Mac | Open a playlist's filter, type | Text goes into the field | Text is lost, field not focused | Shared/Screens/LibraryAndPlaylistView.swift | Focus set before the field exists | Set focus after it appears |
| BUG-004 | Low | Mac | Mute, quit, open again | Still muted | Not muted | RushCore/Playback/DualDeckAudioEngine.swift:44 | Deliberate, says a comment there | Decide |
| BUG-005 | Low | Mac | Start a new search | Old results go | Old results stay under the new words | State/AppState.swift | Results kept while refreshing | Clear them when the words change |
| BUG-006 | Low | Mac | Settings > Account > Import… | Sheet on Settings | Sheet on the main window | Shared/Settings/SettingsPages.swift | Shared state shown by RootSplitView | Present from Settings |
| BUG-007 | Low | All | Search with no connection | An error | "No Results" | State/AppState.swift | Errors dropped by `try?` | Keep the error and show it |
| BUG-008 | Low | iPhone, iPad | Quit and open again | Queue is back, paused | Player is empty | State/AppState.swift | Not built; the spec asks for it | Save queue and position |
| BUG-009 | Low | Mac | Karaoke in a window | Unknown | The whole window goes full screen | Shared/Player/KaraokeView.swift `fillsScreenWhileShown` | Probably meant | Decide |
| BUG-010 | Medium | iPad | Open the app, about 1 launch in 4 | Loading state | "No Content Loaded / Check your internet connection" flashes before Home loads | State/AppState.swift `bootstrap()` | Not proven: the page draws before `loadHome()` sets `isLoadingHome` | Start in the loading state |

## Not checked yet
- Mac: ⌘← and ⌘→ in a text field (needs the app in front); a cancelled queue drag leaving a row dim.
- VoiceOver running for real: sliders and equalizer bands on every device.

## Fixed in a1e0edd, before the audit
Mac re-test (14 fixed, 11 broken or partial, 4 not checkable) passed: queue Clear crash, window buttons in the full-screen player, search focus, reopening the window,
side panel covering the page, "No Results" flash, signed-out Liked Music, Replay rows, small targets, lyrics source
label, 1.25x label, album labels, long titles, ellipses. iPad re-test: 25 fixed, 8 still broken or partial, no new crash reports. iPhone re-test: running.
