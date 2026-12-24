# Playlist, iPhone, Round 1

Device: iPhone 18 Pro simulator `1ABAA0ED-EB30-4DB9-94FA-4A50571D74D0`, iOS 27.3, signed out. Page: "Christmas Hits", 89 songs, opened from Home. 402 x 874 pt.

**Result: FAIL.** Lowest score 2 (type, accessibility).

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Base, cards and gutter 24 pt match. Row art radius 7, glass on a content row, Sort circle smaller than its neighbours |
| Layout | 3 | Good at default size. Header and buttons break at AX5; content runs under the top buttons when scrolled |
| Hierarchy | 4 | Cover, title, Play, list read in that order |
| Type | 2 | At AX5 "Play" becomes "…" and song titles cut after about 16 characters |
| Consistency | 3 | Two magnifying glass buttons with different jobs; three circles in the action row, one smaller |
| Feedback | 3 | Current row and sort tint are clear; Play Next, Add to Queue and Copy Title show nothing |
| Accessibility | 2 | Text at 2.44:1, 3.09:1 and 3.42:1; 32 pt Sort target; AX5 truncation; sort state not spoken |
| Motion | 4 | Filter uses `RushMotion.ui(reduceMotion:)` (source); works with Reduce Motion on. Frame rate: needs device check |
| Apple design | 3 | Native menus and sheet detents; glass in content and glass inside a glass sheet |

## Findings

Sources are under `Sources/KresUI/`. `LPV` = `Shared/Screens/LibraryAndPlaylistView.swift`, `TRV` = `Shared/Components/TrackRowView.swift`. Screenshots are in `audit/round-1/screenshots/iphone/playlist/`.

### IPHONE-PLAYLIST-001 · High · type
- **Element:** action row and count line. **Mode:** AX5 (accessibility-extra-extra-extra-large).
- **Steps:** set the largest text size, open a playlist.
- **Now:** Play reads "▶ …"; Shuffle drops its name; "89 songs • 4 hr 51 min" splits into two 2-line columns ("89 / songs", "4 hr / 51 min").
- **Should be:** "Play" in full; count and length stacked as two whole lines.
- **Rule:** `typography.md` › Supporting Dynamic Type (minimise truncation, stack at large sizes).
- **Screenshot:** `13-ax5-top.png`, `12-ax5-scrolled.png`. **Source:** `LPV:487-496`, `LPV:513-516`.
- **Fix:** at `dynamicTypeSize.isAccessibilitySize` use a VStack for the count line and put Play on its own full-width row.

### IPHONE-PLAYLIST-002 · High · type
- **Element:** track rows. **Mode:** AX5.
- **Now:** title and artist held to 1 line: "All I Want for C…", "Mariah Car… · 4:03".
- **Should be:** 2 or more lines at accessibility sizes, length on its own line.
- **Rule:** `typography.md` › Supporting Dynamic Type.
- **Screenshot:** `13-ax5-top.png`. **Source:** `TRV:102`, `TRV:126-138`.
- **Fix:** `lineLimit(isAccessibilitySize ? 3 : 1)`; stack artist and length.

### IPHONE-PLAYLIST-003 · High · accessibility
- **Element:** "Playlist" label (12 pt semibold, cover accent). **Mode:** default size, song playing.
- **Steps:** tap Play, then read the header.
- **Now:** #AD440E on #22130D = 3.09:1 (Mariah Carey cover); #AD645F on #221819 = 3.93:1 (Snowman cover, Reduce Transparency).
- **Should be:** at least 4.5:1.
- **Rule:** `theme.md` Apple rule 7.
- **Screenshot:** `06-current-row.png`, `18-current-row-reduce-transparency.png`. **Source:** `LPV:473`, `Shared/Theme/ArtworkPalette.swift:6`.
- **Fix:** lift the accent's lightness until it reaches 4.5:1 on the backdrop when used as text.

### IPHONE-PLAYLIST-004 · Medium · target size
- **Element:** Sort button.
- **Now:** 32 x 32 pt frame and circle (accessibility tree 58 x 57 px at 1.79 px/pt); neighbours are 44 pt targets with about 36 pt circles. At AX5 the others grow and Sort does not.
- **Should be:** 44 x 44 pt target, same drawn circle and scaling as Filter and Add all.
- **Rule:** `theme.md` "Finger area 44 pt on touch"; `buttons.md` › Best practices.
- **Screenshot:** `01-default.png`, `13-ax5-top.png`. **Source:** `LPV:581-588`.
- **Fix:** drop the fixed `.frame(width: 32, height: 32)`; style the Menu label with `.rushIcon` metrics.

### IPHONE-PLAYLIST-005 · Medium · contrast
- **Element:** "Filter tracks…" placeholder.
- **Now:** #55555B on #161619 = 2.44:1.
- **Should be:** `#8E8E93` (secondaryText).
- **Rule:** `theme.md` Text and Apple rule 7.
- **Screenshot:** `03-filter-empty.png`. **Source:** `LPV:337`.
- **Fix:** `TextField("", text:, prompt: Text("Filter tracks…").foregroundStyle(RushTheme.secondaryText))`.

### IPHONE-PLAYLIST-006 · Medium · contrast
- **Element:** artist and length on the current row.
- **Now:** #8E8E93 on #573220 = 3.42:1; #8E8E93 on #3F2827 = 4.17:1 with Reduce Transparency.
- **Should be:** at least 4.5:1.
- **Rule:** `theme.md` Apple rule 7.
- **Screenshot:** `06-current-row.png`, `18-current-row-reduce-transparency.png`. **Source:** `TRV:128`, `TRV:135`.
- **Fix:** white at about 0.75 opacity on the current row.

### IPHONE-PLAYLIST-007 · Medium · glass in content
- **Element:** current row highlight.
- **Now:** glass material, gradient fill and gradient rim on a list row.
- **Should be:** solid fill (accent at about 16 %), radius 10, no glass.
- **Rule:** `theme.md` "Content is solid"; `materials.md` › Liquid Glass.
- **Screenshot:** `06-current-row.png`. **Source:** `TRV:401-438`.
- **Fix:** use the Reduce Transparency branch (`TRV:386-399`) in all cases, without the stroke.

### IPHONE-PLAYLIST-008 · Medium · scroll edge
- **Element:** top round buttons over scrolled content.
- **Steps:** scroll up about 200 pt.
- **Now:** Play, Shuffle and Add all sit at full strength behind Menu, Back and Search; Back covers part of Shuffle.
- **Should be:** content faded out before it reaches the buttons.
- **Rule:** `theme.md` Apple rule 4; `scroll-views.md` › Scroll edge effects.
- **Screenshot:** `11-scrolled.png`. **Source:** `Shared/RootSplitView.swift:893-914`.
- **Fix:** extend the fade mask to the bottom of the buttons plus about 8 pt, or use the system scroll edge effect.

### IPHONE-PLAYLIST-009 · Medium · consistency
- **Element:** Filter button.
- **Now:** `magnifyingglass`, the same symbol as the global Search button on the same screen.
- **Should be:** `line.3.horizontal.decrease`.
- **Rule:** `menus.md` › Icons (represent actions consistently).
- **Screenshot:** `01-default.png`. **Source:** `LPV:558`.

### IPHONE-PLAYLIST-010 · Medium · accessibility presentation
- **Element:** Sort button and current row.
- **Now:** an active sort shows only as a tinted icon; "Sort Tracks" has no value. The current row reads like any other (no selected trait, no "Now Playing").
- **Should be:** `accessibilityValue` = sort name; current row `.isSelected` plus "Now Playing".
- **Rule:** `accessibility.md` (do not rely on colour alone).
- **Screenshot:** `06-current-row.png`. **Source:** `LPV:589`, `TRV:217`.

### IPHONE-PLAYLIST-011 · Medium · feedback
- **Element:** Play Next (menu and swipe), Add to Queue, Copy Title.
- **Now:** the menu closes or the row springs back; nothing on screen says it worked.
- **Should be:** a short confirmation, as Add all has (checkmark for 1.5 s, `LPV:595-601`).
- **Rule:** `feedback.md`.
- **Screenshot:** `07-row-menu.png`, `10-swipe-playnext.png`. **Source:** `TRV:464-469`, `TRV:501-504`.

### IPHONE-PLAYLIST-012 · Medium · contrast
- **Element:** row menu symbols, tinted with the cover accent.
- **Now:** about 2.1:1 (#AD440E on #40332E); labels are 11.35:1.
- **Should be:** white symbols, the same as the labels.
- **Rule:** `theme.md` Apple rule 3 (colour not on symbols).
- **Screenshot:** `07-row-menu.png`. **Source:** `TRV:454-503` (inherits the app tint).
- **Fix:** `.tint(.white)` on the menu.

### IPHONE-PLAYLIST-013 · High · type (Song Info sheet)
- **Element:** sheet buttons. **Mode:** AX5.
- **Now:** "Cop…" and "Go t…"; title cut to "All I Want for / Christmas Is…".
- **Should be:** full labels, buttons stacked.
- **Rule:** `typography.md` › Supporting Dynamic Type.
- **Screenshot:** `14-ax5-song-info.png`. **Source:** `Shared/Player/TrackInfoSheet.swift:38`, `:82-111`.
- **Fix:** `ViewThatFits` with a vertical stack; let the sheet scroll.

### IPHONE-PLAYLIST-014 · Medium · glass on glass (Song Info sheet)
- **Element:** sheet background.
- **Now:** a `.thick` glass panel (radius 20) drawn inside the system glass sheet. Two bottom edges show, and the panel floats mid-sheet with an empty band under the grabber.
- **Should be:** content directly on the system sheet, top aligned.
- **Rule:** `theme.md` Apple rule 1.
- **Screenshot:** `08-song-info.png`. **Source:** `TrackInfoSheet.swift:113-122`.
- **Fix:** remove `.rustGlassMaterial` on touch.

### IPHONE-PLAYLIST-015 · Low · wording
- **Now:** menu and sheet say "Copy Title" but the clipboard gets "Snowman — Sia". The sheet shows "Track ID gset79KMmt0".
- **Should be:** "Copy Title and Artist"; drop Track ID.
- **Rule:** `writing.md`.
- **Screenshot:** `08-song-info.png`. **Source:** `TRV:501-502`, `TrackInfoSheet.swift:75`, `:83-88`.

### IPHONE-PLAYLIST-016 · Low · wording
- **Now:** sort choice "Default".
- **Should be:** "Playlist Order".
- **Rule:** `menus.md` › Labels.
- **Screenshot:** `02-sort-menu.png`. **Source:** `LPV:263`.

### IPHONE-PLAYLIST-017 · Low · target size
- **Now:** filter field card is 38.5 pt high; Song Info buttons are 42 pt high.
- **Should be:** 44 pt.
- **Rule:** `theme.md` Finger area.
- **Screenshot:** `03-filter-empty.png`, `08-song-info.png`. **Source:** `LPV:355-359`, `TrackInfoSheet.swift:89`.

### IPHONE-PLAYLIST-018 · Low · layout
- **Element:** empty filter result with a long query (85 characters).
- **Now:** the whole query is set as a large bold title over several lines; the advice line falls behind the keyboard.
- **Should be:** title limited to 2 lines.
- **Rule:** my judgement.
- **Screenshot:** `04-filter-no-results.png`. **Source:** `LPV:363-366`.

### IPHONE-PLAYLIST-019 · Low · hairlines
- **Now:** rows are separated twice, by zebra cards (radius 10) and by hairlines that run along the card edges.
- **Should be:** one of the two; hairlines only.
- **Rule:** `theme.md` Hairline / Inset (my judgement on doubling).
- **Screenshot:** `01-default.png`. **Source:** `LPV:376-377`, `TRV:231-234`, `TRV:440-441`.

### IPHONE-PLAYLIST-020 · Low · corners
- **Now:** row artwork radius 7.
- **Should be:** `RushRadius` small 8, continuous (proposed token).
- **Rule:** `theme.md` Proposed tokens.
- **Screenshot:** `01-default.png`. **Source:** `TRV:75`, `:77`, `:82`.

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Back (from artist page) | Returned to the playlist |
| 2 | Play | Started song 1; with an empty filter result it also played (see Bugs) |
| 3 | Shuffle | Played a random song |
| 4 | Filter button | Field opened, keyboard up; icon became X |
| 5 | Filter field | "snow" filtered; long special characters and Thai "ยิ้ม" gave No Results |
| 6 | Clear Search | Emptied the field |
| 7 | Close filter | Field removed |
| 8 | Sort button | Menu with Default, Title, Artist, Duration |
| 9 | Sort: Default | Original order, white icon |
| 10 | Sort: Title | Sorted, icon tinted |
| 11 | Sort: Artist | Sorted, icon tinted |
| 12 | Sort: Duration | Sorted, icon tinted |
| 13 | Add all to Queue | Tapped; checkmark not captured |
| 14 | Row tap | Played that song, row highlighted |
| 15 | More Options | Menu: Play Now, Play Next, Add to Queue, Go to Artist, Song Info…, Copy Title |
| 16 | Long press on a row | Same menu |
| 17 | Play Now | Played the song |
| 18 | Play Next | Menu closed, no confirmation |
| 19 | Add to Queue | Menu closed, no confirmation |
| 20 | Go to Artist | Artist page |
| 21 | Song Info… | Sheet opened |
| 22 | Copy Title (menu) | Clipboard "Snowman — Sia" |
| 23 | Copy Title (sheet) | Same clipboard text, no confirmation |
| 24 | Done | Sheet closed |
| 25 | Swipe right on a row | Play Next action |
| 26 | Swipe left on a row | Like heart, then the sign-in sheet |
| 27 | Cancel (sign-in sheet) | Closed; nothing typed |
| 28 | Pull down at top | No visible change in the screenshot 2 s later |
| 29 | Return key in filter | Keyboard closed, filter kept |

Settings tried and restored: AX5, Increase Contrast, Reduce Motion, Reduce Transparency (app relaunched for the last two), system light mode (app stays dark, correct). Increase Contrast left secondary text at #8E8E93 (5.57:1).

## Not executed

- Signed-in state: not tested (Like, Unlike, own playlists, Liked Music).
- "Go to Album": not offered by the rows tried.
- "Go to Artist" inside Song Info; dragging the sheet to the large detent.
- Loading, load error and offline states: not reached.
- Pressed states: not captured in screenshots.
- Album page variant, full player, pill, Explore, Search and menu buttons: other screens.
- VoiceOver running for real; frame rate (needs device check).
- Other iPhone sizes: by the user's order.

## Bugs

### Play and Shuffle play the whole list when the filter matches nothing
- **Severity:** Medium.
- **Steps:** open a playlist, tap Filter, type text with no match, tap Play.
- **Expected:** Play and Shuffle disabled.
- **Actual:** song 1 of the unfiltered list plays (seen for Play; Shuffle shares the same list in source).
- **Source:** `LPV:510`. **Likely cause:** `filteredTracks.isEmpty ? detail.tracks : filteredTracks`.

### Signed out, swipe offers Like although the row menu hides it
- **Severity:** Low.
- **Steps:** signed out, swipe a row left.
- **Expected:** no Like action, as in the menu.
- **Actual:** heart appears and the sign-in sheet opens.
- **Source:** `TRV:52-58` against `TRV:490`; `State/AppState.swift:1156-1159`. **Likely cause:** the swipe action is not gated on `isSignedIn`.

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
