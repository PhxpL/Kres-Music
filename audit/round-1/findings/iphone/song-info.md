# iPhone: Song Info (Round 1)

**Result: FAIL.** Lowest score 2. Signed out, build `r1.app`.
Small = KresAudit small2 (375 x 667 pt, screenshots 2 px/pt). Large = KresAudit large2 (440 pt wide, screenshots 3 px/pt).
Screenshots are in `audit/round-1/screenshots/iphone/song-info/`. `S` = `Sources/KresUI/Shared/Player/TrackInfoSheet.swift`.
Contrast is the brightest text pixel against the median background of the same area.

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Accent and buttons follow the theme; labels use white 60 / 58 / 76 % instead of the theme's text colours |
| 2 | Layout | 2 | Full height leaves 212 pt empty above and below on small; the panel stops about 32 pt short of the sheet's end on large |
| 3 | Hierarchy | 3 | Cover, title, artist read first; no sheet title |
| 4 | Typography | 3 | "Go to Artist" is shrunk to about 10 pt on small beside "Done" at 15 pt |
| 5 | Consistency | 3 | Three neighbouring buttons show three text sizes on small |
| 6 | Feedback | 3 | Pressed state is clear; nothing on screen confirms a copy |
| 7 | States | 3 | Playing and not playing both work; one song shows only a Track ID |
| 8 | Usability | 3 | Every control works; the full song name cannot be read here |
| 9 | Accessibility | 2 | Largest text on small cuts off the title and the buttons; label contrast from 3.76:1 |
| 10 | Responsive | 2 | Good on large at default text size; clipped on small at the largest text size |
| 11 | Copy | 3 | "Copy Title" also copies the artist |
| 12 | Motion and performance | 4 | System sheet movement, can be dragged; frame rate `needs device check` |
| 13 | Liquid Glass and Apple design | 2 | A second glass panel lies inside the system's glass sheet |

## Controls used

| Control | Device | Result |
|---|---|---|
| "Song Info…" in the row's More Options menu | both | Opens the sheet at half height |
| Sheet grabber (tap, and drag up) | small; tap on large | Changes between half and full height |
| Copy Title | both | Clipboard held `Alright — Kendrick Lamar`; no visible confirmation |
| Go to Artist | small | Closes the sheet and opens the right artist page |
| Done | both | Closes the sheet (result read on small) |
| Track ID, long press, Copy | small | Selects the ID and copies it exactly |
| Swipe down on the sheet | small | Closes the sheet |

**Not executed:** Look Up, Translate and the next page of the system text menu, because they are system features that leave the app.
The Loudness row was never shown by the songs played. There is no form, disabled control or selected state on this sheet.

**Modes checked:** largest text (both), Increase Contrast (both), Reduce Transparency with Reduce Motion (small), system light (both, the default) and dark (small).
With Reduce Transparency the panel turns solid and stays readable. All settings were put back.

## Findings

### IPHONE-SONG-INFO-001: the largest text size cuts off the title and the buttons
- **Severity:** high. **Category:** accessibility, responsive. **Element:** whole sheet.
- **Size/mode/state:** small, largest text size, half height, song playing.
- **Steps:** play a song, More Options, Song Info…, set the largest text size, half height.
- **Now:** the title starts at y 288 pt but the sheet starts at 312 pt, so the title is cut and the grabber lies over it. The buttons run to y 683 pt on a 667 pt screen. A drag upwards does not scroll; it makes the sheet full height, where everything fits.
- **Should be:** content starts at the top and scrolls; nothing is cut at either height.
- **Rule:** Apple Typography, "Supporting Dynamic Type"; `theme.md:45`.
- **Screenshot:** `small-axxxl-medium.png`, `small-axxxl-large.png`.
- **Source:** `S:16`, `S:104`, `S:114`.
- **Fix:** put the content in a `ScrollView`, aligned to the top; at accessibility sizes open at `.large`.

### IPHONE-SONG-INFO-002: a second glass panel inside the sheet, which ends too early
- **Severity:** high. **Category:** Liquid Glass, layout. **Element:** sheet background.
- **Size/mode/state:** large, half and full height. On small there is no gap, but the second panel is there too.
- **Steps:** open Song Info on the large phone and look at the bottom edge.
- **Now:** the app draws its own `.thick` glass panel with 20 pt corners on top of the system sheet. The panel ends at y 1500 of 1568 in the 722 px picture; the system sheet shows below it as a darker strip of about 32 pt, with different corners.
- **Should be:** one surface, to the bottom edge, with the system's own corners.
- **Rule:** `theme.md:36` (no glass on glass), `theme.md:40` (concentric corners); Apple Materials, "Liquid Glass".
- **Screenshot:** `large-medium-explicit.png`, `large-large-detent.png`.
- **Source:** `S:105-112`.
- **Fix:** on touch, drop `rustGlassMaterial` and let the system sheet be the surface; if the tint is wanted, give it through `.presentationBackground`. Keep the panel on the Mac.

### IPHONE-SONG-INFO-003: full height shows the content floating in the middle
- **Severity:** medium. **Category:** layout. **Element:** sheet at full height.
- **Size/mode/state:** both, default text size.
- **Steps:** open Song Info, tap the grabber.
- **Now:** small, song not playing: 212 pt empty above the cover and 211 pt below the buttons. Large: about 275 pt empty above the cover. Half height on large also has about 83 pt empty above the cover.
- **Should be:** content at the top, 22 pt inset (the sheet's own padding), and no height that adds only empty space.
- **Rule:** Apple Sheets, "Mobile (iOS, iPadOS)": the larger height is for more content.
- **Screenshot:** `small-large-detent.png`, `large-large-detent.png`.
- **Source:** `S:104`, `S:114`; `Sources/KresUI/Mobile/MobileWindowViews.swift:59`.
- **Fix:** align to the top, and use one height measured from the content, with `.large` only when it does not fit.

### IPHONE-SONG-INFO-004: the song's full name cannot be read
- **Severity:** medium. **Category:** usability, typography. **Element:** title and album.
- **Size/mode/state:** small, default text size, both heights.
- **Steps:** open Song Info for "All I Want for Christmas Is You (Make My Wish Come True Edition)".
- **Now:** half height shows one line, "All I Want for Christ…", with free space above and below. For the long Thai title, full height shows two lines and still ends in "…". The album is one line and is cut as well.
- **Should be:** the whole title and album, on as many lines as they need. This sheet is where people look for the details.
- **Rule:** Apple Typography, "Supporting Dynamic Type" (keep truncation to a minimum).
- **Screenshot:** `small-reduce-transparency-motion.png`, `small-playing-long-title.png`, `small-playing-long-title-large.png`.
- **Source:** `S:28`, `S:43`, `S:49`.
- **Fix:** remove the line limits here and add `.fixedSize(horizontal: false, vertical: true)`; goes together with the scroll view of 001.

### IPHONE-SONG-INFO-005: button labels shrink, then lose their words
- **Severity:** medium. **Category:** typography, consistency. **Element:** Copy Title, Go to Artist.
- **Size/mode/state:** small at default text size; both at the largest text size.
- **Steps:** open Song Info and compare the three buttons.
- **Now:** on small, "Go to Artist" is 56.5 pt wide where 15 pt text needs about 82 pt, so it is drawn at about 10 pt; "Copy Title" is about 11 pt; "Done" stays 15 pt. The icons do not shrink. At the largest text size the labels read "C…" and "Go…" on small, "Copy T…" and "Go to…" on large.
- **Should be:** one size, 15 pt at the default setting, never under 11 pt, whole words at every text size.
- **Rule:** `theme.md:41` (17/11 pt); Apple Typography, "Ensuring legibility".
- **Screenshot:** `small-medium-default.png`, `small-axxxl-large.png`, `large-axxxl-medium.png`.
- **Source:** `S:74-101`; shrinking in `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:52`.
- **Fix:** move Done to the top trailing corner, which leaves the row to two buttons; stack them at accessibility sizes.

### IPHONE-SONG-INFO-006: row labels and album are too faint
- **Severity:** medium. **Category:** colour, accessibility. **Element:** Duration, Track ID, Audio Format, Stream Source, album.
- **Size/mode/state:** both, half height, default contrast.
- **Steps:** play a song, open Song Info at half height, sample the labels.
- **Now:** large: Duration 3.76:1, Audio Format 4.02:1, Stream Source 4.08:1. Small: Stream Source 3.93:1, Duration 4.08:1, album 4.13:1. With Increase Contrast on large they reach 5.95:1.
- **Should be:** at least 4.5:1 on every cover colour.
- **Rule:** `theme.md:42`; Apple Accessibility, "Vision".
- **Screenshot:** `large-medium-explicit.png`, `small-playing-long-title.png`, `large-increase-contrast.png`.
- **Source:** `S:122` (60 %), `S:48` (58 %).
- **Fix:** raise both to white 76 %, the value the artist line already uses (5.68:1 on large), and measure again after 002.

### IPHONE-SONG-INFO-007: VoiceOver gets loose pieces
- **Severity:** medium. **Category:** accessibility. **Element:** explicit mark, info rows, cover.
- **Size/mode/state:** both, all states. Read from the accessibility tree; VoiceOver itself was not run.
- **Steps:** open Song Info for an explicit song and read the tree.
- **Now:** the explicit mark is the text "E", while the song row says "Explicit". Each label and its value are two separate elements. The cover is an image with no label. The title is not a heading.
- **Should be:** "Explicit"; "Duration, 3:14" as one element; cover hidden; title marked as a heading.
- **Rule:** Apple VoiceOver, "Descriptions" and "Navigation".
- **Screenshot:** `large-medium-explicit.png`.
- **Source:** `S:18`, `S:25`, `S:31`, `S:118-131`; the right pattern is at `Sources/KresUI/Shared/Components/TrackRowView.swift:110`.
- **Fix:** `.accessibilityLabel("Explicit")`, `.accessibilityElement(children: .combine)` on the rows, `.accessibilityHidden(true)` on the cover, `.accessibilityAddTraits(.isHeader)` on the title.

### IPHONE-SONG-INFO-008: copying shows no result
- **Severity:** low. **Category:** feedback. **Element:** Copy Title.
- **Size/mode/state:** both, after the tap.
- **Steps:** tap Copy Title.
- **Now:** the clipboard changes, but the sheet looks the same before and after. The code asks for a haptic, which a simulator cannot prove (`needs device check`).
- **Should be:** a short visible confirmation, for example the icon changes to a checkmark and the label to "Copied".
- **Rule:** Apple Feedback, "Best practices".
- **Screenshot:** `small-medium-default.png`, `small-after-copy.png`.
- **Source:** `S:75-81`.
- **Fix:** a "copied" state that goes back after about 1.5 s, also announced to VoiceOver.

### IPHONE-SONG-INFO-009: wording
- **Severity:** low. **Category:** copy. **Element:** Copy Title, Track ID, Stream Source, Song Info….
- **Size/mode/state:** all.
- **Steps:** open the row's menu, then the sheet.
- **Now:** "Copy Title" copies title and artist. "Track ID" and "Stream Source" are technical, and "Track" is not the word the menu uses ("Song"). The menu item ends in "…", but the sheet asks for nothing.
- **Should be:** "Copy Title and Artist" (or copy only the title), "Song ID", "Source", "Song Info".
- **Rule:** Apple Menus, "Labels" (ellipsis only when more information is needed); Apple Writing, "Best practices".
- **Screenshot:** `small-row-menu.png`, `large-medium-explicit.png`.
- **Source:** `S:62`, `S:65`, `S:79`; `Sources/KresUI/Shared/Components/TrackRowView.swift:498`, `:501`.
- **Fix:** change the strings and their translations, in the row menu too.

## Bugs

### IPHONE-SONG-INFO-BUG-001: no Duration for some songs
- **Severity:** low.
- **Steps:** Home, "Song mixes", More Options of "เด๋อ" while nothing plays, Song Info….
- **Expected:** a Duration row, as for playlist songs that are not playing (4:03 was shown there).
- **Actual:** the only row is Track ID.
- **Source:** `S:59`.
- **Likely cause:** songs in the Home list arrive without a length, and the sheet leaves the row out instead of looking it up. Not proven.
- **Screenshot:** `small-medium-default.png`.

## Notes
- The pressed state works: `large-copy-title-pressed.png` shows the lighter fill.
- A text search of the repository printed a few lines from `docs/qa`, two of them about this sheet (its height and its duration). No file there was opened. 003 and BUG-001 were already visible in my own screenshots, but they are not fully blind.
- Not tested: signed-in state.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
