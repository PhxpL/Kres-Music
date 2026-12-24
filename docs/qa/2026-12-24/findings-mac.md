# KresMusic macOS QA and UX audit

Date: 2026-12-24. Build: isolated copy `com.kresmusic.clicktest`, branch `feature/mobile` (HEAD 1a91b9f). Signed out. Method: background accessibility clicks and window captures. Screenshots are in `shots/mac/`. Source paths are relative to `/Users/mac/Documents/Projects/ytplayer/Sources/KresUI/` unless they start with `RushCore/`.

## Test incident (read first; not an app finding)

After the crash in M1, a second instance of the test copy was started through LaunchServices without `CFFIXED_USER_HOME` (probably by the automation tool; not confirmed). For a short time it had the real `~/Library/Application Support/KresMusic/kres.db` open and may have written to `~/Library/Caches/com.rush.artwork-urlcache`. It was killed and the copy was relaunched isolated. `kres.db` (Dec 20) and `kres.db-wal` (Dec 23 21:02) were not modified. Only `kres.db-shm` and the folder timestamp changed (00:35). The test copy also has its own `~/Library/Preferences/com.kresmusic.clicktest.plist`, because macOS preferences ignore `CFFIXED_USER_HOME`.

## Tested

| Area | What was clicked | Result |
|---|---|---|
| Sidebar | All 8 destinations, Playlists collapse/expand, sidebar collapse/expand, gear | Work |
| Home | List/Grid toggle, Christmas Hits playlist | Work (M24, M25) |
| Explore, Library, Liked Music, Local Library | Opened; import sheet with an invalid link, Cancel | Work (M11, M12) |
| Downloads | Opened (empty state) | Works |
| Search | Typing, recent search, Top Result Play, filters Artists and Playlists | Work (M5, M9, M10, M20) |
| Album, playlist, artist pages | Opened; album Play; playlist filter field | Work (M11, M24, M25) |
| Player bar | Play/pause, Like (opens sign-in sheet), Audio popover, Lyrics, Queue | Work (M3, M18) |
| Sign-in sheet | Web tab, Paste Cookie tab, Cancel (nothing typed) | Works |
| Audio Labs | Speed chips, sleep timer, EQ switch, spatial switch and preset, Done | Work (M7, M17, M23) |
| Side panel | Lyrics, Queue, AutoPlay off/on, Party, Clear, close | Clear crashes (M1) |
| Full-screen player | Cover, Lyrics, Queue tabs, Close | Work (M4) |
| Karaoke | Start, Leave | Works (no timed lyrics for that song) |
| Mini player, desktop lyrics | Shown, inspected, hidden through the menu | Work |
| Song Info, Share Lyrics | Go to Artist, Done; format, style, line selection | Work (M22) |
| Replay | 7 days range, Share sheet, Done | Work (M14) |
| Settings | All 10 pages, search field, proxy type switched and set back to Off | Work (M16, M19, M21) |
| Menus | Playback: Song Info, mini player, desktop lyrics, Share Lyrics, Search, Back, Private Session on/off, Volume Down, full-screen player. Window: Close, Move & Resize, Fill | See M6, M9, M15 |
| Window sizes | 723x532, 1200x800, full screen area (Fill) | See M3 |
| Process health | Alive after all actions except M1. One new crash report (M1) | |

## Findings

### Critical

**M1. "Clear" in the queue crashes the app**
- Page: Queue side panel.
- Steps: play an album, open Queue, press Clear.
- Expected: upcoming songs are removed.
- Actual: the app quits. `EXC_BREAKPOINT`, "Swift runtime failure: Index out of range". Seen once; not repeated, because of the incident above.
- Evidence: `shots/mac/crash-clear-queue.ips` (original `~/Library/Logs/DiagnosticReports/Rush-2026-12-24-003529.ips`).
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:773-774` (`ForEach(upcomingStart..<engine.queue.count, id: \.self)` then `engine.queue[idx]`). Line 832 ("Previously Played") uses the same pattern.
- Fix: iterate a snapshot (`Array(engine.queue.enumerated())`) keyed by a stable ID, or guard the index inside the row. Add an Undo for Clear.

### High

**M2. Custom sliders have no accessibility label and no keyboard control**
- Page: player bar, full-screen player, Settings, Audio Labs.
- Expected: each slider is announced with a name and a meaningful value, and can be focused and moved with arrow keys.
- Actual: the accessibility tree shows no named slider; seek position is exposed as a percentage (code), not a time.
- Source: `Shared/Theme/RustGlassEngine.swift:576` (`RustGlassDropletSlider`), lines 705-706.
- Fix: add a label and value-text parameter, or use `.accessibilityRepresentation { Slider(...) }`; make it focusable and handle arrow keys.

**M3. The default window hides main controls**
- Page: player bar at 1200x800 with the sidebar open, and at small sizes.
- Actual: no volume slider, mute, AirPlay, Mini Player, shuffle or repeat at the default size. At 723x532 the More and Audio Labs buttons are also gone. Collapsing the sidebar brings all of them back at 1200x800.
- Evidence: `album.jpg`, `small-queue.jpg`, `large-home.jpg`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:21` (`pageWidth < 1120` is "medium"), lines 211-213.
- Fix: keep volume and shuffle/repeat at medium width (compact volume popover), or lower the threshold below the default page width (about 984).

**M4. Full-screen player hides the close, minimise and zoom buttons**
- Steps: open the full-screen player in a normal window.
- Expected: the traffic lights stay.
- Actual: they disappear, so the window cannot be closed or minimised with the mouse.
- Evidence: `fullplayer-cover.jpg`, `fullplayer-queue.jpg`.
- Source: `Shared/RootSplitView.swift:131`, `Mac/MacWindowViews.swift:69`.
- Fix: hide only the toolbar items and background, and keep the standard window buttons visible.

**M5. Search (Cmd-F) does not focus the search field**
- Steps: Playback > Search, then type.
- Actual: nothing appears until the field is clicked. The same happens when opening Search from the sidebar.
- Evidence: observed in the app; confirmed in code, `searchFieldFocused` is declared and bound but never set.
- Source: `Shared/Screens/SearchView.swift:8` and `:60`.
- Fix: set `searchFieldFocused = true` on appear and each time the Search command runs.

**M6. No menu command brings back a closed main window**
- Steps: close the main window; look in the Window and Playback menus. Then quit the process and start it again.
- Expected: a menu item reopens the window, and a new launch shows a window.
- Actual: the Window menu lists no main window and there is no New Window. Two relaunches in a row opened no window at all.
- Caveat: the copy was launched by running its binary and stopped with `kill`. A Dock click (reopen event) was not tested and may restore the window.
- Source: `Mac/MainWindow.swift:34` (`CommandGroup(replacing: .newItem) {}`).
- Fix: add Window > KresMusic (Cmd-0) using `openWindow`, and open the main window at launch if none was restored.

**M7. EQ band sliders are invisible to assistive technology**
- Page: Audio Labs.
- Actual: no accessibility elements, no keyboard control; reset is an undocumented double-click.
- Evidence: `audiolabs-bottom.jpg`.
- Source: `Shared/Player/AudioLabsSheet.swift:329` (`VerticalEQSlider`).
- Fix: add label (band frequency), value in dB, adjustable action, focus and arrow keys, and a visible Reset.

### Medium

**M8. Side panel covers page content instead of reflowing**
- Actual: the Lyrics/Queue panel hides the Local Library "Add Folder..." button and Library cards, and at small sizes most of the page.
- Evidence: `panel-covers-addfolder.jpg`, `small-home.jpg`.
- Source: `Shared/RootSplitView.swift:269-297`. Fix: inset the content by the panel width, or use `.inspector`.

**M9. Cmd-Left and Cmd-Right are taken for Previous and Next**
- Actual (menu definition; key presses not sent): these are the standard "move to start/end of line" keys in text fields, including Search. Cmd-P is used for Play/Pause although it normally means Print (Space also works, handled in `RootSplitView.swift:182`).
- Source: `Mac/RushApp.swift:42`, `:58`. Fix: disable these while a text field has focus, or use other combinations.

**M10. "No Results" flashes while typing, and suggestions stay after submit**
- Actual: "No Results" shows during the 220 ms debounce. After Return, the suggestion list (including a copy of the query) stays and pushes results down.
- Evidence: `search-noresults-flash.jpg`, `search-suggestions-stay.jpg`.
- Source: `State/AppState.swift:1187-1230`. Fix: set the searching state when the query changes, and clear `searchSuggestions` on submit.
- Code reading only: network errors are swallowed with `try?`, so offline would read as "No Results".

**M11. Playlist filter with no match shows a blank page**
- Also: the magnifier button does not focus the "Filter tracks..." field.
- Evidence: `playlist-filter-empty.jpg`. Source: `Shared/Screens/LibraryAndPlaylistView.swift:334`. Fix: `ContentUnavailableView.search` and focus the field.

**M12. Signed-out Liked Music has no title and no Sign In button**
- The Library page has both. Evidence: `liked-signedout.jpg`. Source: `Shared/Screens/LibraryAndPlaylistView.swift:370`. Fix: same header and button as Library (`:81`).

**M13. Appearance is forced dark**
- Light mode is ignored in the main, Party and Settings windows. Source: `Mac/RushApp.swift:25`, `:186`, `:206`. Fix: follow the system, or state that dark-only is deliberate.

**M14. Replay rows cannot be played or opened**
- Top Songs and Top Artists rows are plain text: no click, no hover, no accessibility button.
- Evidence: `replay-large.jpg`. Source: `Shared/Screens/RustLibraryViews.swift:424` (`replayRow`). Fix: make rows buttons (play song, open artist) with a context menu.

**M15. Menu has two items that do the same thing**
- "Now Playing" (Cmd-L) and "Full-Screen Player" (Cmd-Shift-F) run identical code. Also: View has no sidebar toggle but keeps tab items, and Edit has no Find.
- Source: `Mac/RushApp.swift:127-140`. Fix: remove one item; add `SidebarCommands()`.

**M16. Settings > Playback "Open..." opens Audio Labs in the main window**
- Expected: it opens where the button was pressed. Evidence: `settings-opens-sheet.jpg`, `settings-sheet-in-main.jpg`. Source: `Shared/Settings/SettingsPages.swift:404`.

**M17. Several switches and buttons have no accessible name**
- Seen without a title: Skip Silence and EQ switches, karaoke "Quieter Vocals" switch, the AAC quality chip and the karaoke microphone button in the full-screen player, and the Search field's clear button (code). The AirPlay control also exposes a second element, "show external playback menu".
- Source: `Shared/Player/AudioLabsSheet.swift:121`, `Shared/Screens/SearchView.swift:64-74`. Fix: `.accessibilityLabel` and `.help`.
- Code reading only: the menu bar extra's transport icons have no label (`Mac/RushApp.swift:235`).

**M18. Very small and faint hit targets**
- The player bar "More" button is 20x14 and hard to see; the Grid toggle is 12x12; suggestion "fill" arrows are 10x10.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:278-288`. Fix: at least 24x24 with secondary-label contrast.

**M19. Lyrics source label is cut to "B..." in the side panel**
- Evidence: `lyrics-panel-truncated.jpg`. Source: `Shared/Player/WordSyncedLyricsView.swift:180-184`. Also, each word of the current line is a separate accessibility button, so VoiceOver reads the line word by word.

**M20. Artists and Playlists filters show one horizontal row only**
- The rest of the page is empty and mouse users must scroll sideways. Evidence: `search-playlists-filter.jpg`. Source: `Shared/Screens/SearchView.swift`. Fix: use a wrapping grid when a single filter is selected.

### Low

**M21. Internal and debug wording is shown to users.** Stream source "VISIONOS" (`audio-popover.jpg`, `songinfo.jpg`; `FloatingGlassPlayerBar.swift:686`, `TrackInfoSheet.swift:63`). Network footer "kres-core v0.1.0 - SQLite schema v2 - Route: Direct" (`settings-network.jpg`).

**M22. Speed 1.25x is shown as "1.2x".** `%.2g` rounds it. `Shared/Player/AudioLabsSheet.swift:45`, `:69`, `FloatingGlassPlayerBar.swift:643`. Fix: `rate.formatted()`.

**M23. Audio Labs polish.** Disabled "Skip Silence - Coming soon" switch, "+0" EQ values, "Spatial Sound" written twice, sleep option "End" is unclear. The popover is titled "Audio & Playback" but its button says "Audio Labs" and contains another "Audio Labs" button. `AudioLabsSheet.swift:121-124`, `:254-264`.

**M24. Repeated or missing page labels.** "Playlist - 2026" under a "Playlist" label, "Album" twice, and the album header shows no artist. `Shared/Screens/LibraryAndPlaylistView.swift:419-430`. Page titles also sit a few points differently on Local Library and Replay.

**M25. Two loading indicators at once.** A "Refreshing..." pill and a "Loading..." spinner on first load of a playlist; the pill also appears when only a search filter changes. `Shared/Components/GesturePrimitives.swift:230`.

**M26. A cancelled queue drag can leave the row dimmed.** Seen after a synthetic drag, so it needs a manual check. `FloatingGlassPlayerBar.swift:811`, `:991` (reset only in `performDrop`).

**M27. Mute is not remembered.** After muting and relaunching, the stored volume was 0.05 (the last non-zero step). `RushCore/Playback/DualDeckAudioEngine.swift:44`, `:189`.

**M28. Song title is cut in a wide window.** "Someone Like..." while the player bar has free room (`large-home.jpg`).

**M29. Ellipsis style is inconsistent.** Some buttons use "..." and others the "…" character (Settings, Share sheets).

## Not tested, and why

- Context (right-click) menus and pop-up menus (Sort, More, quality, language, preset pickers): the background tool refuses to open them.
- Keyboard shortcuts as key presses, Escape behaviour, Tab focus order: only menu items were pressed. Escape did not close the full-screen player or queue panel when sent in the background, which may be a tool limit, so it is not listed as a bug.
- Hover states, tooltips, hover-only mini player buttons (compact, show main window, close) and VoiceOver itself.
- Signed-in features (Like, library sync, account, playlists): signing in was not allowed.
- Starting a party: skipped, because the firewall would likely raise a system prompt on the user's screen and the action opens a LAN server.
- Add Folder panel, Save Image, Save Clip, Share, Copy buttons: would open system panels, write outside the scratchpad or change the clipboard.
- History "Clear..." confirmation: no dialog was seen, result inconclusive. Help menu item: not pressed.
- Stop, Refresh and AutoPlay menu items, account button, artist Play/Shuffle, Home carousel arrows: not reached.
- Drag to reorder (only the cancel case in M26).

The test copy is left running, isolated, with no open window (see M6).
