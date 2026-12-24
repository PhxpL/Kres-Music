# Round 1, iPhone, Album

Device: iPhone 18 Pro simulator `216BDFA8-020A-417F-9678-2951915166AF`, iOS 27.3, signed out. Build `r1.app`.
Album used: The Beatles, Abbey Road (2019 Mix), from Search. Abbey Road (Super Deluxe Edition) used for a two-line title.
Screenshots: `../../screenshots/iphone/album/`. Sizes are in points (tap-space frames ÷ 1.794).
Source paths are under `Sources/KresUI/Shared/`.

## Result: FAIL (lowest score 2)

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Base, text and accent match tokens; the current row is glass in the content layer (010) |
| Layout | 3 | Clean at the default size; filter field under 44 pt (012), pill covers rows at the end (013) |
| Hierarchy | 4 | Cover, title, Play, tracks read in that order |
| Type | 3 | Text styles scale, but one-line limits cut Play, artist and song names at the largest size (001, 002) |
| Consistency | 3 | Sort button smaller than its neighbours (006); copy says both "tracks" and "songs" (015) |
| Feedback | 3 | Queue actions and Copy Title give little or none (018) |
| Accessibility | 2 | 001, 003, 004, 006, 007, 009 |
| Motion | 4 | Springs come from `RushMotion`, honour Reduce Motion in code; frame rate `needs device check` |
| Apple design | 3 | Truncated primary button, 32 pt control, no Increase Contrast response |

Theme lines are lines of `audit/theme.md`.

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Back | Returns to Search; after Go to Album it needs two taps (BUG-C) |
| 2 | Play | Plays from track 1; with No Results it plays the whole album (BUG-A) |
| 3 | Shuffle | Starts a random track |
| 4 | Filter button (open) | Field appears with keyboard |
| 5 | Filter button (close) | Field and words cleared |
| 6 | Filter field | "sun" gives 2 rows; Thai, symbols and a 97-character string give No Results |
| 7 | Clear Search (×) | Clears the field |
| 8 | Return key | Closes the keyboard |
| 9 | Sort Tracks menu | Native menu, 4 items |
| 10 | Sort: Default | Album order |
| 11 | Sort: Title | A to Z, rows renumbered (BUG-B) |
| 12 | Sort: Artist | No visible change (one artist) |
| 13 | Sort: Duration | Shortest first, icon tinted |
| 14 | Add all to Queue | Glyph becomes a checkmark for 1.5 s; queue contents not inspected |
| 15 | Song row tap | Plays that song |
| 16 | Row More Options (…) | Menu opens |
| 17 | Row long press | Same menu |
| 18 | Menu: Play Now | Plays that song |
| 19 | Menu: Play Next | Menu closes, no visible feedback |
| 20 | Menu: Add to Queue | Menu closes, no visible feedback |
| 21 | Menu: Go to Artist | Artist page, "Loading…" first |
| 22 | Menu: Go to Album (same album) | No visible change, adds a history step (BUG-C) |
| 23 | Menu: Song Info… | Half sheet |
| 24 | Menu: Copy Title | Menu closes, no feedback |
| 25 | Sheet: Copy Title | No feedback |
| 26 | Sheet: Go to Artist | Artist page (the first attempt did not register; the retry worked) |
| 27 | Sheet: Done | Closes |
| 28 | Sheet: swipe down | Closes |
| 29 | Swipe right on row | Play Next pill (screenshot 12) |
| 30 | Swipe left on row | Sign-in sheet opens (signed out) |
| 31 | Sign-in sheet: Cancel | Closes; nothing typed |
| 32 | Scroll to end | 17 rows; pill covers two numbers (013) |

Modes used: default, AX-XXXL, Increase Contrast, system light (app stays dark), Reduce Transparency with Reduce Motion (app relaunched). All put back; appearance was `light` before and is `light` again.

Not executed:
- Signed-in state: not tested (Like / Unlike menu item, liked heart, signed-in errors).
- Sheet grabber drag to full height.
- Pull to refresh.
- Sign-in sheet's own controls (only Cancel).
- Album loading, load error and empty album states: not reached (page loaded before a screenshot could catch it).
- Round top buttons other than Back, and the player: shared chrome, not this screen.
- Other iPhone sizes: not tested.
- VoiceOver running for real: not tested. Frame rate: `needs device check`.

## Findings

### IPHONE-ALBUM-001 — High — accessibility — Play button name is cut at the largest text size
- Mode: AX-XXXL. Steps: set the size, open an album.
- Now: the accent button reads "▶ …". Should: full "Play", or the icon alone as Shuffle already does.
- Rule: `typography.md` › Supporting Dynamic Type (keep truncation to a minimum).
- Screenshot: `14-axxxl.png`. Source: `Screens/LibraryAndPlaylistView.swift:531` (`ViewThatFits` at :511-520 only drops Shuffle's name).
- Fix: add a third `ViewThatFits` choice with icon-only Play, or wrap the row onto two lines.

### IPHONE-ALBUM-002 — High — accessibility — Artist, year and song names are cut at the largest text size
- Mode: AX-XXXL.
- Now: "The Beatles • 1…", "Come Together (…", "Something (201…": one line each.
- Should: two or more lines at accessibility sizes.
- Rule: `typography.md` › Supporting Dynamic Type.
- Screenshot: `14-axxxl.png`. Source: `Screens/LibraryAndPlaylistView.swift:484`, `Components/TrackRowView.swift:102`.
- Fix: `lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)`; stack the header under the cover at these sizes.

### IPHONE-ALBUM-003 — High — accessibility — Second line of the playing row is hard to read
- State: playing row, Abbey Road accent.
- Now: `#8E8E93` on `#2B4B59` = 2.86:1. Should: at least 4.5:1.
- Rule: theme line 47 (contrast 4.5:1).
- Screenshot: `08-now-playing-row.png`. Source: `Components/TrackRowView.swift:128-136`, fill at :415-425.
- Fix: white at about 75 % for the second line of the current row.

### IPHONE-ALBUM-004 — Medium — accessibility — Filter placeholder is very dim
- State: filter open, empty.
- Now: `#55555B` on `#161619` = 2.44:1. Should: 4.5:1, `secondaryText` `#8E8E93`.
- Rule: theme lines 13 and 47.
- Screenshot: `04-filter-empty.png`. Source: `Screens/LibraryAndPlaylistView.swift:337`.
- Fix: pass `prompt: Text("Filter songs…").foregroundStyle(RushTheme.secondaryText)`.

### IPHONE-ALBUM-005 — Medium — accessibility — "Album" label in a cover accent falls below 4.5:1
- State: after playback starts, accent from the cover.
- Now: `#2989AD` on `#111E24` = 4.27:1, small semibold text (red default is 5.86:1). Should: ≥ 4.5:1.
- Rule: theme line 47.
- Screenshot: `08-now-playing-row.png`. Source: `Screens/LibraryAndPlaylistView.swift:471-473`.
- Fix: lighten the extracted accent until it reaches 4.5:1 when used as small text.

### IPHONE-ALBUM-006 — High — accessibility, consistency — Sort button is 32 pt, smaller than its neighbours
- All sizes.
- Now: tree frame 32×32 pt (58×57 tap units), drawn 32 pt; filter and queue buttons are 44 pt targets drawn 36 pt. At AX-XXXL the others grow to 65 pt and Sort stays 32 pt.
- Should: same drawn size, 44 pt target.
- Rule: theme line 22 (finger area 44 pt).
- Screenshots: `01-default.png`, `14-axxxl.png`. Source: `Screens/LibraryAndPlaylistView.swift:579-587` (the outer `frame(width: 32, height: 32)` overrides `fingerSized()`; the symbol is a fixed 12.5 pt).
- Fix: use the `.rushIcon` button style or remove the outer 32 pt frame, and use a text-style font.

### IPHONE-ALBUM-007 — Medium — accessibility — Increase Contrast changes nothing in the header or the list
- Mode: Increase Contrast on.
- Now: secondary text, hairlines, zebra and buttons look the same as without it.
- Should: stronger text, hairlines and fills.
- Rule: theme line 49.
- Screenshots: `15-increase-contrast.png` against `12-swipe-play-next.png`. Source: only `Theme/RustGlassEngine.swift:202` reads `colorSchemeContrast`.
- Fix: give the `RushTheme` text and hairline tokens higher-contrast values.

### IPHONE-ALBUM-008 — Medium — layout — The playing row shifts its text sideways
- State: current song.
- Now: a speaker icon is added beside the number; title and artist move 30 pt right and truncate earlier ("Maxwell's Silver Hammer (2…").
- Should: the icon takes the number's place, text does not move.
- Rule: judgment (stable layout).
- Screenshot: `08-now-playing-row.png`. Source: `Components/TrackRowView.swift:63-95`.
- Fix: when `!showArtwork`, draw the icon inside the 26 pt number column.

### IPHONE-ALBUM-009 — Medium — accessibility — Playing and sorted states are not given to VoiceOver
- State: song playing; sort other than Default.
- Now: the current row has no Selected trait or value; "Sort Tracks" has no value, and sorting shows only as a colour change.
- Should: `.isSelected` or "Now Playing" on the row; the chosen order as the button's value and a shape change.
- Rule: `accessibility.md` › Vision (more than colour alone).
- Screenshot: `03-sorted-duration.png`; accessibility tree. Source: `Components/TrackRowView.swift:217`, `Screens/LibraryAndPlaylistView.swift:578-589`.
- Fix: add `accessibilityAddTraits` and `accessibilityValue`.

### IPHONE-ALBUM-010 — Medium — theme — The playing row is a glass surface inside content
- State: current song, default settings.
- Now: `rustGlassMaterial(.blob)` with gradient fill and gradient rim on a list row.
- Should: a solid tinted fill, as used under Reduce Transparency.
- Rule: theme line 24; `materials.md` (Liquid Glass stays out of the content layer).
- Screenshot: `08-now-playing-row.png` against `18-rt-rm-playing.png`. Source: `Components/TrackRowView.swift:396-425`.
- Fix: keep only the solid branch.

### IPHONE-ALBUM-011 — Medium — consistency — Swipe offers Like signed out, the menu does not
- State: signed out.
- Now: swipe left offers Like and opens sign-in; the row menu has no Like item.
- Should: both offer it, or neither.
- Rule: theme line 50 (menu items match swipe actions).
- Screenshots: `09-row-menu.png`; the swipe led to the sign-in sheet. Source: `Components/TrackRowView.swift:52-59` against :490.
- Fix: show Like in the menu signed out and let it open sign-in.

### IPHONE-ALBUM-012 — Medium — layout, accessibility — Filter field is under 44 pt and its icon does not scale
- State: filter open.
- Now: the card is 39 pt high (text field 23 pt); magnifier fixed at 12 pt; the app's Search field is visibly taller.
- Should: at least 44 pt, text-style icon.
- Rule: theme line 22.
- Screenshot: `05-filter-results.png`. Source: `Screens/LibraryAndPlaylistView.swift:333-360`.
- Fix: `frame(minHeight: 44)` and `.font(.kres(13))` on the icon.

### IPHONE-ALBUM-013 — Medium — layout — The collapsed player pill covers the last rows for good
- State: scrolled to the end while playing.
- Now: the pill (about 51×262 pt, bottom left) lies over the numbers of rows 16 and 17 and the left edge of their rows; no more scrolling is possible.
- Should: the list can scroll clear of the pill. The pill itself is by design.
- Rule: `layout.md` (content not hidden by controls).
- Screenshot: `13-scrolled-end.png`. Source: `Screens/LibraryAndPlaylistView.swift:383` (`padding(.bottom, 36)`).
- Fix: bottom content margin as tall as the pill.

### IPHONE-ALBUM-014 — Low — colour — Row menu symbols are all tinted with the accent
- Now: seven tinted symbols in one menu. Should: monochrome.
- Rule: theme line 43.
- Screenshot: `09-row-menu.png`. Source: `Components/TrackRowView.swift:455-515`.
- Fix: `.tint(.white)` on the menu content.

### IPHONE-ALBUM-015 — Low — wording — "tracks" and "songs" for the same thing
- Now: "Filter tracks…", "Filter tracks in this list", "Sort Tracks", "Track ID" beside "17 songs" and "Song Info…".
- Should: "songs" everywhere: "Filter songs", "Sort Songs".
- Rule: `writing.md` (consistent terms).
- Screenshot: `04-filter-empty.png`. Source: `Screens/LibraryAndPlaylistView.swift:337, 569, 589`.

### IPHONE-ALBUM-016 — Low — wording — "Default" does not say what order it is
- Now: "Default". Should: "Album Order" on an album.
- Rule: `writing.md` (clear labels).
- Screenshot: `02-sort-menu.png`. Source: `Screens/LibraryAndPlaylistView.swift:263`.

### IPHONE-ALBUM-017 — Low — wording, layout — Song Info shows an internal ID and sits unevenly
- Now: "Track ID 45cYwDMibGo"; large empty bands above and below the content in the half sheet.
- Should: no internal ID; content starts near the grabber.
- Rule: `writing.md`; judgment.
- Screenshot: `10-song-info.png`. Source: `Player/TrackInfoSheet.swift:62, 103-114`.
- Fix: drop the row; size the detent to the content.

### IPHONE-ALBUM-018 — Medium — feedback — Queue and copy actions give little or no confirmation
- Now: Play Next, Add to Queue and Copy Title change nothing on screen; Add all shows only a checkmark glyph for 1.5 s with no announcement. Haptics: `needs device check`.
- Should: a short visible and spoken confirmation.
- Rule: `feedback.md` › Best practices.
- Screenshot: none for the menu actions (no change to show). Source: `Components/TrackRowView.swift:461-515`, `Screens/LibraryAndPlaylistView.swift:591-603`.

## Bugs

### BUG-A — High — Play and Shuffle ignore an empty filter result
- Steps: filter until "No Results", tap Play.
- Expected: disabled, or nothing. Actual: the whole album starts from track 1 (Play tried; Shuffle shares the code).
- Screenshot: `07-play-with-no-results.png`. `Screens/LibraryAndPlaylistView.swift:510`.
- Likely cause: `filteredTracks.isEmpty ? detail.tracks : filteredTracks`.

### BUG-B — Medium — Track numbers change when sorted or filtered
- Steps: sort by Duration or Title, or filter "sun".
- Expected: each song keeps its album number. Actual: rows are numbered 1, 2, 3 ("Here Comes The Sun" shows 1, it is 7).
- Screenshots: `03-sorted-duration.png`, `05-filter-results.png`. `Components/TrackRowView.swift:66`, `Screens/LibraryAndPlaylistView.swift:367-374`.
- Likely cause: the number is the index in the filtered, sorted array.

### BUG-C — Medium — Go to Album on the album you are on adds a history step
- Steps: on the album, row … › Go to Album, then Back.
- Expected: Back leaves the album. Actual: the same album stays; a second Back leaves.
- `State/AppState.swift:871`.
- Likely cause (from code): the destination from the row has another subtitle and artwork, so it is not equal to the current one and is pushed.

### BUG-D — Low — Add all to Queue ignores the filter (from reading code, not run)
- Steps: filter, then Add all to Queue.
- Expected: the shown songs, as Play does. Actual: the code queues `detail.tracks`.
- `Screens/LibraryAndPlaylistView.swift:592`.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
