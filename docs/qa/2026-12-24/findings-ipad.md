# KresMusic QA and UX audit: iPad Pro 13-inch (M5) simulator

Device: 35F0D9E3-8395-49E5-850A-AC6FFF7591BF. Signed out. Portrait 952x1269 pt, landscape 1269x952 pt. Branch feature/mobile. No source edits, no commits, no credentials typed.

Source paths are relative to `/Users/mac/Documents/Projects/ytplayer/Sources/KresUI/`.
Screenshots are in `/private/tmp/claude-501/s/668684789140/scratchpad/shots/ipad/`.
"Cause (code reading)" means the cause was inferred from the source and not proven by a fix.

## Counts

Critical 2, High 7, Medium 13, Low 11 (33 findings).

## Tested

| Area | Controls tried | Result |
|---|---|---|
| Home | Refresh seen (not judged), list/grid switch, playlist card, Sign In banner | List/grid and card pass |
| Explore | Page load, both toolbar buttons; landscape | D31 |
| Side capsule | Open/close, Home, Library, Liked Music, Replay, account, Settings | D12, D14 |
| Library | Import button and sheet (invalid link, Cancel), Sign In, Liked Music and Up Next cards seen | D17 |
| Liked Music (signed out) | Page | D17 |
| Replay | 7/30/All, Share sheet (Cover/Color/Dark, Copy, Share…, Done); landscape | D22, D27 |
| Search | Type, Return, all filter chips, clear, recent searches, artist result, no results; both orientations | D10, D23 |
| Album | Play, Shuffle, filter, sort, Add all to Queue, row menu, long press, Back | D28 |
| Artist | Play, Back, About | About is cut at 4 lines with no expand (D29) |
| Playlist | Card open, row play, row swipe, Back swipe from left edge; both orientations | D3; Back swipe pass |
| Player bar | Like, More menu (all entries listed), transport, Audio Labs popover, Lyrics, Queue, full screen | Like opens sign-in, pass |
| Lyrics panel | Translate, Share Lyrics (lines, Square/Story, Cover/Color/Dark, Done) | D5, D21 |
| Queue panel | Lyrics/Queue tabs, long press, swipe, Party (Start, End), Clear, Close | D1, D3, D19 |
| Full screen | Close, codec badge, Karaoke, AirPlay, Audio Labs, More, Cover/Lyrics/Queue; both orientations | D2, D4, D6 |
| Song Info | Sheet, Done | D8 |
| Sign-in sheet | Google page loaded, Paste Cookie tab, Cancel | D16 |
| Settings | Account, General (language menu, Check Now), Appearance (glass strength, reset), Playback, Lyrics, Privacy (Clear…), Connections, Network (proxy picker, Test with empty host); portrait, plus Account/Privacy/Lyrics in landscape | D7, D9, D13, D15, D18 |
| Audio Labs | Speed slider and presets, sleep timer, EQ switch, preset menu, bass, spatial, Done | D11, D25, D26 |

## Critical

### D1. Clear Upcoming Queue crashes the app
- Page: Queue panel. Orientation: portrait (both runs).
- Steps: play any playlist, tap Queue in the player bar, tap Clear.
- Expected: Up Next empties. Actual: app quits to the Home Screen (SIGTRAP, array index out of range). 2 of 2 attempts.
- Evidence: `crash_clear_queue.ips`, `crash_clear_queue_2.ips`. Top app frame: `QueuePanelView.body`, FloatingGlassPlayerBar.swift:774.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:772-775` (`ForEach(upcomingStart..<engine.queue.count, id: \.self)` then `engine.queue[idx]`); button at :904-907.
- Fix: guard the index inside the row, or iterate over an array slice with stable item ids. Check the Previously Played loop (about :833) too.

### D2. Karaoke cannot be left by touch
- Page: full-screen player, Karaoke button. Orientation: portrait.
- Steps: start a song, open full screen, tap the microphone button, wait 3 s.
- Expected: a tap brings back the controls. Actual: controls hide and nothing brings them back. Tap, swipe down and left-edge swipe did nothing; the accessibility tree has no button at all. I had to terminate the app.
- Evidence: `karaoke_trapped.png`.
- Source: `Shared/Player/KaraokeView.swift:42-45`. Controls are shown only by `.onContinuousHover`. The only other exit is Escape (`Shared/RootSplitView.swift:217`).
- Fix: add `.onTapGesture` that sets `showsControls = true` and `lastMove = Date()`, keep Close always visible on touch, and keep it in the accessibility tree.

## High

### D3. Swiping a row also plays a song
- Page: Queue panel and track lists. Orientation: portrait.
- Steps: swipe a queue row left (Remove), or swipe a playlist row left (Like).
- Expected: only the swipe action. Actual: the action runs and the row's tap also fires. In the queue the row is removed and the next row starts playing (3 of 3). In the playlist the sign-in sheet opened and the swiped song started playing (1 of 1).
- Evidence: `queue_swipe_remove_jumped_to_wood.png`, `queue_after_swipe_plays_other.png`, `tracklist_swipe_result.png`.
- Source: `Shared/Components/GesturePrimitives.swift` (`RushSwipeActionRow`, `.simultaneousGesture(DragGesture…)`); rows are Buttons at `Shared/Components/TrackRowView.swift:44-66` and `FloatingGlassPlayerBar.swift:~1015`.
- Cause (code reading): the simultaneous drag does not cancel the Button, and the row moves with the finger, so the touch stays inside it.
- Fix: use `.highPriorityGesture` or disable the button while `offsetX != 0`.

### D4. Full-screen cover art does not fill its frame
- Page: full screen, Cover tab (default tab). Orientation: portrait and landscape.
- Steps: open full screen, tap the Cover icon, wait.
- Expected: art fills the rounded frame. Actual: art sits in the top left corner of a larger empty frame (about 481 pt of 663 pt in portrait), slowly grows and shrinks, and sometimes shows two offset images.
- Evidence: `fullscreen_cover_portrait.png`, `fullscreen_cover_landscape.png`, `fullscreen_cover_landscape_2.png`.
- Source: `Shared/Player/PlayerCover.swift:17-32`, `Shared/Player/ImmersiveNowPlayingView.swift:539-545`.
- Cause (code reading, suspicion): the 14 s `repeatForever` drift animation also captures the size change from the split layout.
- Fix: limit that animation to the scale effect only (`.animation(_:) { $0.scaleEffect(…) }`).

### D5. Raw internal error shown in lyrics
- Page: Lyrics panel. Orientation: portrait.
- Steps: play a song with lyrics, open Lyrics, tap Translate.
- Expected: translation, or a plain message. Actual: `KresCoreBindings.KresFfiError.Core(detail: "…` in one cut-off line.
- Evidence: `lyrics_translate_raw_error.png`.
- Source: `Shared/Player/WordSyncedLyricsView.swift:409`, shown at :44-49.
- Fix: show "Couldn't translate these lyrics. Try again." and log the detail. Why the translation fails was not investigated.

### D6. Audio quality popover opens off screen
- Page: full screen, "AAC · 130 kbps" badge. Orientation: portrait.
- Steps: tap the badge.
- Expected: "Stats for nerds" popover below the badge. Actual: it opens above the badge, past the top edge. Only a sliver with the arrow shows; rows report y = -6 to 104.
- Evidence: `fullscreen_codec_popover_sliver.png`.
- Source: `Shared/Player/ImmersiveNowPlayingView.swift:205` (`arrowEdge: .bottom`).
- Fix: `arrowEdge: .top`.

### D7. Clear listening history does nothing
- Page: Settings > Privacy. Orientation: both.
- Steps: tap Clear….
- Expected: a confirmation dialog. Actual: nothing; the screen is identical 3 s later. A privacy control is unusable.
- Evidence: `privacy_clear_confirm.png`.
- Source: `Shared/Settings/SettingsPages.swift:486-500`.
- Cause (code reading, suspicion): `.confirmationDialog` sits on a row that `SettingsGroup` rebuilds through `Group(subviews:)`.
- Fix: move the dialog to the page's outer view, or use `.alert`.

### D8. Song Info shows Duration 0:00
- Page: Song Info sheet. Orientation: portrait.
- Steps: play a song from the artist page, open More > Song Info….
- Expected: 3:46, as in the player bar. Actual: 0:00.
- Evidence: `songinfo_duration0.png`.
- Source: `Shared/Player/TrackInfoSheet.swift:59`.
- Fix: use the engine duration for the current track, and hide the row when unknown (`songLength` already does this elsewhere).

### D9. Equalizer bands are invisible to VoiceOver
- Page: Audio Labs. Orientation: portrait.
- Steps: inspect the accessibility tree with the equalizer on.
- Expected: ten adjustable elements. Actual: none. The ten bands cannot be read or changed with VoiceOver.
- Evidence: `audiolabs.png`.
- Source: `Shared/Player/AudioLabsSheet.swift:~329` (`VerticalEQSlider`, drag gesture only).
- Fix: add `.accessibilityElement`, label with the frequency, value in dB, and `.accessibilityAdjustableAction`.

## Medium

### D10. Search suggestions stay above the results
- Search, portrait. Type a query, press Return, switch chips. Suggestions remain and push results down.
- Evidence: `search_results_suggestions_stuck.png`. Source: `Shared/Screens/SearchView.swift:~147`.
- Fix: hide suggestions after submit and show them again when the text changes.

### D11. Missing or wrong accessibility labels
- Account button in the capsule reads "Add People/Follow" (`RootSplitView.swift:833`; same symbol at `HomeAndExploreViews.swift:115`).
- Search clear and recent-search remove buttons both read "Close" (`SearchView.swift`).
- Speed slider (reads `0.3333333432674408`), bass, volume and seek sliders and the cookie fields have no label.
- Song row labels omit the artist ("Opalite, 3:56"). The explicit badge reads "E" (`TrackRowView.swift:105`).
- The party QR code is not in the accessibility tree.

### D12. Side capsule covers page content and has no text labels
- All root pages, both orientations. With the capsule open it covers the start of the page title and the first card. Icons only.
- Evidence: `sidebar_open.png`. Source: `Shared/RootSplitView.swift` (capsule, about :560).
- The floating capsule itself is intended; the overlap is the problem. Fix: inset the content while it is open, or dim and close on outside tap.

### D13. Lyrics settings has a blank row
- Settings > Lyrics with no current lyrics. The "Where Lyrics Come From" row is an empty band. With lyrics loaded it renders.
- Evidence: `settings_lyrics_blankrow.png`. Source: `Shared/Settings/SettingsPages.swift:~435`, `SettingsComponents.swift` (`SideOrBelow`).
- Fix: give the control a placeholder such as "No song playing".

### D14. Touch targets under 44 pt almost everywhere
Measured with inspect:
- AirPlay in the landscape bar: 27x31 (`FloatingGlassPlayerBar.swift:433-437`, frame 28x28).
- More in the player bar 30x30; Sort Tracks 30x29.
- Capsule items 35x35 and 40x40; transport 40x40; utility buttons 41x40.
- Segmented controls 29 to 30 pt tall (Replay range, sleep timer, proxy, share options).
- Text fields 20 to 32 pt; sliders 22 to 25 pt.
- Queue and lyrics panel buttons 40 pt; Sign In 73x40.

### D15. Network fields are hard to focus and use the wrong keyboard
- Settings > Network with HTTP chosen. A tap in the 44 pt box padding does nothing; only the inner 20 pt field focuses. Host, Port and User capitalise; Port shows a letter keyboard with predictions.
- Evidence: `proxy_keyboard.png`. Source: `SettingsPages.swift:~711-717`, `SettingsComponents.swift` (`SettingsField`).
- Fix: `.keyboardType(.numberPad / .URL)`, `.textInputAutocapitalization(.never)`, `.autocorrectionDisabled()`, focus on box tap.

### D16. Cookie sign-in instructions are for a desktop browser
- Sign-in > Paste Cookie asks to use browser developer tools, which an iPad does not have.
- Evidence: `signin_cookie.png`. Source: `Shared/Settings/YouTubeLoginSheet.swift`.
- Fix: say "Copy the cookie on a computer", or hide the tab on touch.

### D17. Signed-out Liked Music has no title and no Sign In button
- Library and Home offer Sign In; this page does not. Evidence: `liked_signedout.png`.
- Source: `Shared/Screens/LibraryAndPlaylistView.swift` (liked music view).

### D18. Settings has no Close button, and Audio Labs "Done" also closes Settings
- Settings can be left only by tapping outside (or swiping). The sheet edge is nearly invisible.
- Settings > Playback > Open Audio Labs > Done returns to the page behind, not to Settings.
- Source: `Shared/Settings/SettingsView.swift:134`.

### D19. Long press on a queue row leaves it dimmed
- Queue panel. Long press a row, dismiss the menu without choosing. The row stays at 45% opacity, seen for more than 4 s. Observed once.
- Evidence: `queue_row_stuck_dim.png`. Source: `FloatingGlassPlayerBar.swift:810-815` (`draggedIndex` is set in `onDrag` and reset only on drop).

### D20. Queue and lyrics panel is very small on a 13" screen
- 270x490 pt. Titles truncate ("Underneath the Tre…") while most of the screen is empty.
- Evidence: `queue_panel.png`, `party_portrait.png`. Fix: about 360 pt wide and most of the height on iPad.

### D21. Lyrics source label is cut to one letter
- Lyrics panel footer shows "E" or "B" instead of "BetterLyrics".
- Evidence: `lyrics_toolbar_crop.png`, `lyrics_translate_raw_error.png`. Source: `WordSyncedLyricsView.swift:~165-180` (`fittedFooter`).
- Fix: drop the label or the offset control in the narrow panel.

### D22. Replay rows look like a list but do nothing
- Top Songs and Top Artists are static text, without artwork, with a very wide gap between title and count.
- Evidence: `replay_landscape.png`. Source: `Shared/Screens/RustLibraryViews.swift:277-` (`ReplayView`).

## Low

- D23. Artists filter shows one horizontal row with about 600 pt empty below; use a grid. `search_artists_filter.png`, `SearchView.swift:~499-548`.
- D24. Launch shows a blank black screen for several seconds (still blank at about 4 s, loaded by about 12 s). Simulator debug build, so confirm on hardware.
- D25. EQ value shows "-0" (1K, Bass Boost). `audiolabs_eq_minus0.png`, `AudioLabsSheet.swift:~180`.
- D26. Audio Labs ships a disabled "Skip Silence, Coming soon" row. Its fixed 610 pt height hides the EQ frequency labels until scrolled, although the screen has room. `audiolabs_cut_portrait.png`, `AudioLabsSheet.swift:294`.
- D27. Share sheet preview is a generic placeholder; the first Share… takes several seconds with no feedback. `Shared/Sharing/CardExport.swift`, `ReplayShareSheet.swift`.
- D28. Album page: no artist name in the header; filter field is not focused after tapping the magnifier; no empty state for a filter with no match; "Add all to Queue" gives no feedback. `album_filter_noresults.png`, `LibraryAndPlaylistView.swift:334-547`.
- D29. Artist "About" is cut at 4 lines with no way to read the rest. `LibraryAndPlaylistView.swift:667-675`.
- D30. Internal client name "VISIONOS" is shown in Song Info, Audio popover and Stats. `TrackInfoSheet.swift:63`, `ImmersiveNowPlayingView.swift:~212`.
- D31. Video thumbnails on Explore are letterboxed with black bars inside square cards. `explore_landscape.png`, `HomeAndExploreViews.swift`.
- D32. The app stays dark when the system is in light appearance, and Settings has no theme choice. Likely intended. `Mobile/MobileApp.swift:21`.
- D33. Portrait player bar truncates "Select a track to start Kres…". `FloatingGlassPlayerBar.swift:258`.

## Noted, not counted

- Lyric lines overlap for a moment in Karaoke during a line change (`karaoke_portrait.png`); it settles.
- One playlist jumped from track 1 to track 3 within seconds of pressing play in landscape. Seen once, cause unknown.
- Spatial Sound has both a switch and an "Off" segment.

## Not tested, and why

- Anything that needs a signed-in account: library content, liked songs, playlists you own, like/unlike result, account switcher, sync.
- Actual Google or cookie sign-in (no credentials by instruction).
- AirPlay route picker (the tap showed nothing in the simulator), real audio output, sound of EQ/spatial/crossfade, sleep timer expiry.
- Party with a real guest phone; Copy Link result.
- Save Clip, completing a system share, a completed Apple Music/Spotify import.
- Clear listening history itself (D7 blocks it) and clearing recent searches.
- Split View, Stage Manager, hardware keyboard, pointer, VoiceOver running, Dynamic Type sizes, Increase Contrast, Reduce Motion, numeric contrast measurement.
- Landscape was not repeated for: Album, Artist, Liked Music, Import sheet, sign-in sheet, Song Info, share sheets, Party, Karaoke, Audio Labs full sheet, Settings > General/Appearance/Playback/Connections/Network.
- Empty-queue state.
- Search Top Result Play and Play Next, Home song rows' More menu, the pill's Shuffle, Repeat, AirPlay and volume controls in landscape, and Previous/Next as separate checks.

## State left on the simulator

Portrait, playback paused, app running on a playlist page. Party ended, EQ off and Flat, proxy Off, glass strength back to 35%. Added by testing: recent searches, Replay history. The app was terminated or crashed and relaunched three times. System appearance was not changed.
