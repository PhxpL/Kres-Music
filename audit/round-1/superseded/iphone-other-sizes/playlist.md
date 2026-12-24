# Playlist, iPhone, Round 1

Build `r1.app`. Small: 375 x 667 pt (`0542CC61`), driven in full. Large (`97B8F0C9`): **not tested**. The Simulator tool asked for
access to it, nobody answered, and it was not captured another way. It was booted, the app was launched, and it was shut down.
Signed out, system light mode, volume turned down. Playlists: "Christmas Hits" (89 songs) and a Thai community playlist (25 songs).
Frames are in points, converted from the 2x accessibility tree. Contrast is worked out from colours sampled in the screenshots.
Screenshots: `audit/round-1/screenshots/iphone/playlist/`.
Short names: `L` = `Shared/Screens/LibraryAndPlaylistView.swift`, `T` = `Shared/Components/TrackRowView.swift`,
`G` = `Shared/Components/GesturePrimitives.swift`, `A` = `State/AppState.swift` (all under `Sources/KresUI/`).

**Result: FAIL.** Lowest score 2 (accessibility, responsive).

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | Base `#0B0B0D`, gutter 24, covers right; the playing row is glass with a gradient and shadow in the content (009) |
| Layout | 4 | Header, buttons and rows line up on the 24 pt gutter at the normal text size |
| Hierarchy | 4 | Cover, title and the one filled Play button lead; title is 22 pt class, bold |
| Typography | 4 | Text styles everywhere, nothing under 11 pt; Thai marks are not cut |
| Consistency | 3 | Sort button is 32 pt between 36 pt neighbours (005); sort menu text does not line up (010) |
| Feedback | 3 | Queue button turns into a check mark; the swipe label is covered by the cover (001) |
| States | 3 | No-results state is good; loading and refresh empty the page (008) |
| Usability | 3 | Filter, sort and row menu are easy to find; swipe and long press are drawn badly (001, 012) |
| Accessibility | 2 | 3.00:1 on the playing row (002), playing state not spoken (007), sort state by colour only (006) |
| Responsive | 2 | At the largest text the filter field is behind the keyboard (004) and the page is wider than its gutters (003) |
| Copy | 3 | "Default" sort, "Copy Title" copies more than the title (013), the song count ignores the filter (014) |
| Motion and performance | 4 | Springs come from `RushMotion`; title stops moving with Reduce Motion. Frame rate: needs device check |
| Liquid Glass and Apple design | 3 | Chrome glass is right and turns solid with Reduce Transparency; glass used on a content row (009) |

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Play | Plays the filtered list. One tap did nothing, see "Seen once". With no results it plays everything (BUG-003) |
| 2 | Shuffle | Played a random song from the list |
| 3 | Filter button (open) | Field opens with focus; also hit 20 pt above its centre, so the 44 pt area works |
| 4 | Filter field | Valid, empty, no match, special characters, Thai: all handled. `it's` fails (BUG-001) |
| 5 | Clear (x in the field) | Clears the text, field stays open |
| 6 | Close filter | Closes the field and brings the list back |
| 7 | Sort button | Opens the menu; a tap 20 pt above its centre misses (005) |
| 8 | Sort: Title | Sorted |
| 9 | Sort: Artist | Sorted |
| 10 | Sort: Duration | Sorted, shortest first |
| 11 | Add all to Queue | Check mark shows; ignores filter and sort (BUG-002) |
| 12 | Row tap | Plays the song, row is highlighted |
| 13 | Row "..." menu | Opens, 6 items |
| 14 | Song Info... | Opens the sheet |
| 15 | Done in Song Info | Closes it |
| 16 | Go to Artist | Opens the artist |
| 17 | Copy Title | Copies `Last Christmas — Wham!` (013) |
| 18 | Long press on a row | Same menu; preview badly drawn (012) |
| 19 | Swipe right (Play Next) | Works: the song came next; label covered (001) |
| 20 | Swipe left (Like) | Signed out it opens the sign-in sheet |
| 21 | Cancel in the sign-in sheet | Closes it; nothing was typed |
| 22 | Pull to refresh | Works, but empties the page (008) |
| 23 | Back button | Works; loses place, sort and filter (BUG-004) |
| 24 | Swipe from the left edge | Goes back |
| 25 | Next in the player bar | Used to prove Play Next |
| 26 | Pause in the player bar | Works |

**Not executed:** row menu items Play Now, Play Next and Add to Queue (only the swipe form of Play Next was used); sort item
Default (seen, not chosen); pressed state of the buttons (no picture caught); the buttons of Song Info other than Done.

## Findings

### IPHONE-PLAYLIST-001, High, feedback: the swipe label is hidden behind the cover
- Element: "Play Next" label behind a row. Small, normal text, song playing.
- Steps: hold a row swiped to the right past the trigger point.
- Now: the row moves about 38 pt, the label is about 104 pt wide (x 17 to 121) and the row has no background of its own, so the
  cover lies on the label and it reads "Pl t". Swiping left, the heart touches the "..." (`small-16-swipe-like.png`).
- Should be: the label is fully readable. Row filled with `baseBackground` while it moves, and icon only until the opening is wider than the label.
- Rule: Apple, Gestures, Best practices; theme.md "Content is solid".
- Screenshot: `small-15-swipe-play-next.png`. Source: `G:39-61`, `G:92-111`.
- Fix: raise `maxOffset` above the label width, or show only the icon; give `content()` a solid background while `offsetX != 0`.

### IPHONE-PLAYLIST-002, High, accessibility: grey text on the playing row is too weak
- Element: artist and length on the playing row, 15 pt regular.
- Now: `#8E8E93` on `#54402C` = 3.00:1; on `#563220` = 3.44:1. With Reduce Transparency and Increase Contrast 4.61:1.
- Should be: 4.5:1 or more with every cover.
- Rule: theme.md Apple rule 7.
- Screenshots: `small-10-playing-row.png`, `small-20-back-after-scroll.png`. Source: `T:126-138`, `T:376-383`.
- Fix: white at about 75 % for the second line when `isCurrent`, or a weaker tint; check against the lightest cover colour.

### IPHONE-PLAYLIST-003, High, responsive: header does not adapt to the largest text
- Element: header, button row, song rows. Small, `accessibility-extra-extra-extra-large`.
- Now: the cover stays beside the text, "89 songs" and "4 hr 51 min" each break over two lines around a lone dot, and the first
  song starts at y 490 of 667. The buttons run from x 24 to 356.5 (gutter ends at 351), which makes the rows 356.5 wide instead of
  351, so the right margin is 6.5 pt and the left 12. Titles are cut to "Let It Snow! L...".
- Should be: cover above the text, count and length on their own lines, button row inside 24 pt gutters, song title on two lines.
- Rule: Apple, Typography, Supporting Dynamic Type; theme.md metrics, gutter 24.
- Screenshots: `small-23-largest-text.png`, `small-25-largest-text-rows.png`. Source: `L:298-310`, `L:487-496`, `L:513-516`, `T:99-102`.
- Fix: switch the `HStack` to a `VStack` when `dynamicTypeSize.isAccessibilitySize`, let the buttons wrap, `lineLimit(2)` for titles there.

### IPHONE-PLAYLIST-004, High, responsive: the filter field is behind the keyboard at the largest text
- Element: "Filter tracks…" field. Small, largest text size.
- Steps: tap the filter button, type `snow`.
- Now: the page moves up only about 17 pt; the keyboard starts at y 407 and covers the button row, the field and all results.
- Should be: the field and at least one result above the keyboard. At the normal size one result is visible (`small-05-filter-results.png`).
- Rule: Apple, Layout, Adaptability; Typography, Supporting Dynamic Type.
- Screenshot: `small-24-largest-text-filter.png`. Source: `L:332-361`.
- Fix: scroll the field to the top of the page when it gets focus (`ScrollViewReader`).

### IPHONE-PLAYLIST-005, Medium, consistency: the sort button is smaller than its neighbours
- Now: 32 x 32 pt drawn and in the accessibility tree, beside 36 pt circles with 44 pt areas. A tap 20 pt above the centre misses, the
  same tap on the filter button works. At the largest text it is still 32 pt beside 65 pt circles.
- Should be: 36 pt drawn, 44 pt area, growing with the text.
- Rule: theme.md "Finger area 44 pt on touch"; Apple, Accessibility, Mobility.
- Screenshots: `small-01-loaded.png`, `small-23-largest-text.png`. Source: `L:577-588`.
- Fix: the outer `.frame(width: 32, height: 32)` cuts the area; use the `.rushIcon` look and size for the menu's label.

### IPHONE-PLAYLIST-006, Medium, accessibility: "sorted" is shown by icon colour only
- Now: the icon turns from white to the accent. Measured 4.33:1 with the default accent, 2.45:1 and 2.95:1 with cover accents.
  The accessibility tree says "Sort Tracks" with no value.
- Should be: a filled accent circle with `onAccent` icon when sorted, and the value "Title", "Artist" or "Duration".
- Rule: theme.md Apple rule 3 (colour the background, not symbols); Apple, Color, Inclusive color.
- Screenshots: `small-03-sorted-artist.png`, `small-09-added-to-queue.png`. Source: `L:578-589`.
- Fix: prominent surface when `sortMode != .defaultOrder`, plus `.accessibilityValue`.

### IPHONE-PLAYLIST-007, Medium, accessibility: VoiceOver is not told which song plays, and the title is no heading
- Now: the playing row reads "Last Christmas, Wham!, · 4:39", the same as before it played. "Christmas Hits" is plain text, while
  section titles on Home are headings.
- Should be: the row has the selected trait or the value "Now Playing"; the title has the header trait.
- Rule: Apple, VoiceOver, Descriptions and Navigation.
- Screenshot: `small-26-contrast-transparency-motion.png` (tree read in the same state). Source: `T:215-217`, `L:475-478`.
- Fix: `.accessibilityAddTraits(isCurrent ? .isSelected : [])` on the row, `.accessibilityAddTraits(.isHeader)` on the title.

### IPHONE-PLAYLIST-008, Medium, states: loading and refresh empty the page
- Now: opening shows only a spinner and "Loading…", although the card already had the cover and title. Pull to refresh removes the
  whole page and shows two spinners, "Refreshing…" and "Loading…"; the pill then lies over the header for a moment.
- Should be: on opening, header from the card at once and placeholder rows; on refresh, the old list stays until the new one is there.
- Rule: Apple, Loading, Best practices ("Show something as soon as possible").
- Screenshots: `small-28-loading.png`, `small-21-refresh-blank.png`, `small-22-refresh-pill-over-title.png`. Source: `L:288-290`, `A:943`.
- Fix: keep `activePlaylistDetail` when the same list is loaded again; build the header from `openedSummary` (`L:442`).

### IPHONE-PLAYLIST-009, Medium, Liquid Glass: the playing row is glass inside the content
- Now: gradient fill, glass material, gradient border 0.7 pt and a shadow, on a list row, corner 10.
- Should be: solid fill, `accent` at 0.24 as in the Reduce Transparency form, hairline 0.5 pt, no shadow, corner 10.
- Rule: theme.md "Content is solid. Glass is for controls that float above it" and "No new gradients"; Apple, Materials, Liquid Glass.
- Screenshots: `small-10-playing-row.png`, solid form in `small-26-contrast-transparency-motion.png`. Source: `T:400-438`.
- Fix: use the `reduceTransparency` branch (`T:385-399`) always, with the contrast of 002 checked.

### IPHONE-PLAYLIST-010, Low, layout: sort menu text does not line up
- Now: "Default" with its check mark starts at x 72.5, "Title", "Artist" and "Duration" at x 36.
- Should be: all four start at the same x, with the check mark in a column of its own.
- Rule: Apple, Menus, Toggled items; theme.md Apple rule 10 (standard components first).
- Screenshot: `small-02-sort-menu.png`. Source: `L:563-576`.
- Fix: a `Picker` inside the `Menu` instead of buttons with a check mark label.

### IPHONE-PLAYLIST-011, Medium, colour: accent text and placeholder are too weak
- Now: "Playlist", 13 pt semibold: `#AD440E` on `#22130D` = 3.09:1, `#B3693D` on `#221A13` = 4.08:1 (default accent 5.86:1).
  With Increase Contrast still 3.20:1. Placeholder "Filter tracks…": `#55555B` on `#161619` = 2.44:1.
- Should be: 4.5:1 for both.
- Rule: theme.md Apple rule 7.
- Screenshots: `small-20-back-after-scroll.png`, `small-26-contrast-transparency-motion.png`, `small-04-filter-open.png`. Source: `L:471-473`, `L:337`.
- Fix: lighten the cover accent until it reaches 4.5:1 when used as text, or use `secondaryText`; placeholder as `prompt:` in `secondaryText`.

### IPHONE-PLAYLIST-012, Low, visual state: the long press preview is covered by the next row
- Now: the lifted row "Last Christmas" (y 366 to 426) lies under the playing row (from y 412), which cuts its second line. Its "..." stays behind.
- Should be: the lifted row is on top, whole, on `elevatedSurface`, corner 10.
- Rule: Apple, Context menus, Best practices.
- Screenshot: `small-17-long-press.png`. Source: `T:223-228`.
- Fix: `.contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 10, style: .continuous))` and a solid preview.

### IPHONE-PLAYLIST-013, Low, copy: two menu names are not exact
- Now: "Copy Title" copies `Last Christmas — Wham!`. The first sort item is "Default", which does not say what the order is.
- Should be: "Copy Title and Artist"; "Playlist Order".
- Rule: Apple, Menus, Labels; Writing, Best practices.
- Screenshots: `small-11-track-menu.png`, `small-02-sort-menu.png`. Source: `T:501-502`, `L:263`.
- Fix: change the two strings and their translations.

### IPHONE-PLAYLIST-014, Low, feedback: the song count ignores the filter
- Now: "89 songs • 4 hr 51 min" while one song is listed.
- Should be: "1 of 89 songs" while a filter is set.
- Rule: Apple, Search fields, Best practices.
- Screenshot: `small-05-filter-results.png`. Source: `L:488`.
- Fix: pass the filtered count to `collectionMetadataBlock`.

## Bugs

### IPHONE-PLAYLIST-BUG-001, High: a typed apostrophe hides matching songs
- Steps: Christmas Hits, filter, type `it's`.
- Expected: every song with "It's", among them "Baby, It's Cold Outside", "It's Beginning to Look a Lot like Christmas" and
  "It's the Most Wonderful Time of the Year".
- Actual: one song, "Baby It’s Cold Outside". The keyboard writes `’`, most titles have `'`. `small-08-filter-apostrophe.png`.
- Source: `L:610-616`, field at `L:337`. Cause: no folding of quote marks before the comparison, and the field keeps smart punctuation.

### IPHONE-PLAYLIST-BUG-002, Medium: "Add all to Queue" ignores the filter and the sort
- Steps: sort by Title, filter `it's` (one song), nothing playing, tap Add all to Queue.
- Expected: the listed song is added, as Play does. Actual: "All I Want for Christmas Is You" by Mariah Carey starts, the first song
  of the unfiltered, unsorted playlist. `small-09-added-to-queue.png`.
- Source: `L:592`. Cause: loops over `detail.tracks`, not `activeTracks`.

### IPHONE-PLAYLIST-BUG-003, Medium: Play works on "No Results" and plays the whole playlist
- Steps: filter `เพลงรัก` (no match), tap Play. Expected: Play and Shuffle are disabled. Actual: the first song of the playlist plays.
  `small-18-play-with-no-results-thai.png`. Shuffle uses the same list and was not tapped in this state.
- Source: `L:510`. Cause: an empty filter result falls back to all tracks.

### IPHONE-PLAYLIST-BUG-004, Medium: Back loses the place, the sort and the filter
- Steps: scroll to about row 14, or set a sort and a filter; row menu, Go to Artist, Back.
- Expected: the page as it was left. Actual: top of the list, default order, no filter. `small-14-back-after.png`, `small-20-back-after-scroll.png`.
- Source: `L:270-272`, `L:424-428`, `A:943`. Likely cause: the view state is new and the detail is loaded again. Pull to refresh runs the
  same reset by the code; that was not tried with a sort set.

### IPHONE-PLAYLIST-BUG-005, Medium, from the code, not reproduced: a failed load asks the user to sign in
- Steps: signed out, open a public playlist without a connection. Expected: "Couldn't Load Playlist" and how to try again.
- Actual by the code: "Sign In for Your Library", because the text depends only on `isSignedIn`. The network was not cut to try it.
- Source: `L:394-409`. Cause: one empty state for Liked Music and for every playlist.

### Seen once, not a confirmed bug
After typing `it's`, Return and 15 presses of volume down, the first tap on Play did nothing for 3 s. Later taps worked, also after
Return. Cause unknown.

## Not tested
- Large iPhone (`97B8F0C9`): no access to the simulator, so no large size at all.
- Signed-in state: liked hearts, Like and Unlike, own playlists.
- Error state (network not cut). Frame rate: needs device check.
- Very long filter text: 79 characters were sent, but only about 23 arrived before Return was pressed.
- Playlist description: the code leaves it out on a narrow page (`L:498`); not seen with a playlist that has one.

Settings put back on the small simulator: text size large, Increase Contrast off, Reduce Motion and Reduce Transparency keys removed,
appearance light. The device volume was left turned down. Both simulators are shut down.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
