# iPhone: Explore, Round 1

Reviewed 2026-12-24, signed out, system light mode (and once in dark mode). Small = 375 x 667 pt simulator,
large = 440 x 956 pt simulator. Points below are real points: the accessibility tree reports pixels on the small
device (divide by 2). Screenshots are in `audit/round-1/screenshots/iphone/explore/`.
Short paths: `HE` = `Sources/KresUI/Shared/Screens/HomeAndExploreViews.swift`, `RSV` = `Sources/KresUI/Shared/RootSplitView.swift`,
`GP` = `Sources/KresUI/Shared/Components/GesturePrimitives.swift`.

**Result: NOT PASSED.** Lowest score 3.

| # | Checklist item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 5 | Page `#0B0B0D`, second line `#8E8E93`, accent `#FB4A62`, solid chrome `#161619` with Reduce Transparency: all exact. Gutter 24 pt. |
| 2 | Layout | 3 | At the end of the page the pill covers the first 40 pt of the last row's text (002); the refresh pill sits 1 pt from the title (001). |
| 3 | Hierarchy | 5 | Title, section titles, covers, two text levels: a clear order. |
| 4 | Typography | 4 | Text styles throughout and all of it grows; cut too early at the largest size (scored under 10). |
| 5 | Consistency | 4 | Same rows, cards and gutter as Home; the loading shapes do not match the real rows (004). |
| 6 | Feedback | 3 | Play Next and Add to Queue give no visible confirmation (005). |
| 7 | States | 3 | Loading shapes jump (004); the empty state has no button, from source (007). |
| 8 | Usability | 4 | Two taps to any song or album; the way back loses the place (bug 2, not scored). |
| 9 | Accessibility | 3 | Selected icon 2.46:1 (003); invisible Explore button stays in the accessibility tree, page title is no heading (006). |
| 10 | Responsive | 3 | Both widths fit at the default text size; at the largest size names are cut after about 9 letters (008). |
| 11 | Copy | 4 | Short and plain; the first load says "Refreshing…" (009). |
| 12 | Motion and performance | 4 | Springs come from `RushMotion`, except the refresh pill's hand-written ones (010). Frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 4 | Glass only on floating controls, content solid, Reduce Transparency gives solid fills. The pill overlapping text costs a point. |

## Controls used

| Control | Result |
|---|---|
| Explore button (top right) | Opens the page, icon turns accent, `Selected` trait set. 56 x 56 pt. |
| Refresh button | Loads again, pill "Refreshing…" shown. Drawn 36 pt, finger area 44 pt. |
| Pull to refresh | "Release to refresh" appears and the page springs back. |
| Page scroll | Works; the player becomes the small pill and Explore tucks behind Search. |
| Sideways scroll of a row | Works. Cards stop anywhere, with no snapping. |
| Tap on a song card | Plays it, player takes the cover's colour. |
| Tap on an album card | Opens the album with its songs. |
| Long press on a card | Opens the menu with a preview. |
| Menu: Open (on a podcast episode) | Opens an empty playlist: bug 1. |
| Menu: Play Now | Plays. |
| Menu: Play Next | Song was next in the queue (checked with Next). No visible confirmation. |
| Menu: Add to Queue | Queue was empty, so the song started; the code does this on purpose. |
| Menu: Go to Artist | Opens the artist. |
| Menu: Song Info… | Opens the sheet. |
| Song Info: Done | Closes the sheet. |
| Menu: Copy Title | Clipboard held "title — artist". |
| Back | Returns to Explore, but at the top: bug 2. |
| Menu button (three lines) | Opens the icon capsule. |
| Tap beside the open menu | Closes it, does nothing to the page. |
| Search button | Opens Search. |
| Player: Next | Works. |
| Player: Play / Pause | Works. |

Total: 22 controls.

**Not executed**
- Error and empty states: the simulator shares the Mac's network, and that was not cut. Judged from source only.
- Unlike / Like: only shown when signed in.
- Go to Album: no song on this page offered it.
- Items inside the icon capsule, Song Info's other buttons, and the player's slider, Previous, full screen, Repeat,
  Queue, Lyrics and Volume: they belong to other screens' reviews.
- Forms: this screen has none.
- VoiceOver itself: only the accessibility tree was read.
- Reduce Motion was switched on with Reduce Transparency; end states were checked, the movement itself was not recorded.
- Pressed state: read from source (`T/RushTheme.swift:115`, scale 0.97), not captured.
- Frame rate: needs device check.

## Findings

### IPHONE-EXPLORE-001 (medium, layout): the refresh pill collides with the page title
- **Element, state:** "Refreshing…" pill while the page is at rest. Both the first load and the Refresh button.
- **Steps:** open Explore, tap Refresh. Repeat at the largest text size.
- **Now:** default size, small phone: title ends at x 121.5 pt, pill starts at 122.5 pt, a 1 pt gap, and the pill's middle
  is about 10 pt above the title's. Largest size: the pill lies over the "ore" of "Explore".
- **Should be:** no overlap at any size and at least 8 pt between them.
- **Rule:** Apple, Typography, "Supporting Dynamic Type" (no overlapping at large sizes); `theme.md` rule 9.
- **Screenshots:** `small-09-refresh-pill.png`, `small-14-largest-text-refresh.png`
- **Source:** `GP:270` (`.padding(.top, 10)` on the pill, laid over the page in a `ZStack`)
- **Fix:** for the button, show the progress inside the Refresh button instead of the pill; keep the pill for pulling, where
  the page has moved down (`small-10-pull.png` shows that this case is fine).

### IPHONE-EXPLORE-002 (medium, layout): the player pill covers the last row's text, and scrolling cannot free it
- **Element, state:** first card of "New music videos", page scrolled to its end. Small and large phone.
- **Steps:** scroll to the bottom.
- **Now (small):** pill x 12 to 64 pt, y 397 to 659 pt. The card's text starts at x 24 pt, y about 450 pt, so its first 40 pt is
  covered ("Moresson" reads "sson"). Below the row 177 pt stay empty, but the pill is 262 pt tall.
- **Should be:** at the end of the page the last row's text ends above the pill (above y 397 pt on the small phone).
- **Rule:** Apple, Layout, "Guides and safe areas"; `theme.md` rule 4.
- **Screenshots:** `small-03-end-of-page.png`, `large-03-end-of-page.png`, `small-13-largest-text-end.png`
- **Source:** `RSV:102` (room is kept for the bar's height only), `HE:61` (`.padding(.bottom, 36)`)
- **Fix:** make the bottom room of the page at least the pill's height plus its margin. The pill's place itself is the user's design.

### IPHONE-EXPLORE-003 (medium, accessibility): the selected Explore icon gets too faint while a song plays
- **Element, state:** compass icon in the top right, selected, accent taken from the cover.
- **Steps:** play the second Trending song (orange cover), then the first (blue cover).
- **Now:** `#BE4C28` on `#45312C` = 2.46:1; `#0F8DAD` on `#2A3D44` = 2.94:1. With the default accent it is 4.27:1.
- **Should be:** 3:1 or more with every cover.
- **Rule:** WCAG 1.4.11 (3:1 for icons); `theme.md` rule 3 (colour the background of a control, not its symbol).
- **Screenshots:** `small-07-playing.png`, `small-11-song2.png`
- **Source:** `RSV:397`, `Sources/KresUI/Shared/Components/FoldingMenu.swift:92`
- **Fix:** for the selected button fill the circle with the accent and draw the icon in `onAccent`, or lighten the accent until it
  reaches 3:1.

### IPHONE-EXPLORE-004 (low, states): the loading shapes are shorter than the real rows, so the page jumps
- **Element, state:** loading skeleton, first visit.
- **Steps:** start the app, open Explore, compare before and after loading.
- **Now:** first covers move from y 199.5 to 209.5 pt (10 pt), second covers from 453.5 to 487.5 pt (34 pt). Rows repeat every
  254 pt, the real ones every 278 pt.
- **Should be:** the same positions: heading 30 pt high, text block 42 pt, 26 pt between rows, each times the text scale.
- **Rule:** Apple, Loading, "Best practices" (placeholders that the content replaces).
- **Screenshots:** `small-16-loading.png`, `small-17-reduce-transparency-contrast.png`
- **Source:** `HE:139-171` against `HE:189`, `HE:393` and `HE:15`
- **Fix:** build the skeleton from `titleHeight` and `HomeCardSize`.

### IPHONE-EXPLORE-005 (low, feedback): Play Next and Add to Queue show nothing
- **Element, state:** card menu while a song is playing.
- **Steps:** play a song, long press another card, tap Play Next.
- **Now:** the menu closes and nothing on screen changes. The song was in fact queued.
- **Should be:** a short visible sign, for example a brief "Playing Next" message that VoiceOver also speaks.
- **Rule:** Apple, Feedback, "Best practices".
- **Screenshot:** `small-08-after-play-next.png`
- **Source:** `Sources/KresUI/Shared/Components/TrackRowView.swift:464-469`
- **Fix:** one shared confirmation used by both items.

### IPHONE-EXPLORE-006 (medium, accessibility): an invisible button is exposed, and the page title is not a heading
- **Element, state:** Explore button after scrolling down; title "Explore" at all times.
- **Steps:** scroll down and read the accessibility tree; scroll up and read the title.
- **Now:** the tucked-away button is not visible but is still in the tree as "Explore", Selected, 22 x 22 pt, on both phones, inside
  the Search button's frame. The title is plain `StaticText`, while the section titles are headings.
- **Should be:** no element for the hidden button; `.isHeader` on the title.
- **Rule:** Apple, VoiceOver, "Navigation"; `theme.md` rule 6 (44 pt).
- **Screenshot:** `small-03-end-of-page.png` (the button cannot be seen)
- **Source:** `RSV:404-410` (`accessibilityHidden(isTuckedAway)` is set but had no effect in the tree), `HE:17`
- **Fix:** remove the button from the view tree once it is tucked away, and check with VoiceOver. Add
  `.accessibilityAddTraits(.isHeader)` at `HE:17`.

### IPHONE-EXPLORE-007 (low, states): the empty state tells people to refresh but has no button (source only, not seen)
- **Element, state:** "No Content Loaded", when the first load fails.
- **Now:** "Check your internet connection, then refresh." with no action in it. The only button is the icon at the top.
- **Should be:** a "Try Again" button in the message, as the end of Home already has.
- **Rule:** Apple, Feedback, "Best practices"; consistency with `HE:80`.
- **Screenshot:** none, the state was not reached.
- **Source:** `HE:42-47`
- **Fix:** add an action with `Button("Try Again", action: onRefresh)`.

### IPHONE-EXPLORE-008 (medium, responsive): at the largest text size names are cut after about 9 letters
- **Element, state:** card titles, card second lines, section titles. Text size accessibility-extra-extra-extra-large.
- **Steps:** set the size, open Explore.
- **Now:** the text grows but the card stays 160 pt wide with one line: "RESENHA…", "Single • Ra…". On the small phone the section
  title becomes "New albums & si…".
- **Should be:** as much useful text as at the default size: two lines for titles, or wider cards.
- **Rule:** Apple, Typography, "Supporting Dynamic Type" (keep truncation to a minimum).
- **Screenshots:** `small-12-largest-text.png`, `small-13-largest-text-end.png`, `large-04-largest-text.png`
- **Source:** `HE:210`, `HE:454`, `HE:459`, `HE:391-394`, `Sources/KresUI/Shared/Theme/TouchDesign.swift:22`
- **Fix:** at accessibility sizes allow two lines and widen the card (for example 240 pt), and add both to `HomeCardSize` so the
  fixed row height still holds.

### IPHONE-EXPLORE-009 (low, copy): the first load says "Refreshing…"
- **Element, state:** pill during the first visit, above the loading shapes.
- **Now:** "Refreshing…" although nothing was there before, and two loading signs at once.
- **Should be:** the loading shapes alone.
- **Rule:** Apple, Loading, "Showing progress".
- **Screenshot:** `small-16-loading.png`
- **Source:** `GP:204`, `GP:241-246`, `HE:14`
- **Fix:** pass `isRefreshing: isLoading && !sections.isEmpty`.

### IPHONE-EXPLORE-010 (low, motion): the refresh pill uses its own springs
- **Element, state:** pill appearing, turning its arrow and leaving.
- **Now (source):** springs 0.24/0.78, 0.28/0.82 and 0.30/0.85, written by hand.
- **Should be:** `RushMotion.press` for the arrow (the same 0.24/0.78) and `RushMotion.ui` (0.38/0.86) for the pill.
- **Rule:** `theme.md`, Brand identity, Motion.
- **Screenshot:** `small-10-pull.png`
- **Source:** `GP:253`, `GP:281`, `GP:290`, `GP:299`
- **Fix:** replace them with the `RushMotion` functions.

## Bugs

### 1. High: a podcast episode in "New music videos" opens as an empty playlist
- **Steps:** Explore, swipe "New music videos" to "12:12 Portal | How to…" (second line "5 min 56 sec • Ananda Frequencies"),
  long press, Open. A tap runs the same call.
- **Expected:** the episode plays, or it is not shown.
- **Actual:** a page titled "Playlist", "0 songs", Play and Shuffle disabled, no message. `small-04-episode-opened.png`
- **Source:** `Sources/RushCore/InnerTube/InnerTubeParser.swift:643-646`
- **Likely cause:** every item with a `browseId` becomes a playlist, whatever its kind.

### 2. Medium: Back to Explore loses the place on the page
- **Steps:** scroll to the end of Explore, open a card, tap Back.
- **Expected:** the page and the row are where they were.
- **Actual:** the page is at the top.
- **Source:** `RSV:671-689`, `Sources/KresUI/State/AppState.swift:899-903`
- **Likely cause:** the page is built anew for each destination and no scroll position is kept.

### 3. Medium (source only, not reproduced): a failed refresh is silent
- **Steps:** with content on the page and no network, refresh.
- **Expected:** a message that it failed.
- **Actual, from the code:** the error is dropped by `try?`, the pill goes away and the old content stays.
- **Source:** `Sources/KresUI/State/AppState.swift:1061`

## What works
Exact theme colours, 14 pt between cards and a 24 pt gutter on both phones, 44 pt or larger finger areas on every visible control,
second-line contrast 6.03:1 (5.73:1 over a song's colour), and correct solid fallbacks with Reduce Transparency.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
