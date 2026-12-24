# iPhone, Round 1: Search (empty, typing, results, each filter, no results)

**Result: FAIL.** Lowest score 2. Signed out, build `r1.app`, 2026-12-24.

- Tested on: KresAudit small (`0542CC61`), 375 x 667 pt, iOS 27.3. Positions below are points; the raw tree is at 2x.
- **Large simulator (`97B8F0C9`) not tested.** Desktop asked for access twice (01:38 and 04:52) and nobody answered, so it was not driven or captured another way.
- Screenshots: `audit/round-1/screenshots/iphone/search-empty-typing-results-each-filter-no-results/` (43 files, all small size).
- `S` = `Sources/KresUI/Shared/Screens/SearchView.swift`. `ID` prefix below: `IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-`.
- Contrast was computed from screenshot pixels.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | Cards are `#434345` and `#505052`, not `elevatedSurface` `#161619`; corners 13, 14, 16 and 11 |
| Layout | 3 | Albums, Artists and Playlists filters leave one sideways row and an empty page |
| Hierarchy | 4 | Title, field, filters, Top Result, Songs read in a clear order |
| Typography | 4 | Text styles used and they scale; song names cut to about 20 characters |
| Consistency | 3 | Play is a rounded box here and a capsule on the playlist and artist pages |
| Feedback | 3 | Play Next confirms nothing; old results stay under a new filter |
| States | 3 | Empty, loading, recents and no results exist; no error state; the message sits under the keyboard |
| Usability | 2 | Keyboard stays over the results after a suggestion; field cannot be reached from a scrolled page |
| Accessibility | 2 | Chosen filter is not announced; no headings; placeholder 2.46:1 |
| Responsive | 3 | Largest text holds together, right gutter shrinks to about 18 pt; large iPhone not tested |
| Copy | 3 | "Refreshing…" for a search; No Results does not name the active filter |
| Motion and performance | 4 | Uses `RushMotion` and press styles; frame rate `needs device check` |
| Liquid Glass and Apple design | 2 | Glass on result, suggestion and recent cards, which are content |

## Controls used

| Control | Result |
|---|---|
| Search button, top right | Opens Search, keyboard stays closed (intended, S:178) |
| Search button again, page scrolled | Nothing happens, see finding 004 |
| Search field, tap in box | Focuses |
| Typing: English | Live results and up to 4 suggestions |
| Typing: Thai | Works, marks not clipped |
| Typing: special characters and nonsense, Playlists filter | No Results |
| Same text, All filter | Unrelated results from YouTube Music; service data |
| Typing: 138 characters | Works, field cuts with "…", recent row wraps to 5 lines |
| Clear button (x) in field | Clears, returns to recents |
| Filters All, Songs, Albums, Artists, Playlists | Each reloads and shows its own section |
| Suggestion row | Searches, keyboard stays up, see bug 2 |
| Suggestion arrow "Fill search field" | Fills the field, new suggestions come |
| Keyboard Search key | Searches, keyboard closes |
| Recent search row | Searches |
| Top Result: Play | Tapped only while that same song was already playing: no visible change |
| Top Result: Play Next | Empty queue: starts playing. While playing: no visible change |
| Top Result cover and title | Not a control, nothing happens |
| Song row | Plays, row is marked as current |
| Song "More Options" menu | Opened: Play Now, Play Next, Add to Queue, Go to Artist, Song Info…, Copy Title. Closed by tapping outside |
| Playlist card | Opens the playlist |
| Artist card | Opens the wrong artist near its right edge, see bug 1 |
| Back from playlist | Returns with results, scroll position lost, see bug 3 |
| Pull to refresh | Works, shows "Refreshing…" |
| Player pill: pause | Pauses |

**Not executed:** Recent Searches "Clear" and "Remove" (brief: never clear or delete); items inside the song menu (opened only);
album card (same code as the playlist card); sideways swipe of the filter row and of the shelves.
**Not tested:** large iPhone; signed-in state; offline or server error (would cut the network of the whole Mac);
VoiceOver itself (accessibility tree only); frame rate (`needs device check`).

Modes run on small: largest text, Increase Contrast, Reduce Transparency and Reduce Motion (together), system light mode (the default here; the app stays dark).
Reduce Transparency visibly worked: solid `#161619` field and `#2B2B2C` card. Reduce Motion was switched on, but its effect was not observed separately. All settings were put back.

## Findings

### 001 — High — Accessibility — chosen filter is not announced
- Element and mode: filter chips, all sizes and states.
- Steps: open Search, choose Albums, read the accessibility tree.
- Now: every chip is `Button "Albums"` with no Selected trait. The choice is shown by fill and weight only.
- Should be: `.accessibilityAddTraits(selected ? .isSelected : [])`, as the top buttons already do (`RootSplitView.swift`, corner buttons).
- Rule: WCAG 4.1.2; Apple accessibility.md.
- Screenshot: `small-12-filter-albums.png`. Source: S:100-138.
- Fix: add the trait to the chip button.

### 002 — High — Accessibility — placeholder is too faint
- Element and mode: empty search field, normal and with a song colour.
- Now: `#5E5E62` on `#222224` = 2.46:1. With an orange cover `#7F7068` on `#503B2C` = 2.21:1.
- Should be: at least 4.5:1 for 17 pt text. `#8E8E93` gives about 4.9:1 on `#222224`; over a song colour a lighter value is needed.
- Rule: theme.md Apple rule 7.
- Screenshots: `small-01-empty.png`, `small-33-recents-long.png`. Source: S:51-60.
- Fix: pass a `prompt:` Text with an explicit colour, white at about 0.65.

### 003 — High — Liquid Glass — glass on content cards
- Element and mode: Top Result card, suggestion list, recent searches list; nothing playing.
- Now: `.blob` glass with gradient rims. Card is `#505052`, lists are `#434345`, far brighter than any other card. The Top Result card also casts a shadow.
- Should be: solid `elevatedSurface` `#161619` with a 0.5 pt `hairline`, no glass, no gradient, no shadow.
- Rule: theme.md "Content is solid. Glass is for controls that float above it", "No new gradients"; Apple rule 1.
- Screenshots: `small-04-results.png`, `small-02-typing-suggestions.png`, `small-17-recents.png`. Compare the solid version in `small-40-reduce-transparency-motion.png`.
- Source: S:186-249, used at S:282, S:340, S:448.
- Fix: replace `searchGlassSurface` with the solid surface; keep a light song tint only as a flat fill if wanted.

### 004 — High — Usability — no quick way back to the field
- Element and mode: Search button top right, page scrolled down.
- Steps: search "daft punk get lucky", scroll to Playlists, tap the Search button.
- Now: nothing changes; the tree is identical before and after. The field and filters scroll away with the page, so changing the search means scrolling through about 15 songs and three shelves.
- Should be: tapping Search while on Search scrolls to the top and focuses the field.
- Rule: Apple search-fields.md, "Search as an inline field": consider pinning it to the top toolbar when scrolling.
- Screenshot: `small-06-results-end.png`. Source: S:180-182 (`searchFocusRequest` is ignored on touch).
- Fix: on touch, answer `searchFocusRequest` when the page was already Search by scrolling to the top and focusing.

### 005 — Medium — Layout — one filter gives one sideways row
- Element and mode: Albums, Artists and Playlists filters.
- Now: all results sit in one horizontal shelf about 210 pt high; the rest of the page is empty and about 2 cards show at once.
- Should be: a vertical grid (2 columns at 375 pt) or rows when a single type is chosen; the shelf stays for All.
- Rule: Apple search-fields.md, "Simplify search results": minimise the need to scroll to find an item.
- Screenshots: `small-42-filter-artists-scrolled.png`, `small-12-filter-albums.png`, `small-16-filter-playlists.png`. Source: S:416-426.
- Fix: use a `LazyVGrid` when `searchFilter != .all`. This is a layout change, so check it against the user's pictures first.

### 006 — Medium — Accessibility — playing row, artist name too faint
- Element and mode: current song row in results, song colour on.
- Now: `#8E8E93` on `#31485C` = 2.91:1, and on `#573D28` = 3.06:1. Text is 15 pt regular.
- Should be: at least 4.5:1, for example white at 0.72 on the current row.
- Rule: theme.md Apple rule 7.
- Screenshots: `small-29-playing-row.png`, `small-30-row-tapped.png`. Source: `Sources/KresUI/Shared/Components/TrackRowView.swift`, subtitle texts using `RushTheme.secondaryText`.
- Fix: choose the subtitle colour by `isCurrent`. Shared component, so it helps other pages too.

### 007 — Medium — States — messages hide under the keyboard
- Element and mode: loading and no results while typing, small iPhone.
- Now: the block is at least 220 pt high and centred, so only the magnifier shows. "No Results" and its advice, and most of "Searching YouTube Music…", are behind the keyboard.
- Should be: the title and advice visible above the keyboard, which starts at y 407 pt.
- Rule: Apple feedback.md; the keyboard is deliberately allowed to cover the page (`RootSplitView.swift:133`).
- Screenshots: `small-18-gibberish-early.png`, `small-19-gibberish-typed.png`. Source: S:160-169.
- Fix: while the field is focused, use a compact, top-aligned message with no large icon.

### 008 — Medium — Accessibility — no headings
- Element: "Search", "Top Result", "Songs", "Artists", "Albums", "Playlists", "Recent Searches".
- Now: plain `StaticText`. Home's shelf titles carry the Header trait.
- Should be: `.accessibilityAddTraits(.isHeader)` on each.
- Rule: WCAG 1.3.1.
- Screenshot: `small-04-results.png` (tree read in the same state). Source: S:40, S:263, S:396, S:431, S:514, S:564.
- Fix: add the trait.

### 009 — Medium — Feedback — Play Next confirms nothing
- Element and mode: Top Result "Play Next", a song already playing.
- Steps: play a song, tap Play Next.
- Now: a screenshot right after the tap shows no message or changed label.
- Should be: a brief confirmation, for example the label turning into "Added" with a checkmark for about 1.5 s, and a VoiceOver announcement.
- Rule: Apple feedback.md.
- Screenshot: `small-28-play-next-while-playing.png`. Source: S:490-503.
- Fix: local "added" state on the button. Haptics cannot be felt on a simulator: `needs device check`.

### 010 — Medium — Feedback and copy — changing filter shows old results as "Refreshing…"
- Element and mode: any filter change with results on screen.
- Now: the Albums chip is chosen while the "Songs" list stays below at full strength, and a "Refreshing…" pill floats beside the page title.
- Should be: old results dimmed or replaced by placeholders at once, and the word "Searching…".
- Rule: Apple loading.md; ux-copy "same terms for the same things" (the page's own spinner says "Searching YouTube Music…").
- Screenshot: `small-11-filter-albums-early.png`. Source: S:28-31, S:100-106; pill text in `Sources/KresUI/Shared/Components/GesturePrimitives.swift`.
- Fix: dim results while `isSearching`, and let the scroll view take its pill text as a parameter.

### 011 — Medium — Consistency — Play and Play Next are not capsules
- Element: the two Top Result buttons.
- Now: rounded box, radius 11, drawn 35 pt high. Play on the playlist and artist pages opened from here is a capsule.
- Should be: capsule, `RushButtonStyle` `.rushProminent` and `.rush`.
- Rule: theme.md "Buttons: capsule, circle for icons".
- Screenshots: `small-04-results.png` against `small-07-playlist-opened.png`. Source: S:476-503.
- Fix: use the shared button style.

### 012 — Low — Layout — chosen Playlists chip stays cut off
- Element and mode: Playlists filter, 375 pt wide.
- Now: chip runs from 312 to 391 pt, past the 375 pt edge, and does not move into view when chosen.
- Should be: the chosen chip scrolls fully into view.
- Rule: ios-design-guidelines 1.4 (support all iPhone widths).
- Screenshot: `small-16-filter-playlists.png`. Source: S:95-145.
- Fix: `ScrollViewReader`, `scrollTo(filter)` on change.

### 013 — Low — Copy — No Results ignores the filter
- Element and mode: no results with Playlists chosen.
- Now: "Try a different song, artist, or album title." The active filter is not mentioned, although All did return results for the same text.
- Should be: "No playlists for “…”" with a "Search All" button when a filter is on.
- Rule: ux-copy empty state: what, why, how to go on.
- Screenshots: `small-21-gibberish-submitted.png`, `small-22-gibberish-all.png`. Source: S:164-168.
- Fix: choose title and action by `searchFilter`.

### 014 — Low — Theme — corner values off the scale
- Element: field 13, suggestion and recent lists 14, Top Result card 16, its buttons 11, its cover 10 inside 14 pt padding.
- Should be: field and lists `RushRadius` card 12, Top Result card panel 20 or card 12 with a cover radius to match, all `.continuous`.
- Rule: theme.md "Proposed tokens"; Apple rule 5.
- Screenshot: `small-04-results.png`. Source: S:45, S:282, S:340, S:448, S:455, S:478, S:492.
- Fix: replace the numbers with tokens once they exist.

### 015 — Low — Accessibility — suggestion rows are 42.5 pt apart
- Element: suggestion rows and their "Fill search field" arrows.
- Now: rows repeat every 42.5 pt while each target is 44 pt, so neighbours overlap by 1.5 pt. All arrows share one label with no value; the recent rows' "Remove" does carry the query.
- Should be: 44 pt rows, and `.accessibilityValue(suggestion)` on the arrow.
- Rule: theme.md "Finger area 44 pt"; WCAG 4.1.2.
- Screenshot: `small-02-typing-suggestions.png`. Source: S:364-378.
- Fix: vertical padding 9, add the value.

### 016 — Low — Responsive — largest text
- Element and mode: Top Result card and field icons at the largest text size.
- Now: the card's right edge reaches about 357 pt, leaving about 18 pt instead of 24. The magnifier, clear and history icons stay 12 to 14 pt beside much larger text.
- Should be: the 24 pt gutter kept, icons scaled with the text.
- Rule: theme.md "Metrics: gutter 24"; ios-design-guidelines 3.2.
- Screenshots: `small-34-axl-results.png`, `small-36-axl-recents.png`. Source: S:504 (`.fixedSize()`), S:48, S:72, S:297.
- Fix: stack the two buttons when they do not fit, use `.kres` fonts for the icons.

### 017 — Low — Layout — long recent search takes five lines
- Element: a 138-character entry under Recent Searches.
- Now: one row 124 pt high pushes the others behind the player.
- Should be: one line, cut at the end (two at accessibility sizes).
- Rule: Apple lists-and-tables.md, keep row text short.
- Screenshot: `small-33-recents-long.png`. Source: S:299-301.
- Fix: `.lineLimit(1)`; do the same for suggestions at S:355.

## Bugs

### 1 — High — tapping an artist can open the neighbour
- Steps: search "coldplay", choose Artists, tap the right part of Coldplay's round picture (x 142, y 350 pt; the circle spans 24 to 160 pt).
- Expected: Coldplay opens.
- Actual: The Chainsmokers opens. In the tree the Coldplay button spans -7 to 191 pt and The Chainsmokers 123 to 365 pt, so they overlap by 68 pt.
- Source: S:523-548 (artist button, no `contentShape`); `Sources/KresUI/Shared/Components/ArtworkImage.swift:58`, `:98`.
- Likely cause: a wide photo is `scaledToFill` and only clipped for drawing, so its touch area still overflows. The album and playlist cards set `.contentShape(Rectangle())` and their frames do not overlap.
- Screenshots: `small-42-filter-artists-scrolled.png`, `small-43-artist-card-edge-tap.png`.

### 2 — High — keyboard stays over the results after choosing a suggestion
- Steps: type "ยิ้มอันตราย", tap the suggestion "ยิ้มอันตราย porzax".
- Expected: results appear and the keyboard closes, as it does with the Search key.
- Actual: the keyboard stays and covers everything below the Top Result title, including Play and Play Next. A tap where Play Next should be hit the keyboard's word bar and changed the search to "ยิ้มอันตราย pork".
- Source: S:348-349; focus is never set to false.
- Likely cause: `performImmediateSearch` does not touch `searchFieldFocused`. Set it to false in the suggestion action.
- Screenshot: `small-24-thai-results.png`.

### 3 — Medium — scroll position is lost after Back
- Steps: search, scroll to Playlists, open a playlist, tap Back.
- Expected: the same place in the results.
- Actual: the page is at the top. The query and results are kept.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:690-691` creates `SearchView()` for the destination.
- Likely cause: the view and its scroll position are rebuilt on each visit.
- Screenshots: `small-06-results-end.png`, `small-08-after-back.png`.

### 4 — Medium — autocorrect rewrites artist names
- Steps: type a name such as "porzax" or "zxqjvwkkqpz9917".
- Expected: a music search leaves names alone.
- Actual: the word bar offers "pork" and "porch" for "porzax", and unknown words get a red underline that stays after the search.
- Source: S:51-65, no `.autocorrectionDisabled()`.
- Likely cause: missing modifier. `TouchDesign.swift` already has a helper that turns off capitals and corrections for typed fields.
- Screenshots: `small-24-thai-results.png`, `small-21-gibberish-submitted.png`.

### 5 — Medium — a failed search says "No Results" (read in code, not run)
- Steps: search with no network.
- Expected: an error with a way to try again.
- Actual by reading: every error becomes an empty `SearchResults()`, so the page shows "No Results. Try a different song…".
- Source: `Sources/KresUI/State/AppState.swift:1217`, `:1242`.
- Likely cause: `try?` drops the error. `RemotePage.swift:52` already has "The search did not work. Try again.".

### 6 — Low — "Top Result" is always a song
- Steps: search "coldplay" with All.
- Expected: the best match, here probably the artist.
- Actual: the song "Yellow". The view always takes the first track, whatever the service put on top; what the service returned was not inspected.
- Source: S:389-392; `Sources/RushCore/InnerTube/InnerTubeParser.swift:327-330` keeps the top card only when it is a video or song.
- Screenshot: `small-41-artist-query.png`.

### 7 — Low — striped rows never appear in search results
- Expected: `showZebra: true` gives every second row a 3 % stripe, as on the playlist page.
- Actual: no stripes.
- Source: S:406-407 passes `index: nil`; `TrackRowView.swift:208` needs an index. Either pass `idx` or drop the flag.
- Screenshots: `small-05-results-scrolled.png` against `small-07-playlist-opened.png`.

### 8 — Low — podcast episodes listed under "Songs"
- Steps: search "daft punk get lucky" with All, scroll to the end of Songs.
- Expected: only songs, or a separate Episodes section.
- Actual: three rows whose subtitle is "Episode".
- Source: S:394-413; tracks are not separated by kind.
- Seen live on the small simulator; `small-05-results-scrolled.png` stops above these rows, so there is no saved picture.

**To check with VoiceOver:** after scrolling, the tucked-away Explore button is still in the accessibility tree (324, 37, 22 x 22 pt),
although `RootSplitView.swift:409` hides it. Shell element, so not counted here.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
