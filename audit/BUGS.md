# Bugs (logged, not fixed in the design audit)

One list for all rounds, no duplicates. Bugs already fixed in commit a1e0edd are listed at the end with what the
re-test showed. "Cause" is from reading code unless it says proven.

## Open

| ID | Severity | Device | Steps | Expected | Actual | Where | Likely cause | Suggested fix |
|---|---|---|---|---|---|---|---|---|
| BUG-001 | High | iPhone, iPad, Mac | Settings > Playback > Audio Labs > Open… | Audio Labs opens | Nothing, also on a fresh launch on iPhone. Opens from the full-screen player | Shared/Settings/SettingsPages.swift:408 | **Regression from a1e0edd.** Not proven: the `.sheet` on a `SettingsGroup` never presents | Fixed in this job, because this job's own commit caused it |
| BUG-002 | High | iPhone, iPad, Mac | Settings > Privacy > Clear… | Confirmation | Nothing appears, history cannot be cleared; it worked on iPhone before a1e0edd | Shared/Settings/SettingsPages.swift:497 | **Regression from a1e0edd** on iPhone. Same cause as BUG-001 | Fixed in this job, as BUG-001 |
| BUG-003 | Medium | Mac | Open a playlist's filter, type | Text goes into the field | Text is lost, field not focused | Shared/Screens/LibraryAndPlaylistView.swift | Focus set before the field exists | Set focus after it appears |
| BUG-004 | Low | Mac | Mute, quit, open again | Still muted | Not muted | RushCore/Playback/DualDeckAudioEngine.swift:44 | Deliberate, says a comment there | Decide |
| BUG-005 | Low | Mac | Start a new search | Old results go | Old results stay under the new words | State/AppState.swift | Results kept while refreshing | Clear them when the words change |
| BUG-006 | Low | Mac | Settings > Account > Import… | Sheet on Settings | Sheet on the main window | Shared/Settings/SettingsPages.swift | Shared state shown by RootSplitView | Present from Settings |
| BUG-007 | Low | All | Search with no connection | An error | "No Results" | State/AppState.swift | Errors dropped by `try?` | Keep the error and show it |
| BUG-008 | Low | iPhone, iPad | Quit and open again | Queue is back, paused | Player is empty | State/AppState.swift | Not built; the spec asks for it | Save queue and position |
| BUG-009 | Low | Mac | Karaoke in a window | Unknown | The whole window goes full screen | Shared/Player/KaraokeView.swift `fillsScreenWhileShown` | Probably meant | Decide |
| BUG-010 | Medium | iPad | Open the app, about 1 launch in 4 | Loading state | "No Content Loaded / Check your internet connection" flashes before Home loads | State/AppState.swift `bootstrap()` | Not proven: the page draws before `loadHome()` sets `isLoadingHome` | Start in the loading state |
| BUG-011 | Low | iPhone | Settings > General, change the language | Applies, or offers to do it | Asks to quit and reopen the app, which iPhone apps should not ask | Shared/Settings/SettingsPages.swift | Language is read once at launch | Decide: open the system language setting, or reload in place |
| BUG-012 | Low | iPhone | Full-screen player, Cover | AirPlay and Audio Labs reachable | Neither is on this tab | Shared/Player/ImmersiveNowPlayingView.swift | Not built there | Decide |
| BUG-013 | Low | iPhone, iPad | Settings > General | No own update check in a store app | Update check is present | Shared/Settings/SettingsPages.swift | Shared with the Mac; may be meant for the beta | Decide before a store release |

## Not checked yet
- Mac: ⌘← and ⌘→ in a text field (needs the app in front); a cancelled queue drag leaving a row dim.
- VoiceOver running for real: sliders and equalizer bands on every device.

## Fixed in a1e0edd, before the audit
Mac re-test (14 fixed, 11 broken or partial, 4 not checkable) passed: queue Clear crash, window buttons in the full-screen player, search focus, reopening the window,
side panel covering the page, "No Results" flash, signed-out Liked Music, Replay rows, small targets, lyrics source
label, 1.25x label, album labels, long titles, ellipses. iPad re-test: 25 fixed, 8 still broken or partial, no new crash reports. iPhone re-test: 24 fixed, 17 still broken or partial, 1 not checkable, 2 regressions (BUG-001, BUG-002).
