# iPhone: Artist, Round 1

Build `r1.app`, signed out, 2026-12-24. Small simulator only (375 x 667 pt, 2x), iOS 27.3.
**The large simulator was not tested**: control of `97B8F0C9` was not granted (the request went unanswered), so it was shut down again.
Frames are in points (accessibility tree divided by 2). Colours are sampled from the PNG screenshots.
Paths: `S` = `Sources/KresUI/Shared/`, `A` = `Sources/KresUI/State/AppState.swift`. Screenshots: `audit/round-1/screenshots/iphone/artist/`.

**Result: FAIL.** Lowest score 2.

## Checklist
| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Card `#161619`, page `#0B0B0D`, text `#8E8E93` and accent `#FB4A62` all measured as in the theme; card corner 16, not a proposed token |
| 2 | Layout | 3 | Header card is 324 pt of a 667 pt screen; the Top Songs shelf ends in a page with one song and three empty rows |
| 3 | Hierarchy | 3 | "Artist" is said twice; Top Songs starts at y 605, under the player, when there is an About text |
| 4 | Typography | 3 | A long name is cut in the header of its own page |
| 5 | Consistency | 3 | Album and playlist use a flat header with the cover beside the text; Artist uses a card with the picture above |
| 6 | Feedback | 3 | About opens with no cue and no animation; Play Next and Add to Queue confirm nothing on the page |
| 7 | States | 2 | Refresh empties the page and shows two spinners; the error state cannot be reached (from code) |
| 8 | Usability | 3 | Back returns to the top of the page and loads it again |
| 9 | Accessibility | 2 | "Artist" label 2.41:1, playing row 3.56:1 and 2.12:1, pill icons 1.45:1; no headings |
| 10 | Responsive | 3 | Largest text: song names cut to "The Scienti…" and "Something…"; large iPhone not tested |
| 11 | Copy | 3 | "Artist" then "Artist • 487M monthly audience"; raw web addresses in About |
| 12 | Motion and performance | 4 | Press and page motion use `RushMotion`; About has none; frame rate `needs device check` |
| 13 | Liquid Glass and Apple design | 3 | Clear glass without dimming over covers; glass on the playing row, which is content |

## Controls used
| Control | Result |
|---|---|
| Artist card in Search, "Go to Artist" in a song menu, "Go to Artist" in Song Info | Each opens the page |
| Back button; swipe from the left edge | Go back; see BUG-002 |
| Play | Plays the first top song |
| Shuffle | Plays a random top song |
| About (tap to open) | Opens at once; closing it was not tapped |
| Top Songs: tap a song | Plays, row is marked |
| Top Songs: three dots, and long press | Same seven items in both |
| Menu: Play Now, Play Next, Add to Queue | Work; Play Next was seen in the queue |
| Menu: Go to Album, Song Info…, Copy Title | Work; Copy Title copied "Yellow — Coldplay" |
| Menu: Go to Artist, for this same artist | Nothing happens, BUG-004 |
| Top Songs and Albums & Singles, swipe sideways | Scroll to the end or through the row |
| Album card | Opens the album |
| Pull to refresh | Reloads, see 005 |
| Pill: Volume, Queue | Open; volume was left as found, low |
| Queue panel: Close | Opens Search instead, BUG-001 |

Sizes and modes used: default text, largest text (`accessibility-extra-extra-extra-large`; the app stops at accessibility2), Increase Contrast together with
Reduce Motion and Reduce Transparency, system light mode (the app stays dark). Names tried: short, very long, Thai song titles (marks are not clipped).

Not executed:
- Large iPhone: no access to the simulator.
- Signed-in state, with Like in the song menu: no sign-in, by the user's order.
- Offline and "Artist Unavailable": the simulator shares this Mac's network, which was not cut. Read from code only.
- Explore and Search buttons, side menu, Lyrics, Repeat, full-screen player: seen here, other screens' subject.
- VoiceOver speech: only the accessibility tree was read.
- Reduce Motion movement: the setting was on, still pictures only.
- Frame rate: `needs device check`.

## Findings

### IPHONE-ARTIST-001: "Artist" label can fall to 2.41:1
- **Severity / category:** High, accessibility. **Element:** "Artist" above the name, 12 pt.
- **State:** default text, a song with a dark cover colour playing.
- **Steps:** open Coldplay, play "A Sky Full of Stars".
- **Now:** `#0E51AD` on `#161619`, 2.41:1. With the default accent it is 5.38:1.
- **Should be:** at least 4.5:1. Use `RushTheme.secondaryText` `#8E8E93` (5.54:1).
- **Rule:** `theme.md` Apple rules 7 and 3; Apple Accessibility, contrast. **Screenshot:** `small-accent-blue.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:678`
- **Fix:** replace `appState.accent` with `RushTheme.secondaryText`.

### IPHONE-ARTIST-002: Artist name in the playing row is too faint
- **Severity / category:** High, accessibility. **Element:** second line of the playing song.
- **State:** a song of the page playing, default and largest text.
- **Steps:** tap "Viva La Vida"; then play "The Scientist" at the largest text size.
- **Now:** `#8E8E93` on `#681F25` is 3.56:1; on the gold row `#6F553B` it is 2.12:1.
- **Should be:** at least 4.5:1, for example white at 80 % on the marked row.
- **Rule:** `theme.md` Apple rule 7. **Screenshot:** `small-playing-row.png`, `small-ax5-songs.png`
- **Source:** `S/Components/TrackRowView.swift:291`, fill at `:374-438`
- **Fix:** use a lighter second line when `isCurrent`, and check it against the brightest accent.

### IPHONE-ARTIST-003: Pill icons vanish over a white cover
- **Severity / category:** High, Liquid Glass. **Element:** small player pill, no song chosen.
- **State:** scrolled down so that the pill lies over "A Rush of Blood to the Head".
- **Now:** Play, Repeat and Queue are `#F9F9F9` on `#D1D1D1`, 1.45:1.
- **Should be:** at least 3:1 for icons: regular glass, or clear glass with a 35 % dark layer.
- **Rule:** `theme.md` Apple rule 2; Apple Materials, Liquid Glass. **Screenshot:** `small-albums-pill.png`
- **Source:** `S/Player/FloatingGlassPlayerBar.swift:200-201` (`hasTrack ? .regular : .clear`)
- **Fix:** use `.regular` in both cases. With Reduce Transparency on, the pill is solid and readable.

### IPHONE-ARTIST-004: A long name is cut on the artist's own page
- **Severity / category:** Medium, typography. **Element:** name in the header.
- **State:** default text. **Steps:** open "The Presidents of The United States of America".
- **Now:** "The Presidents of The United Stat…"; the full name is nowhere else in the header.
- **Should be:** the whole name, on three or more lines if needed.
- **Rule:** Apple Typography, avoid truncation; `ios-design-guidelines` 3.2. **Screenshot:** `small-contrast-longname.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:681-683`
- **Fix:** on touch use `.lineLimit(nil)` with `.minimumScaleFactor(0.8)`.

### IPHONE-ARTIST-005: Refresh empties the page and shows two spinners
- **Severity / category:** Medium, states. **Element:** loading state after a pull.
- **Now:** the whole page goes away; "Refreshing…" and "Loading…" both spin, and "Pull to refresh" shows through "Refreshing…" while they change over.
- **Should be:** the old page stays with one sign of progress. "Loading…" only when there is nothing to show.
- **Rule:** Apple Loading and Progress indicators. **Screenshot:** `small-pull.jpg`, `small-loading.jpg`
- **Source:** `A:976` (`activeArtistData = nil`), `S/Screens/LibraryAndPlaylistView.swift:657-659`, `S/Components/GesturePrimitives.swift:239-258`
- **Fix:** keep `activeArtistData` when the same artist is loaded again; do not show the pill on a first load.

### IPHONE-ARTIST-006: Nothing says that About opens
- **Severity / category:** Medium, feedback and accessibility. **Element:** About text.
- **Now:** four lines and "…". No "More", no pressed look, and it opens with no animation. In the accessibility tree the heading and the text are two buttons, without an open or closed value.
- **Should be:** a visible "More" / "Less" of 44 pt, `RushMotion.ui`, one button with the value "Collapsed" or "Expanded".
- **Rule:** Apple Disclosure controls; `theme.md` Motion and Finger area. **Screenshot:** `small-top.png`, `small-about-open.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:730-742`
- **Fix:** replace `onTapGesture` with a `Button`, and animate the change unless Reduce Motion is on.

### IPHONE-ARTIST-007: No headings for VoiceOver
- **Severity / category:** Medium, accessibility. **Element:** name, About, Top Songs, Albums & Singles.
- **Now:** plain text in the tree (About is a button). Home's row titles are headings.
- **Should be:** the header trait on all four.
- **Rule:** Apple VoiceOver, headings. **Screenshot:** none, from the accessibility tree.
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:680, :731, :747, :776`; pattern at `S/Screens/HomeAndExploreViews.swift:211`
- **Fix:** add `.accessibilityAddTraits(.isHeader)`.

### IPHONE-ARTIST-008: "Artist" is said twice
- **Severity / category:** Low, copy. **Element:** line under the name.
- **Now:** "Artist", "Coldplay", "Artist • 487M monthly audience".
- **Should be:** "487M monthly audience" under the name.
- **Rule:** Apple Writing, be concise. **Screenshot:** `small-top.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:685-691`; the playlist page already removes its word in `headerSubtitle`
- **Fix:** use the same filter here with the word "Artist".

### IPHONE-ARTIST-009: Header is taller than, and unlike, the album and playlist header
- **Severity / category:** Medium, layout and consistency. **Element:** header card.
- **Now:** a card of 327 x 324 pt, corner 16, picture 112 pt above the text, right half empty. Album and playlist: no card, 112 pt cover beside the text, buttons at y 224. Here Play is at y 365.
- **Should be:** the shared header: 112 pt round picture beside the text, no card. If the card stays, corner 12 (`RushRadius` card, proposed).
- **Rule:** `theme.md` Proposed tokens; Apple Layout, visual hierarchy. **Screenshot:** `small-top.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:666-727`
- **Fix:** **needs the user's decision**, since layout changes come from the user's own pictures.

### IPHONE-ARTIST-010: Top Songs ends in an almost empty page
- **Severity / category:** Low, layout. **Element:** Top Songs shelf.
- **Now:** Coldplay has five songs: four in the first column, one in the second, with three empty rows (about 186 pt) under it.
- **Should be:** no column with a single song; five songs in one column.
- **Rule:** Apple Layout, use of space. **Screenshot:** `small-shelves-end.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:752-768`
- **Fix:** on a phone, show up to five songs as one plain column; use columns only above that.

### IPHONE-ARTIST-011: Names are cut to one line at the largest text
- **Severity / category:** Medium, responsive. **Element:** song rows and album cards.
- **Now:** "The Scienti…", "Something…", "Viva La Vi…", "Single • Col…". In the header "Shuffle" is drawn smaller than "Play".
- **Should be:** two lines for names at accessibility sizes, and one text size for both buttons.
- **Rule:** Apple Typography, Dynamic Type; `ios-design-guidelines` 3.2. **Screenshot:** `small-ax5-top.png`, `small-ax5-songs.png`, `small-ax5-albums.png`
- **Source:** `S/Components/TrackRowView.swift:287, :292`; `S/Screens/LibraryAndPlaylistView.swift:797, :804`; `S/Theme/RushButtonStyle.swift:51-52`
- **Fix:** `.lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)`; put the two buttons under each other when they do not fit.

### IPHONE-ARTIST-012: Raw web addresses in About
- **Severity / category:** Low, copy. **Element:** end of the opened About text.
- **Now:** "From Wikipedia (https://en.wikipedia.org/wiki/…) under Creative Commons Attribution CC-BY-SA 3.0 (http://…)" as plain text that cannot be tapped.
- **Should be:** a short credit with links on "Wikipedia" and "CC BY-SA 3.0". The credit itself must stay.
- **Rule:** Apple Writing. **Screenshot:** `small-about-open.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:734`
- **Fix:** turn the credit into an `AttributedString` with two links.

### IPHONE-ARTIST-013: Album cards repeat the artist and lose the year
- **Severity / category:** Low, copy. **Element:** second line of an album card.
- **Now:** "Album • The Presidents…": the year is cut off. The page already names the artist.
- **Should be:** "Album • 1995".
- **Rule:** Apple Writing, be concise. **Screenshot:** `small-contrast-shelves.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:800-806`
- **Fix:** leave out the part that equals this artist's name.

### IPHONE-ARTIST-014: The playing row is glass in the content layer
- **Severity / category:** Low, Liquid Glass. **Element:** playing song row.
- **Now:** gradient fill, glass material, shadow and a 0.7 pt gradient edge.
- **Should be:** a solid accent fill, corner 10, hairline 0.5 pt.
- **Rule:** `theme.md` "Content is solid" and Apple rule 1. **Screenshot:** `small-playing-row.png`
- **Source:** `S/Components/TrackRowView.swift:400-438`
- **Fix:** use the solid look of the Reduce Transparency branch (`:385-399`) for everyone. Shared with other lists.

### IPHONE-ARTIST-015: No confirmation for Play Next and Add to Queue
- **Severity / category:** Low, feedback. **Element:** song menu.
- **Now:** the menu closes and the page looks the same; the song is in the queue.
- **Should be:** a short sign, as "Add all to Queue" on the playlist page does with a tick for 1.5 s.
- **Rule:** Apple Feedback. **Screenshot:** `small-song-menu.png` (the menu)
- **Source:** `S/Components/TrackRowView.swift:464-469`
- **Fix:** a brief tick or message, read out by VoiceOver.

## Bugs

### IPHONE-ARTIST-BUG-001: Close in the queue panel opens Search (small iPhone)
- **Severity:** High
- **Steps:** scroll the artist page down, tap Queue in the pill, swipe from the left edge to go back. The player becomes large. Tap the panel's Close.
- **Expected:** the panel closes. **Actual:** Search opens and the panel stays. Close (309, 46.5, 44 x 44) lies under the Search button (307, 20, 56 x 56).
- **Screenshot:** `small-queue-close-covered.png`
- **Source:** `Sources/KresUI/State/AppFeature.swift:71-89`, `S/RootSplitView.swift:279-282`
- **Likely cause:** the panel is up to 540 pt high and does not leave out the top row when the large player takes the room below.

### IPHONE-ARTIST-BUG-002: Back loses the place and loads the page again
- **Severity:** Medium
- **Steps:** scroll to Albums & Singles, open an album, tap Back. Also: Coldplay, The Chainsmokers, Back.
- **Expected:** the same place on the page. **Actual:** the page is at the top. After a second artist it is also loaded again.
- **Source:** `A:899-903`, `A:973-979`, `S/RootSplitView.swift:728-737`
- **Likely cause:** only one artist is kept, and the page view is built anew with no saved scroll position.

### IPHONE-ARTIST-BUG-003: A failed load shows an empty artist, not an error (from code, not reproduced)
- **Severity:** Medium
- **Steps:** open an artist with no connection.
- **Expected:** "Artist Unavailable" and a way to try again. **Actual, by the code:** a header with the name only, no songs, no message.
- **Source:** `A:990-998`; the unused error view is at `S/Screens/LibraryAndPlaylistView.swift:820-827`
- **Likely cause:** `try?` replaces every error with an empty `PlaylistDetail`, so `data` is never nil after loading. The error text also gives no next step; the playlist page says "Check your connection, then pull down to try again."

### IPHONE-ARTIST-BUG-004: "Go to Artist" does nothing on that artist's page
- **Severity:** Low
- **Steps:** open PORZAX, song menu, Go to Artist.
- **Expected:** the item is not offered. **Actual:** the menu closes and nothing happens.
- **Source:** `S/Components/TrackRowView.swift:470-474`, `A:930-938`
- **Likely cause:** the menu does not know which artist page is open.

### IPHONE-ARTIST-BUG-005: Monthly audience depends on how the page was opened
- **Severity:** Low
- **Steps:** open an artist from Search, then one from a song menu.
- **Expected:** the same line for every way in. **Actual:** Coldplay from Search shows "487M monthly audience"; The Chainsmokers from Song Info shows no line, though Search gives "66.9M monthly audience".
- **Screenshot:** `small-top.png`, `small-chainsmokers.png`
- **Source:** `S/Screens/LibraryAndPlaylistView.swift:685`, `A:936`
- **Likely cause:** the number comes only from the search card; the artist page's own header is read for `subtitle` alone (`Sources/RushCore/InnerTube/InnerTubeParser.swift:158`).

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
