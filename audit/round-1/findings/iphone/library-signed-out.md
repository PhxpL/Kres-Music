# iPhone, Round 1: Library (signed out)

Device: iPhone 18 Pro simulator, iOS 27.3, `216BDFA8-020A-417F-9678-2951915166AF`. Build: `r1.app`.
Screenshots: `audit/round-1/screenshots/iphone/library-signed-out/`. Sizes are in points (402 × 874).
Source paths are under `Sources/KresUI/`.

**Result: FAIL.** Lowest score 2 (accessibility, Liquid Glass and Apple design).

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Shortcut cards are glass although `theme.md` says content is solid (001); press scale is 0.98, not 0.97 (013). |
| 2 | Layout | 3 | The page keeps the 24 pt gutter. The import sheet footer stops 49 pt short of its content edge (003). |
| 3 | Hierarchy | 3 | The two glass cards with bright rims draw more attention than the sign-in card (001, `01-default.png`). |
| 4 | Typography | 3 | Sign-in text is left-aligned inside a centred stack (002). |
| 5 | Consistency | 3 | The same signed-out message has two different designs (015); one chevron style serves two behaviours (007). |
| 6 | Feedback | 3 | Loading progress is shown. The import error is a raw HTML dump (B1). |
| 7 | States | 3 | Player buttons look enabled with nothing loaded (B3). |
| 8 | Usability | 3 | Link field has a general keyboard and capitalises the first letter (004). |
| 9 | Accessibility | 2 | Placeholder 2.23:1, panel text 3.12:1, page behind the panel still read, titles not headings (004, 005, 006, 010). |
| 10 | Responsive | 3 | At the largest text size the player pill overlaps the sign-in button (009). |
| 11 | Copy | 3 | "Sign in" is repeated three times in view, and "brand channels" is jargon (012). |
| 12 | Motion and performance | 4 | No fault seen. Animation and frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 2 | Glass in the content layer (001); panel text is washed out by what shows through (005). |

## Controls used

| Control | Result |
|---|---|
| Menu button (open) | Capsule opened. |
| Menu: Library | Went to Library. |
| Import button | Import sheet opened. |
| Import: link field, long text with Thai and symbols | Inline "not a link" message; Find Songs disabled (`03`). |
| Import: link field, select all and delete | Field emptied; buttons disabled. |
| Import: Find Songs, link with no album | "Apple Music has nothing public at that link." |
| Import: Return, real album link | "Finding songs… 0 of 17" (`04`), then an HTTP 403 dump (`06`). |
| Import: Sign In | Sign-in sheet opened over the import sheet (`07`). Nothing typed. |
| Sign-in sheet: Cancel | Returned to the import sheet, link kept. |
| Import: Cancel | Sheet closed. |
| Liked Music card | Liked Music page with its own signed-out state (`08`). |
| Edge swipe on Liked Music | Opened the menu (as coded for menu pages). |
| Up Next card | Floating Queue panel (`09`). |
| Panel: Lyrics tab | "No lyrics available". |
| Tap beside the panel | Nothing happened (B4). |
| Panel: Close | Panel closed. |
| Sign In with Google | Sign-in sheet opened (`10`). |
| Swipe down on sign-in sheet | Dismissed. |
| Pull to refresh | "Pull to refresh" pill seen (`11`); no visible change to the page. |
| Player: Play, nothing loaded | No response (B3). |
| Player: song title area | No response. |
| Player: scrubber drag from its left end | Knob moved and the menu opened (B2, `12`). |
| Explore button | Went to Explore. |
| Search button | Went to Search. |
| Scroll at largest text size | Player shrank to the pill (`14`). |

**Not executed**
- Party button in the Queue panel: the brief forbids starting a Party, and its accessibility label is "Start Party".
- Google page and Paste Cookie form: by the user's order.
- Menu items Home, Liked Music, Replay, Sign In, Settings: other screens.
- Previous, Next, full-screen (disabled), pill buttons, sign-in sheet Refresh and method picker: player or sign-in controls, not Library controls.
- Import review list, version picker, Create Playlist: the search returned HTTP 403, and saving needs an account.
- Spotify link: not tried.
- Not tested: signed-in state (playlist grid, sort picker).
- Not tested: other screen sizes, VoiceOver spoken output (tree only), frame rate and animation timing (needs device check).

**Modes:** largest text (`13`, `14`, `15`), Increase Contrast (`16`), system light with Reduce Motion and Reduce
Transparency set by `defaults` (`17`). The app stays dark, and Reduce Transparency made the cards solid. All settings
were put back (text `large`, contrast off, appearance `light` as found).

## Findings

### IPHONE-LIBRARY-SIGNED-OUT-001 · High · Liquid Glass
- **Element:** "Liked Music" and "Up Next" cards. **State:** default, all text sizes.
- **Steps:** open Library.
- **Now:** `rustGlassMaterial(.regular, interactive: true)` on two content cards, with bright rims, above a solid sign-in card.
- **Should be:** solid `elevatedSurface` `#161619` with a 0.5 pt white 12 % hairline (`rushElevatedCard`).
- **Rule:** `theme.md` "Content is solid. Glass is for controls that float above it"; materials, "Liquid Glass".
- **Screenshot:** `01-default.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:240`
- **Fix:** replace the glass modifier with `.rushElevatedCard(cornerRadius: 16)`.

### IPHONE-LIBRARY-SIGNED-OUT-002 · Medium · Typography
- **Element:** sign-in card title and description. **Size:** default and largest.
- **Now:** description lines start at x = 94 pt and are left-aligned in a centred stack. At the largest size the title does the same.
- **Should be:** centred lines, as on the Liked Music state (`08`).
- **Rule:** layout, "Visual hierarchy" (align related items).
- **Screenshot:** `01-default.png`, `13-ax5-top.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:77-95`
- **Fix:** add `.multilineTextAlignment(.center)` to the `VStack`.

### IPHONE-LIBRARY-SIGNED-OUT-003 · Medium · Layout
- **Element:** import sheet footer.
- **Now:** Create Playlist ends at x = 333 pt and Sign In at 333 pt. Find Songs ends at 382 pt. The footer floats left of the edge it is meant to align to.
- **Should be:** trailing edge at 382 pt (20 pt padding).
- **Rule:** layout, "Visual hierarchy" (alignment).
- **Screenshot:** `02-import-sheet.png`
- **Source:** `Shared/Screens/AlbumImportSheet.swift:180-203`
- **Fix:** give the narrow footer `.frame(maxWidth: .infinity, alignment: .trailing)`.

### IPHONE-LIBRARY-SIGNED-OUT-004 · Medium · Usability and accessibility
- **Element:** import link field. **State:** empty, editing, largest text.
- **Now:** 34 pt high. The placeholder is cut ("https://music.apple.com/… o…") at `#464649` on `#000000`, 2.23:1. Plain keyboard with suggestions; the first letter is capitalised ("Https://"). No clear button. At the largest size the field text stays far smaller than the text around it.
- **Should be:** 44 pt high; short placeholder such as "Album or playlist link"; URL keyboard, no capitals, no autocorrection; clear button; placeholder at least 4.5:1.
- **Rule:** `theme.md` rules 6 and 7; text-fields, "Best practices".
- **Screenshot:** `02-import-sheet.png`, `03-import-invalid-keyboard.png`, `15-ax5-import.png`
- **Source:** `Shared/Screens/AlbumImportSheet.swift:38-39`
- **Fix:** add `.typed(.address)` (`Shared/Theme/TouchDesign.swift:81`), a clear button, a shorter prompt and a 44 pt field.

### IPHONE-LIBRARY-SIGNED-OUT-005 · Medium · Glass, contrast
- **Element:** Queue panel opened by "Up Next". **State:** empty queue.
- **Now:** "Play a song or album to fill Up Next." is `#74686B` on `#271B1E`, 3.12:1. The sign-in button shows through as a red blot behind the text.
- **Should be:** at least 4.5:1, with no shape from the page readable behind the text.
- **Rule:** `theme.md` rules 2 and 7; materials, "Liquid Glass" (regular for text-heavy surfaces).
- **Screenshot:** `09-up-next-panel.png`
- **Source:** `Shared/Player/FloatingGlassPlayerBar.swift:811`, `Shared/RootSplitView.swift:313-333`
- **Fix:** use a heavier tint or a solid fill behind the panel's content, and `secondaryText` for the line.

### IPHONE-LIBRARY-SIGNED-OUT-006 · Medium · Accessibility
- **Element:** Queue and Lyrics panel over Library.
- **Now:** the accessibility tree still lists the covered cards, import button and sign-in button while the panel is open.
- **Should be:** covered content hidden from VoiceOver while the panel is open.
- **Rule:** accessibility, "Best practices"; modality.
- **Screenshot:** `09-up-next-panel.png`
- **Source:** `Shared/RootSplitView.swift:313-333`
- **Fix:** mark the panel modal (`.accessibilityAddTraits(.isModal)`) or hide the page beneath it.

### IPHONE-LIBRARY-SIGNED-OUT-007 · Medium · Consistency
- **Element:** chevrons on both cards.
- **Now:** both show `chevron.right`. "Up Next" opens a floating panel. "Liked Music" switches to a menu page with no Back button.
- **Should be:** a disclosure chevron only where the row pushes a page that can be gone back from.
- **Rule:** lists-and-tables, disclosure indicator.
- **Screenshot:** `01-default.png`, `08-liked-music.png`, `09-up-next-panel.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:235`
- **Fix:** remove the chevron from "Up Next"; for "Liked Music" either remove it or offer Back.

### IPHONE-LIBRARY-SIGNED-OUT-008 · Low · Contrast
- **Element:** "Sign In with Google".
- **Now:** white on `#E1445A`, 4.06:1, semibold at 15 pt. Black on the same fill would be about 5.2:1.
- **Should be:** at least 4.5:1.
- **Rule:** `theme.md` rule 7 and "Text on accent: white or black, whichever reads better".
- **Screenshot:** `01-default.png`
- **Source:** `State/AppState.swift:90` (fixed `.white` with no song), `Shared/Theme/RushButtonStyle.swift:81`
- **Fix:** darken the accent fill, or apply the stated text-on-accent choice.

### IPHONE-LIBRARY-SIGNED-OUT-009 · Low · Responsive
- **Element:** small player pill against "Sign In with Google". **Size:** largest text, scrolled to the end.
- **Now:** the pill spans x = 12–64 pt; the button starts at x = 56 pt at the same height. They overlap by 8 pt and the page cannot scroll further.
- **Should be:** no overlap; the button's left end at 72 pt or more, or enough bottom inset to scroll it above the pill.
- **Rule:** layout, "Best practices" (controls must not cover content).
- **Screenshot:** `14-ax5-scrolled.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:96,144`
- **Fix:** add bottom content margin equal to the pill's height at this size.

### IPHONE-LIBRARY-SIGNED-OUT-010 · Low · Accessibility
- **Element:** "Library", "Sign In for Your Library", the person symbol.
- **Now:** neither title has the header trait; the decorative symbol is read as "Account".
- **Should be:** titles are headers; the symbol is hidden.
- **Rule:** voiceover, "Descriptions" and "Navigation".
- **Screenshot:** `01-default.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:25,78,81`
- **Fix:** `.accessibilityAddTraits(.isHeader)` on the titles, `.accessibilityHidden(true)` on the symbol.

### IPHONE-LIBRARY-SIGNED-OUT-011 · Low · Accessibility
- **Element:** Explore button after it tucks into Search on scroll.
- **Now:** still in the accessibility tree as "Explore", about 22 × 23 pt, under Search.
- **Should be:** not in the tree while invisible.
- **Rule:** accessibility; `theme.md` "Finger area 44 pt".
- **Screenshot:** `14-ax5-scrolled.png`
- **Source:** `Shared/RootSplitView.swift:405-409`
- **Fix:** remove the button from the tree, or confirm on a device that VoiceOver skips it.

### IPHONE-LIBRARY-SIGNED-OUT-012 · Low · Copy
- **Element:** card subtitle and sign-in card.
- **Now:** "Sign in to sync", "Sign In for Your Library", "Sign in to sync your library and brand channels."
- **Should be:** title "Sign In for Your Library"; body "See your playlists and liked songs here."
- **Rule:** writing, "Best practices" (plain language).
- **Screenshot:** `01-default.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:84,194,402`
- **Fix:** replace the body text in both states.

### IPHONE-LIBRARY-SIGNED-OUT-013 · Low · Motion
- **Element:** shortcut cards, pressed.
- **Now:** `pressedScale: 0.98`.
- **Should be:** 0.97.
- **Rule:** `theme.md` "Press: scale 0.97 on pages and cards".
- **Screenshot:** none (from source; `01-default.png` shows the cards).
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:249`
- **Fix:** use `RushPressStyle()`.

### IPHONE-LIBRARY-SIGNED-OUT-014 · Low · Clarity
- **Element:** import button.
- **Now:** icon only, `square.and.arrow.down`, which reads as "download". The wide layout shows the words.
- **Should be:** an icon or short label that says "import a playlist", such as "Import".
- **Rule:** buttons, "Content" (use text when it is clearer than an icon).
- **Screenshot:** `01-default.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:31-38`
- **Fix:** a capsule button labelled "Import".

### IPHONE-LIBRARY-SIGNED-OUT-015 · Low · Consistency
- **Element:** signed-out state on Library and on Liked Music.
- **Now:** Library: card, small symbol, 17 pt-class title, large button. Liked Music: no card, larger symbol and title, smaller button text.
- **Should be:** one signed-out component.
- **Rule:** `theme.md` consistency; adopting rule 10 (standard components first).
- **Screenshot:** `01-default.png`, `08-liked-music.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:77-96` and `:394-411`
- **Fix:** use the same view in both places.

## Bugs

### B1 · High · Raw server page shown as the import error
- **Steps:** Library, Import, enter `https://music.apple.com/us/album/abbey-road-remastered/1441164426`, press Return.
- **Expected:** a short message saying the search failed and what to do.
- **Actual:** "InnerTube HTTP 403: <html><head><meta …" fills four lines in red (`06-import-error-403.png`). The 403 itself may be a temporary block by the server.
- **Source:** `Sources/RushCore/InnerTube/InnerTubeClient.swift:32`, `Shared/Screens/AlbumImportSheet.swift:225`
- **Likely cause:** `httpError` puts the response body in `localizedDescription`.

### B2 · Medium · Dragging the scrubber from its left end also opens the menu
- **Steps:** on Library, drag the player's slider knob at the far left to the right.
- **Expected:** only the slider moves.
- **Actual:** the slider moves and the menu opens (`12-scrubber-opens-menu.png`). Reproduced twice with nothing loaded; not tried with a song.
- **Source:** `Shared/RootSplitView.swift:138`, `State/AppFeature.swift:108`
- **Likely cause:** the edge swipe is simultaneous and accepts any start within 60 pt of the left edge; the knob starts at about 37 pt.

### B3 · Low · Player acts enabled with nothing loaded
- **Steps:** with "Not Playing", press Play; drag the slider.
- **Expected:** disabled, dimmed controls.
- **Actual:** Play does nothing; the slider moves and the time reads 0:01 with no song.
- **Source:** `Shared/Player/FloatingGlassPlayerBar.swift:401,625-650`
- **Likely cause:** no `.disabled(!hasTrack)` on these controls.

### B4 · Low · Tapping beside the Queue panel does not close it
- **Steps:** Library, "Up Next", tap the page left of the panel.
- **Expected:** the panel closes, as the menu does.
- **Actual:** nothing happens; only Close was found to close it.
- **Source:** `Shared/RootSplitView.swift:313-334`
- **Likely cause:** `panelBox` has no outside-tap layer.

## Skills called

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
