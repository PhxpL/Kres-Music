# Home, iPhone, Round 1

Build `r1.app`. Small: 375 x 667 pt (`0542CC61`), fully driven. Large: 440 x 956 pt (`97B8F0C9`), one launch picture only (see Not executed).
Signed out, system light mode, volume muted. Frames are in points, converted from the 2x accessibility tree.
Contrast is worked out from colours sampled in the screenshots. Screenshots: `audit/round-1/screenshots/iphone/home/`.
Short names below: `H` = `Sources/KresUI/Shared/Screens/HomeAndExploreViews.swift`, `R` = `Shared/RootSplitView.swift`,
`T` = `Shared/Components/TrackRowView.swift`, `P` = `Shared/Player/PlayerPill.swift` (all under `Sources/KresUI/`).

**Result: FAIL.** Lowest score 2 (accessibility).

## Scores

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Base `#0B0B0D`, card `#161619` and text `#8E8E93` sampled exactly; the playing row is glass with a gradient (002) |
| 2 | Layout | 3 | Row covers start at 32 pt, everything else at 24 pt (009); song column stops at 344 pt on the large phone (008) |
| 3 | Hierarchy | 4 | Title, banner, sections read in order; one accent button |
| 4 | Typography | 3 | Text styles used throughout, but names stay on one line at the largest sizes (004) |
| 5 | Consistency | 3 | The playing song is marked in list view and not in grid view (005); radii 14, 10, 7 (017) |
| 6 | Feedback | 3 | Pull to refresh is clear; Add to Queue shows nothing (010) |
| 7 | States | 3 | Playing state missing on cards; failed refresh is silent in the code (bug 5) |
| 8 | Usability | 3 | List and Grid targets overlap (003); shelves stop between cards (014) |
| 9 | Accessibility | 2 | Pill icons 1.45:1 over a light cover (001); playing state not spoken (005) |
| 10 | Responsive | 3 | Banner reflows well; 004 and 008 remain |
| 11 | Copy | 3 | "Expand Sidebar" where there is no sidebar (012); banner repeats itself (013) |
| 12 | Motion and performance | 3 | Springs come from `RushMotion` in the code; shelves do not settle (014). Frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 3 | Glass turns solid with the accessibility settings on; glass is used in content (002) and is too clear in the pill (001) |

## Controls used (small phone)

| Control | Result |
|---|---|
| Menu button | Opens and closes the icon capsule |
| Menu: Home | Returns to Home from Search |
| Tap beside the open menu | Closes it, page not touched |
| Explore button | Opens Explore |
| Search button | Opens Search |
| Refresh button | Accepted, page stayed usable; the "Refreshing" pill was not caught in a picture |
| Pull to refresh | "Release to refresh" pill shown past the threshold |
| Sign In (banner) | Opens the sign-in sheet; nothing typed by the reviewer |
| List | Switches to song columns |
| Grid View | Switches to cards |
| Song row, tap | Plays, row is marked |
| Song card, tap | Plays, card is not marked (005) |
| Row: More Options | Opens a menu of 7 items |
| Menu: Song Info… | Opens the sheet; Done closes it |
| Song card, long press | Same 7 items; preview text collides (007) |
| Menu: Copy Title | Copies title and artist (bug 4) |
| Menu: Add to Queue | Menu closed, no confirmation (010). The queue was not opened to check; the song was already next in its row |
| Playlist card, long press | One item, Open (015) |
| Playlist menu: Open | Opens the playlist |
| Shelf, sideways swipe | Scrolls; stops anywhere (014) |
| Shelf, swipe right from x = 40 to 45 pt | Also opens the menu (bug 1) |
| Edge swipe on Home | Opens the menu |
| Edge swipe back from a playlist | Goes back, and started a song (bug 2) |
| Long scroll | New rows kept loading; the end was not reached |
| Player: Play / Pause | Works |
| Pill: Volume and its slider | Popover opens, slider went to mute |

### Not executed, and why

- **Large phone, everything but the launch picture:** access to that simulator was asked for and not answered, so it was not driven or captured again. Largest text, contrast and gestures are untested there.
- Play Now, Play Next, Go to Artist, Go to Album, and a plain tap on a playlist card: not tapped.
- Like / Unlike: only shown when signed in.
- Loading skeleton, empty page, "Couldn't load more music", Try Again: would need the network cut on this shared Mac. Read in code only.
- Reduce Motion and Reduce Transparency: set through preferences together with Increase Contrast. Glass did turn solid, but which setting did it is not separated, and Reduce Motion was not confirmed.
- Pressed states: not caught in a picture. VoiceOver itself was not run; the accessibility tree was read.
- There is no form on this screen.
- At 01:20 somebody used the small simulator by hand (the sign-in field got focus, then the sheet was closed). The review paused and went on when the screen was idle.

## Findings

### IPHONE-HOME-001 · High · Contrast, glass · Pill icons vanish over light covers
- **Element / state:** small player pill over a white cover, small phone, default settings.
- **Steps:** scroll Home until a light cover lies under the pill.
- **Now:** icon `#F9F9F9` on glass sampled `#D1D1D1`, 1.45:1 (Lyrics and Volume).
- **Should be:** at least 3:1 over any cover.
- **Rule:** `theme.md` Apple rules 2 and 7.
- **Screenshot:** `small-scrolled.png`, also `small-axl-list.png`
- **Source:** `P:90` (icon colour); the glass is drawn in `Shared/Player/FloatingGlassPlayerBar.swift`
- **Fix:** put a dark layer in the pill's glass, as the menu already does with black 72 % (`Shared/Components/FoldingMenu.swift:39`). Measure again over a white cover.

### IPHONE-HOME-002 · Medium · Glass in content · The playing row is a glass panel with a gradient
- **Element / state:** song row, playing.
- **Steps:** list view, tap a song.
- **Now:** `rustGlassMaterial(.blob)` with a two-colour gradient fill, a gradient edge and a shadow. The subtitle `#8E8E93` on `#1F2357` is 4.48:1, just under the limit, and changes with each cover.
- **Should be:** a solid fill with no glass, gradient or shadow, and the subtitle at 4.5:1 or more.
- **Rule:** `theme.md` "Content is solid" and "No new gradients"; Apple rule 1.
- **Screenshot:** `small-playing-row.png`
- **Source:** `T:404`, `T:417`, `T:427`, used at `T:317`
- **Fix:** use the row's own Reduce Transparency look (accent at 24 %) without the edge, for everybody.

### IPHONE-HOME-003 · Medium · Target size · List and Grid share 14 pt of touch area
- **Element:** layout picker.
- **Now:** List is x 282 to 326, Grid is x 312 to 356, both 44 pt wide. They overlap by 14 pt; each is drawn 28 x 24 pt.
- **Should be:** two 44 pt areas side by side without overlap.
- **Rule:** `theme.md` "Finger area"; Apple Buttons, Best practices (enough space around a button).
- **Screenshot:** `small-launch-4.png`
- **Source:** `H:267`, `H:286`, `H:295`
- **Fix:** on touch, make each segment 44 pt wide in the layout, not only in its hit shape.

### IPHONE-HOME-004 · Medium · Large text · Names are cut to one line
- **Size:** `accessibility-extra-extra-extra-large`, small phone.
- **Now:** "Christmas…", "Jazz Chri…", "Trending songs f…", "Three Man D…". Row covers stay 48 pt.
- **Should be:** two lines for titles at accessibility sizes, with the row, card and header heights following.
- **Rule:** Apple rule 6; Apple Typography, Supporting Dynamic Type.
- **Screenshot:** `small-axl-list.png`, `small-axl-cards.png`
- **Source:** `H:210`, `H:454`, `H:459`, `T:287`, `T:292`; heights at `H:218`, `H:393`
- **Fix:** `lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)` and heights worked out for two lines.

### IPHONE-HOME-005 · Medium · States, accessibility · The playing song is not marked on cards, nor spoken on rows
- **Steps:** play a song from grid view, then from list view, and read the tree.
- **Now:** the card looks the same as before. The playing row's accessibility entry is only title and artist, with no value and no Selected trait.
- **Should be:** the same speaker mark on the card's cover, and "Now Playing" or Selected in the accessibility entry of both.
- **Rule:** Apple Accessibility; `theme.md` consistency with the row.
- **Screenshot:** `small-playing-grid.png`, `small-playing-row.png`
- **Source:** `H:425` to `H:465` (no current-song check), `T:261` onwards (no trait)
- **Fix:** share the row's cover overlay with the card; add `.accessibilityAddTraits(isCurrent ? .isSelected : [])`.

### IPHONE-HOME-006 · Medium · Contrast · Accent icons get too dark with some covers
- **State:** "Last Christmas" loaded, accent `#AD4914`.
- **Now:** banner icon on `#242427` is 2.76:1. The selected Home icon in the menu on `#341C10` is 2.83:1. With the default accent the banner icon is 4.61:1.
- **Should be:** at least 3:1.
- **Rule:** Apple rule 7; WCAG 1.4.11.
- **Screenshot:** `small-after-back.png`, `small-menu-open.png`
- **Source:** `H:117`; accent from `Shared/Theme/ArtworkPalette.swift`
- **Fix:** add a lightened accent for symbols on dark surfaces, raised until it reaches 3:1.

### IPHONE-HOME-007 · Medium · Context menu · The lifted card's text runs into the page behind
- **Steps:** grid view, long press the first song card above the full player.
- **Now:** the preview has no background, so "PUN, THE TOYS" lies over the player's "0:12".
- **Should be:** a solid preview `#161619` with a rounded shape, or the cover alone.
- **Rule:** `theme.md` "Content is solid"; Apple Context menus.
- **Screenshot:** `small-song-card-context.png`
- **Source:** `H:471`
- **Fix:** `contextMenu(menuItems:preview:)` with a padded card on `elevatedSurface`.

### IPHONE-HOME-008 · Medium · Responsive · Song columns stop at 344 pt on the large phone
- **Size:** 440 pt wide.
- **Now:** the column is 344 pt, so about 50 pt of the next one shows, while a title is cut at "(Jealo…".
- **Should be:** page less gutter less 26, which is 390 pt here, as the code comment says.
- **Rule:** Apple Layout; the comment at `H:398`.
- **Screenshot:** `large-top.png`
- **Source:** `H:403`
- **Fix:** use the 344 cap only on wide pages; on a compact page use `page - pageGutter - 26`.

### IPHONE-HOME-009 · Low · Alignment · Song covers are 8 pt inside the page edge
- **Now:** title, banner and cards start at x 24; row covers start at x 32.
- **Should be:** cover at x 24, with the playing fill reaching out to x 16.
- **Rule:** `theme.md` Metrics, gutter 24.
- **Screenshot:** `small-launch-4.png`
- **Source:** `T:314`, `H:260`
- **Fix:** on touch, take the row's 8 pt inset off the shelf's gutter.

### IPHONE-HOME-010 · Medium · Feedback · Add to Queue gives no sign that it worked
- **Steps:** long press a song card, Add to Queue.
- **Now:** the menu closes and nothing on screen changes. The code has no haptic there, though Copy Title has one.
- **Should be:** a haptic and a short confirmation, for Play Next too.
- **Rule:** Apple Feedback.
- **Screenshot:** `small-add-queue-2.png`
- **Source:** `T:464`, `T:467`
- **Fix:** call `RushHaptics` in both and show a brief message or a mark on the queue button.

### IPHONE-HOME-011 · Low · Accessibility · "Home" is not a heading
- **Now:** the page title is `StaticText`; section titles are `Heading`.
- **Should be:** a heading, so the VoiceOver rotor starts at the page title.
- **Rule:** WCAG 1.3.1.
- **Screenshot:** `small-launch-4.png` (value from the accessibility tree)
- **Source:** `H:17`
- **Fix:** `.accessibilityAddTraits(.isHeader)`.

### IPHONE-HOME-012 · Low · Copy · The menu button says "Expand Sidebar"
- **Now:** "Expand Sidebar" and "Collapse Sidebar"; touch has no sidebar.
- **Should be:** "Open Menu" and "Close Menu".
- **Rule:** Apple Writing; `theme.md` "no side strip on touch".
- **Screenshot:** `small-menu-open.png` (value from the accessibility tree)
- **Source:** `Shared/Components/FoldingMenu.swift:63`
- **Fix:** new strings for touch, in every language of `Localizable.xcstrings`.

### IPHONE-HOME-013 · Low · Copy · The banner says "Sign in" three times
- **Now:** "Sign in to YouTube Music", "Sign in to sync your library and brand channels.", "Sign In". "Brand channels" is a term few listeners know. The banner is 139 of 667 pt high.
- **Should be:** title as it is; text "See your playlists and liked songs here."
- **Rule:** Apple Writing.
- **Screenshot:** `small-launch-4.png`
- **Source:** `H:122`, `H:125`
- **Fix:** change the second line; the same sentence is used on other screens.

### IPHONE-HOME-014 · Low · Motion · Shelves stop between two columns
- **Steps:** list view, swipe the first shelf sideways.
- **Now:** it rested with the first column at x -112, both columns cut.
- **Should be:** it settles with a column or card at the 24 pt gutter.
- **Rule:** Apple Scroll views, page-by-page scrolling.
- **Screenshot:** `small-list-shelf-rest.png`
- **Source:** `H:325` to `H:329` (target layout is set, target behaviour is not)
- **Fix:** `.scrollTargetBehavior(.viewAligned)` with 24 pt content margins.

### IPHONE-HOME-015 · Low · Menus · Card menus are hidden, and the playlist's has one item
- **Now:** song cards have their 7 actions only behind a long press, while rows have a visible button. The playlist card's menu holds only Open, which a tap does already.
- **Should be:** card actions also reachable without a long press; a playlist menu with useful items or none.
- **Rule:** Apple Context menus, Best practices ("Always make context menu items available in the main interface, too").
- **Screenshot:** `small-playlist-context.png`, `small-grid.png`
- **Source:** `H:471`, `H:480`
- **Fix:** put `TrackMenuButton` beside the card's title; give playlists Play and Shuffle, or drop the menu.

### IPHONE-HOME-016 · Low · Accessibility · Increase Contrast changes the glass only
- **Mode:** Increase Contrast on.
- **Now:** second lines stay `#8E8E93` (5.54:1 on the card) and the banner edge stays 1.41:1 against the card.
- **Should be:** lighter second lines and the strong hairline, 18 % or more.
- **Rule:** Apple rule 9.
- **Screenshot:** `small-contrast-rt-top.png`
- **Source:** `Shared/Theme/RushTheme.swift:22`, `:30`; only `Shared/Theme/RustGlassEngine.swift:202` reads the setting
- **Fix:** make both colours follow `colorSchemeContrast`.

### IPHONE-HOME-017 · Low · Corners · Radii differ from the proposed tokens
- **Now (from the code):** banner 14, icon tile 10, card cover 10, row cover 7, skeleton lines 6 and 4. All `.continuous`.
- **Should be:** banner `RushRadius.card` 12, row cover `small` 8, card cover 10 as it is.
- **Rule:** `theme.md` Proposed tokens.
- **Screenshot:** `small-launch-4.png`
- **Source:** `H:106`, `H:112`, `H:143`, `H:156`, `T:267` area
- **Fix:** replace the numbers when the tokens exist.

## Bugs

1. **Medium. Scrolling a shelf back opens the menu.**
   - Steps: grid view, swipe the first shelf left, then swipe right starting at x = 45 pt. Seen again in list view from x = 40 pt.
   - Expected: only the shelf moves. Actual: the shelf moves and the menu opens over it.
   - Source: `State/AppFeature.swift:108`, `R:138`. Screenshot: `small-shelf-swipe-opens-menu.png`
   - Likely cause: the edge zone is 60 pt wide, the width of a sidebar touch no longer has, and the gesture runs together with the shelf's. About 20 pt would clear the cards.

2. **High. The back swipe can also start a song.**
   - Steps: nothing playing, open "Christmas Hits" from Home, swipe right from x = 1 pt over a song row. Seen once, not repeated.
   - Expected: back to Home. Actual: back to Home, and "Last Christmas" from that row started.
   - Source: `R:138`, `T:44` to `T:51`, `RushCore/Playback/DualDeckAudioEngine.swift:414`. Screenshot: `small-after-back.png`
   - Likely cause (from the code): the same drag fires the row's own "Play Next" swipe, and with an empty queue Play Next plays at once. With a queue it would add the song without a sign.

3. **Medium. Home jumps to the top after going back.**
   - Steps: scroll Home down one screen, open a playlist, swipe back.
   - Expected: the same place. Actual: the top of the page.
   - Source: `R:672` to `R:680`. Screenshots: `small-scrolled.png`, `small-after-back.png`
   - Likely cause: the page is built again by the `switch` and its scroll position is not kept.

4. **Low. Copy Title copies the artist too.**
   - Steps: song menu, Copy Title, read the pasteboard.
   - Expected: `เขียว เหลือง แดง (Get high)`. Actual: `เขียว เหลือง แดง (Get high) — PUN, THE TOYS`.
   - Source: `T:502`. Likely cause: on purpose in the code, so the label or the text has to change.

5. **Low. A failed refresh says nothing (read in code, not run).**
   - Expected: a message when Refresh fails. Actual by the code: `loadHome` returns and the old page stays.
   - Source: `State/AppState.swift:1013`. Likely cause: `try?` drops the error.

## Needs device check

Frame rate while scrolling, the pill's change of shape, haptics, and the VoiceOver reading order.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
