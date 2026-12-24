# KresMusic iPhone QA and UX audit

Device: iPhone 18 Pro simulator (166F86E7-D262-4381-B1B6-173CD2CB09D3), 402x874 pt, about 1.794 px per pt, signed out. Branch `feature/mobile`. Sizes in points are converted from accessibility frames.

Screenshot paths are relative to `/private/tmp/claude-501/s/668684789140/scratchpad/shots/iphone/`. Source paths are relative to `/Users/mac/Documents/Projects/ytplayer/Sources/KresUI/`. "Cause (code reading)" marks an explanation that was read in the code and not proven by a fix.

Counts: 1 critical, 7 high, 20 medium, 14 low (42 in total).

## Critical

### P1. Karaoke traps the user
- Page: full player, More, Start Karaoke.
- Steps: start karaoke while a song plays and wait 3 seconds.
- Expected: a tap brings the controls back, and there is always a way out.
- Actual: all controls fade out and never return. Tap, long press, swipe down and edge swipe did nothing. I had to terminate the app.
- Screenshot: `karaoke-stuck-no-controls.png`
- Source: `Shared/Player/KaraokeView.swift:33-43`. Cause (code reading): only `.onContinuousHover` sets `showsControls`, and touch has no hover.
- Fix: toggle `showsControls` with `onTapGesture`, keep "Leave Karaoke" always visible on touch, and expose it to VoiceOver.

## High

### P2. Swiping a queue row also plays a song
- Page: queue (side panel and full player Queue tab).
- Steps: (a) swipe an Up Next row left past the threshold to Remove it; (b) swipe a row about 33 pt, below the threshold, and release.
- Expected: (a) only that song is removed; (b) the row snaps back and nothing else happens.
- Actual: (a) the song is removed and playback jumps to the song that moved into its place; (b) the row's song starts playing.
- Screenshot: `queue-before-swipe.png`, `queue-after-swipe.png`
- Source: `Shared/Components/GesturePrimitives.swift:58-73`, `Shared/Player/FloatingGlassPlayerBar.swift:1015` (row `Button`), `:793-800` region (Remove action). Cause (code reading): the swipe is a `simultaneousGesture`, so the row button still fires on release; the rows are keyed by index, so after a removal the button plays the next song.
- Fix: cancel or ignore the row tap while a horizontal drag is active, and give queue rows a stable identity instead of `id: \.self` over indices.

### P3. Scrolled pages draw buttons and the player rail over content
- Page: artist, search, album and playlist pages after scrolling down.
- Actual: the menu, Back and Search buttons sit on top of titles and body text ("Search" reads as "arch", the About text is unreadable). There is no scroll edge effect. The player becomes a vertical rail at the lower left that covers album art and titles. Explore shrinks to a 22 pt element hidden under Search but stays in the accessibility tree.
- Screenshot: `artist-scrolled.png`, `search-scrolled-overlap.png`, `artist-scrolled-rail.png`
- Source: `Shared/RootSplitView.swift:95, 247` (insets and floating header), `Shared/Player/PlayerPill.swift:5`.
- Fix: add a top scroll edge effect or material band behind the header, reserve a leading inset for the rail or keep a compact bottom bar on iPhone, and remove the collapsed Explore button from accessibility.

### P4. Cookie sign-in is unusable with the keyboard open
- Page: Sign In, Paste Cookie.
- Steps: focus the cookie text editor.
- Actual: the sheet shifts so the title and Cancel leave the screen, the action buttons are behind the keyboard, tapping outside does not dismiss it, and there is no Done button (Return inserts a new line). Autocorrect and capitalisation are on, and the AuthUser index field shows a letter keyboard.
- Screenshot: `signin-keyboard.png`, `signin-cookie.png`
- Source: `Shared/Settings/YouTubeLoginSheet.swift:218-234`
- Fix: put the form in a `ScrollView` with `.scrollDismissesKeyboard`, add a keyboard toolbar Done, disable autocorrection and capitalisation, and use `.keyboardType(.numberPad)` for AuthUser.

### P5. Share Lyrics sheet uses the Mac two-column layout
- Actual: the lyric picker is about 94 pt wide and Thai lines wrap into three to six lines.
- Screenshot: `share-lyrics.png`
- Source: `Shared/Sharing/LyricShareSheet.swift:45-60` (`HStack` with a fixed 250 pt column)
- Fix: stack preview over picker when the width is compact.

### P6. Equalizer bands are invisible to VoiceOver
- Page: Settings, Playback, Audio Labs (also from the full player).
- Actual: none of the ten band sliders appears in the accessibility tree; only the "+0" and frequency texts do. Playback Speed reads its value as "0.3333333432674408" and has no label.
- Screenshot: `audio-labs.png`
- Source: `Shared/Player/AudioLabsSheet.swift:329` (`VerticalEQSlider`), `:58` (speed slider)
- Fix: add `accessibilityElement`, a label per band, a value in dB and `accessibilityAdjustableAction`; give the speed slider a label and value.

### P7. Karaoke "Quieter Vocals" label breaks into six short lines
- Screenshot: `karaoke.png`
- Source: `Shared/Player/KaraokeView.swift:120-133` (switch and label inside one wide `HStack`). The title is also truncated (`:98-116`).
- Fix: move the switch to its own row on compact width.

### P8. Translation failure shows an internal error string
- Actual: `KresCoreBindings.KresFfiError.Core(detail: "Network error: Translation returned HTTP 429 Too Many Requests")`, truncated on screen.
- Screenshot: `lyrics-translate-raw-error.png`
- Source: `Shared/Player/WordSyncedLyricsView.swift:409`
- Fix: map errors to a short message such as "Translation is busy. Try again in a minute."

## Medium

### P9. "Where Lyrics Come From" row is blank in Settings
- Page: Settings, Lyrics, with no lyrics loaded. A divider and an empty area show; the title and subtitle are missing (English and Thai).
- Screenshot: `settings-lyrics.png`
- Source: `Shared/Theme/TouchDesign.swift:91`; `Shared/Settings/SettingsPages.swift:435-441`. Cause (code reading): `SideOrBelow` returns a zero size unless it has exactly two subviews, and the row's control is empty. Any touch `SettingsRow` with a conditional control is affected.
- Fix: lay out a single subview at full width.

### P10. "Done" in Audio Labs also closes Settings
- Steps: Settings, Playback, Audio Labs "Open…", Done. Reproduced twice.
- Expected: return to Settings. Actual: back on the underlying page.
- Source: `Shared/Settings/SettingsPages.swift:403-406` (`AppWindow.show()` closes Settings), `Shared/RootSplitView.swift:196`
- Fix: on touch, present Audio Labs from inside the Settings sheet.

### P11. Settings has no close button and no drag indicator
- Only an undiscoverable swipe down closes it.
- Source: `Mobile/MobileWindowViews.swift:125-130`
- Fix: add Done and `.presentationDragIndicator(.visible)`.

### P12. Volume opens an almost empty full-height sheet
- From the collapsed player rail: one mute button and a slider, no title, close button or grabber; the slider has no label or value for VoiceOver.
- Screenshot: `volume-sheet.png`
- Source: `Shared/Player/PlayerPill.swift:77, 100-118`
- Fix: `.presentationCompactAdaptation(.popover)` or a small detent, plus a slider label and value.

### P13. Song Info shows "Duration 0:00" and floats in a full-height sheet
- The song was 3:23. Content is centred vertically and there is no grabber.
- Screenshot: `song-info.png`
- Source: `Shared/Player/TrackInfoSheet.swift:59`, `Shared/RootSplitView.swift:205`
- Fix: fall back to the engine duration or hide the row; use detents and a drag indicator.

### P14. Import sheet footer is cramped
- "Create Playl…" is truncated and the sign-in caption wraps badly.
- Screenshot: `import-sheet.png`
- Source: `Shared/Screens/AlbumImportSheet.swift:54-64`
- Fix: stack the footer on compact width.

### P15. Text fields only respond on the text line
- Search, filter and proxy fields look about 45 pt tall, but the tappable field is 22 to 26 pt; tapping the padding does nothing.
- Source: `Shared/Screens/SearchView.swift:50`, `Shared/Screens/LibraryAndPlaylistView.swift:334`, `Shared/Settings/SettingsPages.swift:712` area
- Fix: make the whole box focus the field.

### P16. Proxy fields use the wrong keyboard
- Port shows a letter keyboard with predictive text; no URL or number keyboard is set.
- Screenshot: `proxy-port-keyboard.png`
- Source: `Shared/Settings/SettingsPages.swift:712` area
- Fix: `.keyboardType(.numberPad)` for Port, `.URL` for Host, autocorrection off.

### P17. Search suggestions stay open after submit
- Results are pushed below the fold after Return or a filter change, and the Return key is not labelled "search".
- Source: `Shared/Screens/SearchView.swift:61, 147, 313`
- Fix: hide suggestions on submit and add `.submitLabel(.search)`.

### P18. Liked Music signed out has no Sign In button
- The page shows "Sign In for Your Library" with no action and no page title. (The Library tab's own empty state code has a button.)
- Screenshot: `liked-signed-out.png`
- Source: `Shared/Screens/LibraryAndPlaylistView.swift:370-376`
- Fix: add the same "Sign In with Google" button through `ContentUnavailableView` actions.

### P19. Sidebar account button is read as "Add People/Follow"
- The default name of the SF Symbol is used (also "เพิ่มผู้คน/ติดตาม" in Thai). The decorative icon on the Home sign-in card has the same name.
- Source: `Shared/RootSplitView.swift:833`, `Shared/Screens/HomeAndExploreViews.swift:115`
- Fix: label the button "Sign In" or "Account" and hide the decorative icon.

### P20. Sidebar is icon-only with small targets and no scrim
- Items are 38 pt, have no visible text, and the page behind stays in the accessibility tree.
- Screenshot: `sidebar.png`
- Source: `Shared/RootSplitView.swift:343` (38x38 frames), `:66-81`
- Fix: 44 pt items with labels, a dimming scrim, and `accessibilityAddTraits(.isModal)`.

### P21. Sliders and Sort button are below 44 pt
- Seek sliders are about 26 pt high; Sort Tracks is 32 pt.
- Source: `Shared/Screens/LibraryAndPlaylistView.swift:536`; seek slider in the player bar
- Fix: enlarge the hit area without changing the drawing.

### P22. Queue row menu has no "Remove from Queue"
- Removal exists only as a hidden swipe (which is broken, see P2).
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:1089-1091`
- Fix: add a destructive menu item in the queue.

### P23. Lyrics with nothing playing says "No lyrics were found for this song."
- Screenshot: `lyrics-nothing-playing.png`
- Source: `Shared/Player/WordSyncedLyricsView.swift:57`
- Fix: show "Play a song to see lyrics".

### P24. Filter with no matches shows a blank area
- Screenshot: `filter-no-results.png`
- Source: `Shared/Screens/LibraryAndPlaylistView.swift:330-345` area
- Fix: `ContentUnavailableView.search`.

### P25. Share card sheet has no "Save Image"
- The share thumbnail is also a generic placeholder.
- Screenshot: `share-sheet-no-save-image.png`
- Source: `Shared/Sharing/CardExport.swift:111`. Cause (code reading): the built Info.plist has no `NSPhotoLibraryAddUsageDescription`.
- Fix: add the key and pass a `SharePreview` with the card image.

### P26. Lyrics are read word by word by VoiceOver
- The active line is one button per word, with duplicates ("Right", "Right"); lines hidden behind the footer stay exposed. The full player "Close" frame spans the width in one layout and overlaps AirPlay and Audio Labs.
- Source: `Shared/Player/WordSyncedLyricsView.swift`, `Shared/Player/ImmersiveNowPlayingView.swift`
- Fix: combine each line into one element.

### P27. Album page reached from an artist page keeps a placeholder cover
- "The Emancipation of Mimi" still showed the music-note placeholder after more than 14 seconds, while the artist page had its art. Seen on one album.
- Screenshot: `album-card-menu.png` (despite its name, it shows the album page)
- Source: not located; album header in `Shared/Screens/LibraryAndPlaylistView.swift`
- Fix: fall back to the card's thumbnail when the album response has none.

### P28. Language change tells the user to "Quit and reopen"
- iOS apps are not quit by users in normal use, and iOS already offers a per-app language setting.
- Screenshot: `thai-settings.png` shows Thai settings; the message appeared right after choosing ไทย.
- Source: `Shared/Settings/SettingsPages.swift:232`
- Fix: apply the language live, or link to the system per-app language setting on touch.

## Low

- P29. Copy Title, Copy Link, Copy and Play Next give no feedback. `Shared/Components/TrackRowView.swift:498`, `Shared/Screens/PartyView.swift:73`, `search-play-next.png`.
- P30. Labels and values: search clear and recent-search remove buttons are all "Close" (`Shared/Screens/SearchView.swift:69, 296`); the filter toggle keeps its label when it shows X (`LibraryAndPlaylistView.swift:506-509`); Repeat has no value; the Party button reads "Start Party" but shows "Party"; the QR code has no element (`Shared/Components/QRCodeView.swift:6`); the token and proxy password fields have no label; Glass and seek sliders report no value.
- P31. Artist page shows "Artist" twice. `artist-mariah.png`.
- P32. Trending video thumbnails are letterboxed in square cards. `explore.png`.
- P33. Grid context menu preview title overlaps the heading below. `grid-context-menu.png`.
- P34. Truncation: the Playlists chip is clipped at the right edge; artist result subtitles read "monthl…" (`search-artists.png`); "Select a track to sta…" in the empty player; full player titles truncate early.
- P35. Full player: AirPlay and Audio Labs are missing on the Cover tab, and Close sits at a different height there than on Lyrics and Queue.
- P36. Full player Queue shows "Up Next" twice (card title and section title) and only about two and a half rows. `Shared/Player/ImmersiveNowPlayingView.swift:877`, `queue-before-swipe.png`.
- P37. Lyrics footer buttons overlap slightly. `fullplayer-lyrics.png`.
- P38. Network error text stays after switching the proxy to Off. `Shared/Settings/SettingsPages.swift`.
- P39. "Skip Silence, Coming soon" ships as a disabled control. `Shared/Player/AudioLabsSheet.swift:121`.
- P40. After relaunch the player is "Not Playing"; the queue and position are not restored. Observed on three relaunches; I do not know whether this is intended.
- P41. Possible low contrast (by eye, not measured): field placeholders, grey subtitle on the highlighted playing row (`album-playing.png`), accent icons on teal glass menus.
- P42. "Tell Me About New Versions / Check Now" asks GitHub from an iOS build. If the app goes to the App Store this is likely to be a review problem.

## Pages and buttons tested

| Area | Controls | Result |
|---|---|---|
| Home | Expand Sidebar, Explore, Search, Refresh, List/Grid, row More menu (all items listed), grid long press, Sign In card, card play, relaunch skeletons | Pass, apart from P19 |
| Sidebar | Home, Library, Liked Music, Replay, account, Settings, outside tap | Open correctly; P18, P19, P20 |
| Library | Import sheet (invalid link, Cancel, Sign In), Up Next card, sign-in empty state | P14 |
| Replay | 7/30/All segments visible, a song row tap (no action), Share sheet (preview, Done) | Pass; 7 days and All time not tapped, Copy and Share not tapped here |
| Explore | Load, album card opens album | P32 |
| Search | Field, recent search, chips All/Songs/Albums/Artists/Playlists, suggestions, Top Result Play Next, playlist result, artist result | P15, P17, P29, P34 |
| Artist | Back, edge-swipe back, Shuffle, scroll, album card long press (opens the album; no context menu) | Shuffle and back work; P3 |
| Album and playlist | Play, Filter, Sort menu, Add all to Queue | Work; P21, P24, P27 |
| Player bar and rail | Play/Pause, Repeat (three states), Queue, Lyrics, Volume, Full-Screen | P3, P12 |
| Queue | Lyrics/Queue tabs, Close, empty state, row long press, swipe, Party: Start, Copy Link, End | P2, P22; End Party works without confirmation |
| Full player | Close, swipe down, Cover/Lyrics/Queue, Like (opens sign-in, correct), More, Translate, offset +, Reload, Share Lyrics (Square/Story, styles, Copy, Share, Done) | P5, P8, P35 to P37 |
| Karaoke | Start, controls | P1, P7 |
| Sign-in | Google page loads (blank for a few seconds with no spinner), Paste Cookie tab, Cancel. No credentials entered | P4 |
| Settings, Account | Sign In button, Import row, cookie "Show" row visible | Import and Show buttons not tapped here |
| Settings, General | Language menu, switch to Thai and back, Check Now ("You have the latest version") | P28, P42 |
| Settings, Appearance | Viewed in English and Thai; native switches | Glass slider, presets and switches not changed |
| Settings, Playback | Audio Labs: EQ switch, preset menu, band drag, scroll, Done | P6, P10, P39; quality picker and crossfade not changed |
| Settings, Lyrics | Viewed | P9 |
| Settings, Privacy | Clear… shows a confirmation popover, dismissed without clearing | Pass. Two earlier taps on Clear… did nothing right after Audio Labs had been used; a fresh open worked. Not conclusive |
| Settings, Connections | ListenBrainz on and off | Token field appears; P30 |
| Settings, Network | HTTP fields, Test Connection with empty host (clear message), back to Off without Save | P15, P16, P38 |
| Appearance and text size | Simulator in light mode: app stays dark, consistent. Dynamic Type accessibility-large on Home and Settings | Pages reflow well; player bar text does not scale |
| Thai UI | Home, sidebar, General, Appearance, Lyrics | No clipping seen; "Replay" stays in English |

No Mac-only "click" wording, keyboard shortcut hints or Mac-style switches were seen on the pages visited. No crashes were seen.

## Not tested

- Anything behind sign-in (library, liked songs, brand channels, sync).
- Party Mode with a second phone.
- VoiceOver running live; accessibility findings come from the accessibility tree.
- A physical device, real audio routes, AirPlay (button seen, not tapped), lock screen controls, interruptions.
- Measured contrast ratios (no image library available).
- Player Previous/Next buttons, sleep timer, Spatial Sound, Vibrant Bass, queue Clear and AutoPlay toggle, drag to reorder, Top Result Play, artist and album Play on every page.
- Last.fm connection, Private Session switches, cookie sign-in submission.

## State left on the simulator

Playback is paused. Recent searches include "mariah carey" and the queue holds tracks from testing. Language, text size, EQ, proxy, ListenBrainz and the Home list view are back to their earlier values. A Party session was started and ended. The app was relaunched several times. No source files were edited and nothing was committed.
