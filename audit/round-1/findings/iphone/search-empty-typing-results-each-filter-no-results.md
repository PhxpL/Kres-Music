# iPhone, Round 1: Search (empty, typing, results, each filter, no results)

Device: iPhone 18 Pro simulator `1ABAA0ED-EB30-4DB9-94FA-4A50571D74D0`, iOS 27.3, build `r1.app`, signed out, 2026-12-24.
Screenshots: `audit/round-1/screenshots/iphone/search-empty-typing-results-each-filter-no-results/`.
Sizes: points (402 pt wide screen). Source paths are under `Sources/KresUI/` unless stated.

**Verdict: FAIL.** Lowest score 2.

Network note: for part of the session YouTube answered searches with HTTP 403 (simulator log and a matching `curl` from the host, "automated queries" page), while suggestions still loaded. Results came back at about 10:10.

## Scores

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Top Result buttons are 11 pt rounded rectangles, theme says capsule; content cards are glass |
| 2 | Layout | 3 | Pill permanently covers the first card's title at the end of the page (17) |
| 3 | Hierarchy | 3 | Four suggestions push results below them while typing; Top Result repeats as song 1 |
| 4 | Typography | 4 | Text styles scale up to AX5; icons stay small (11, 12, 14 pt fixed) |
| 5 | Consistency | 3 | Radii 10, 11, 13, 14, 16 on one screen |
| 6 | Feedback | 2 | Play Next gives no visible response; request failure looks like an empty result |
| 7 | States | 2 | No error state; loading, empty and no-results states exist |
| 8 | Usability | 3 | Single-type filters show one sideways row and leave most of the page empty |
| 9 | Accessibility | 2 | Selected filter not exposed to VoiceOver; contrast 2.3 to 3.8:1 in places |
| 10 | Responsive | 3 | AX5 reflows, but the pill covers the No Results text (14) |
| 11 | Copy | 3 | No Results text blames the query after a failed request; menu button says "Expand Sidebar" |
| 12 | Motion and performance | 4 | Filter change uses `RushMotion.ui`; frame rate needs device check |
| 13 | Liquid Glass and Apple design | 2 | Glass on suggestion, recent and Top Result cards (content layer) |

## Controls used

| Control | Result |
|---|---|
| Round Search button (header) | Opens Search |
| Search field | Focuses, keyboard with Search key; typed short, long, Thai, emoji and symbol text |
| Keyboard Search key | Submits, closes keyboard, adds to recents |
| Clear Search (x in field) | Clears, shows recents |
| Filter All / Songs / Albums / Artists / Playlists | Each selects and reloads |
| Suggestion row | Runs the search, hides suggestions |
| Suggestion fill arrow | Puts the text in the field |
| Recent search row | Runs the search |
| Top Result Play | Plays the song |
| Top Result Play Next | No visible change |
| Song row | Plays, row highlighted |
| Player pause | Pauses |
| Row "More Options" menu | Play Now, Play Next, Add to Queue, Go to Artist, Song Info…, Copy Title |
| Song Info…, then Done | Sheet opens and closes |
| Artist card | Opens artist page |
| Album card | Opens album |
| Playlist card | Opens playlist |
| Back | Returns to Search, scrolled to top (bug B2) |
| Scroll and drag | Scrolls, drag closes keyboard; pill replaces the player bar |

Modes: default size, AX5, Increase Contrast, system light (app stays dark), Reduce Transparency with Reduce Motion (set by `defaults`, app relaunched; static screens only).

## Not executed

- Recent "Clear" and per-row "Remove": they delete with no confirm step, so they are the last step (safety rule).
- Menu items Play Now, Play Next, Add to Queue, Go to Artist, Copy Title; long-press context menu; row swipe actions (Play Next, Like).
- Pull to refresh with results on screen (one swipe during loading showed nothing to judge).
- Submitting an empty field.
- Reduce Motion animation comparison; frame rate (needs device check).
- Other screen sizes (by the user's order). Not tested: signed-in state.

## Housekeeping

- Settings restored: text size `large`, Increase Contrast off, appearance `light` (as found), Reduce Motion false, the added transparency key deleted.
- Simulator volume was stepped down 16 times and not raised again. The test searches remain in the app's recents.
- Simulator shut down. The final panel `detach` call, sent with this udid, answered "Detached `KresAudit iphone-b`". Only the live panel is closed by that call; nothing else was sent to that device.

## Findings

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-001
- **Severity:** Major. **Category:** states.
- **Element:** results area after a failed request. **State:** HTTP 403.
- **Steps:** search "daft punk" while the service refuses the request.
- **Now:** "No Results. Try a different song, artist, or album title." No retry.
- **Should be:** an error state that says the search failed, with "Try Again" (as Home does, `HomeAndExploreViews.swift:80`).
- **Rule:** `design:ux-copy` error messages: what happened, why, how to fix.
- **Screenshot:** `06-daft-punk-songs.png`. **Source:** `Screens/SearchView.swift:163-169`; `State/AppState.swift:1217`, `:1242`.
- **Fix:** keep the thrown error in state and show a separate `ContentUnavailableView` with a retry button. The wrong behaviour is also bug B1.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-002
- **Severity:** Major. **Category:** layout.
- **Element:** bottom of the page under the small player pill. **State:** scrolled, default size and AX5.
- **Steps:** search, All, scroll to the end. Or AX5, scroll on No Results.
- **Now:** bottom padding 36 pt; the pill spans about 13 to 64 pt across and 262 pt up, and covers the first playlist's title and subtitle with no way to scroll them clear. At AX5 it covers the start of the No Results description.
- **Should be:** all content can be scrolled clear of the pill (extra bottom inset at least the pill's height, or the collapsed pill does not overlap text). The pill itself is the user's design.
- **Rule:** `layout.md`, safe areas and content not hidden by controls; `ios-design-guidelines` 1.2.
- **Screenshot:** `17-bottom-pill-overlap.png`, `14-ax5-scrolled-pill.png`. **Source:** `Screens/SearchView.swift:175`.
- **Fix:** derive the bottom padding from the pill's height when the pill is showing.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-003
- **Severity:** Major. **Category:** accessibility.
- **Element:** filter chips.
- **Now:** the accessibility tree shows no Selected trait on any chip; selection is visual only.
- **Should be:** `.accessibilityAddTraits(selected ? .isSelected : [])`, as the header buttons do (`RootSplitView.swift:403`).
- **Rule:** WCAG 4.1.2; `accessibility.md`, VoiceOver.
- **Screenshot:** `20-songs.png`. **Source:** `Screens/SearchView.swift:100-138`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-004
- **Severity:** Major. **Category:** Liquid Glass.
- **Element:** suggestions card, recent searches card, Top Result card.
- **Now:** `rustGlassMaterial(.blob)` in the content layer; reads as a light grey slab (`#505052` on the Top Result) on a `#0B0B0D` page, much brighter than the song list under it.
- **Should be:** solid `elevatedSurface #161619` with a 0.5 pt white 12 % hairline.
- **Rule:** `theme.md` "Content is solid. Glass is for controls that float above it"; `materials.md`.
- **Screenshot:** `16-all-results.png`, `02-typing-suggestions.png`, `07-recents.png`. **Source:** `Screens/SearchView.swift:186-249`, `:282`, `:340`, `:448`.
- **Fix:** replace `searchGlassSurface` with the solid card surface (the Reduce Transparency screen `27` already reads well).

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-005
- **Severity:** Major. **Category:** colour contrast.
- **Element / state:** text and selected marks, measured from screenshots.
- **Now:** placeholder `#5E5E62` on `#222224` 2.46:1 (2.44:1 with Reduce Transparency); Play label white on `#E84B60` 3.75:1 (12 pt); selected chip white on `#9E8858` 3.43:1 (song colour, Increase Contrast on); selected Search button glyph `#5F6EAD` on `#363B41` 2.32:1 (song colour).
- **Should be:** 4.5:1 for text up to 17 pt, 3:1 for selected-state glyphs.
- **Rule:** `theme.md` Apple rule 7; `theme.md` "Text on accent: white or black, whichever reads better"; `accessibility.md`.
- **Screenshot:** `01-empty.png`, `16-all-results.png`, `25-increase-contrast.png`, `23-playing-songcolor.png`.
- **Source:** `Screens/SearchView.swift:52`, `:118-119`, `:477-485`; header button `RootSplitView.swift`.
- **Fix:** prompt colour `#8E8E93`; use the theme's on-accent colour for labels on accent; lift dark cover accents before using them as a glyph colour.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-006
- **Severity:** Medium. **Category:** feedback.
- **Element:** Top Result "Play Next".
- **Now:** nothing on screen changes (tree identical over 7 reads, 3.2 s).
- **Should be:** brief confirmation ("Playing Next" or a symbol change) plus haptic.
- **Rule:** `feedback.md`; `ios-design-guidelines` 8.7.
- **Screenshot:** `24-all-songcolor.png`. **Source:** `Screens/SearchView.swift:490-502`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-007
- **Severity:** Medium. **Category:** usability, hierarchy.
- **Element:** suggestions while results are showing.
- **Now:** after the 220 ms live search the four suggestions (about 170 pt) stay above the results until the query is submitted; with the keyboard up only suggestions are visible, and they can sit above "No Results".
- **Should be:** suggestions only while the field is focused; results once focus leaves (drag or submit).
- **Rule:** `search-fields.md`, "Simplify search results".
- **Screenshot:** `15-playlists-results-suggestions.png`. **Source:** `Screens/SearchView.swift:156-158`; `State/AppState.swift:1215`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-008
- **Severity:** Medium. **Category:** layout, usability.
- **Element:** Albums, Artists and Playlists filters.
- **Now:** one horizontal shelf of 156 pt or 136 pt cards, about two visible, the lower half of the page empty.
- **Should be:** a vertical two-column grid or list when one type is selected; shelves only under All.
- **Rule:** `search-fields.md`, "minimize the need for someone to scroll"; `collections.md`.
- **Screenshot:** `21-albums.png`, `22-artists.png`. **Source:** `Screens/SearchView.swift:416-426`, `:508-606`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-009
- **Severity:** Minor. **Category:** theme consistency.
- **Element:** corners and Top Result buttons.
- **Now:** field 13 pt, recent and suggestion cards 14 pt, Top Result card 16 pt, artwork 10 pt, Play and Play Next 11 pt rounded rectangles.
- **Should be:** `RushRadius` card 12, small/row 8 or 10, all continuous; buttons capsule.
- **Rule:** `theme.md` "Buttons: capsule" and "Proposed tokens".
- **Screenshot:** `16-all-results.png`. **Source:** `Screens/SearchView.swift:45`, `:282`, `:340`, `:448`, `:478`, `:492`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-010
- **Severity:** Minor. **Category:** typography, accessibility.
- **Element:** field magnifier and clear icon, recent clock and x, suggestion magnifier and arrow.
- **Now:** fixed `.system(size:)` 11, 12 and 14 pt; unchanged at AX5 beside text several times larger.
- **Should be:** text-style sizes (`.kres`) so symbols scale with their labels.
- **Rule:** `typography.md`, Dynamic Type; `ios-design-guidelines` 7.10.
- **Screenshot:** `11-ax5-recents.png`, `12-ax5-typing.png`. **Source:** `Screens/SearchView.swift:48`, `:72`, `:297`, `:312`, `:353`, `:368`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-011
- **Severity:** Minor. **Category:** layout.
- **Element:** recent search rows with a long query.
- **Now:** no line limit; a 110-character query is 4 lines (about 100 pt) at default size and fills over half the screen at AX5.
- **Should be:** `.lineLimit(2)` with tail truncation.
- **Rule:** `lists-and-tables.md`, keep row text succinct.
- **Screenshot:** `10-recents-long.png`, `11-ax5-recents.png`. **Source:** `Screens/SearchView.swift:299-301`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-012
- **Severity:** Minor. **Category:** hierarchy.
- **Element:** Top Result and Songs under All.
- **Now:** the Top Result song is also the first row of Songs, about 120 pt below.
- **Should be:** leave the Top Result track out of the list.
- **Rule:** `search-fields.md`, "Simplify search results".
- **Screenshot:** `16-all-results.png`. **Source:** `Screens/SearchView.swift:389`, `:402`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-013
- **Severity:** Minor. **Category:** colour.
- **Element:** song row menu.
- **Now:** all six item symbols tinted with the accent.
- **Should be:** neutral symbols.
- **Rule:** `theme.md` Apple rule 3 (colour actions, not symbols); `color.md`.
- **Screenshot:** `18-row-menu.png`. **Source:** `Components/TrackRowView.swift:451-505` (tint inherited).

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-014
- **Severity:** Minor. **Category:** accessibility, copy.
- **Element:** search field and round menu button.
- **Now:** the field has no label of its own (only the placeholder as value); the decorative magnifier is read as "Search"; the menu button is "Expand Sidebar" though the iPhone has no sidebar.
- **Should be:** field label "Search"; magnifier `.accessibilityHidden(true)`; button "Menu" on touch.
- **Rule:** WCAG 1.1.1, 3.3.2; `voiceover.md`.
- **Screenshot:** `01-empty.png`. **Source:** `Screens/SearchView.swift:47-58`; `RootSplitView.swift:145`.

### IPHONE-SEARCH-EMPTY-TYPING-RESULTS-EACH-FILTER-NO-RESULTS-015
- **Severity:** Minor. **Category:** spacing.
- **Element:** filter chip row.
- **Now:** the last chip ends about 11 pt from the screen edge; field and cards end at the 24 pt gutter.
- **Should be:** the five chips fit inside the gutters at default size (tighter horizontal padding), still scrolling at larger sizes.
- **Rule:** `theme.md` metrics, gutter 24.
- **Screenshot:** `01-empty.png`. **Source:** `Screens/SearchView.swift:95-145`.

## Bugs

### B1. A failed search is reported as "No Results" (Major)
- **Steps:** search while the request returns HTTP 403.
- **Expected:** an error with retry. **Actual:** "No Results".
- **Source:** `State/AppState.swift:1217`, `:1242` (`try?` with an empty `SearchResults()` fallback). `post` may also need to throw on the status code (`Sources/RushCore/InnerTube/InnerTubeClient.swift`, not read past the request build).
- **Likely cause:** errors are discarded.

### B2. Scroll position is lost after Back (Medium)
- **Steps:** search, All, scroll to Artists, open an artist, tap Back.
- **Expected:** same scroll position. **Actual:** top of the results. Query and filter are kept.
- **Source:** `RootSplitView.swift:691`.
- **Likely cause:** `SearchView` is rebuilt with no saved scroll position.

### B3. Songs and Artists hold other kinds of item (Medium)
- **Steps:** search "adele songs", All.
- **Expected:** songs under Songs, artists under Artists. **Actual:** podcast episodes and video uploads under Songs ("Episode", no duration); user "Profile" entries under Artists.
- **Source:** `Sources/RushCore/InnerTube/InnerTubeParser.swift:284` onward.
- **Likely cause:** the parser sorts by id shape, not by the item's type.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
