# iPhone · Replay · Round 1

**Result: FAIL.** Lowest score 2 (responsive).

Devices: small 375 × 667 pt (`6D7BE30E…`), large 440 × 956 pt (`1CDA77F8…`). Build `r1.app`. Signed out.
All frames below are in points. Screenshots are in `audit/round-1/screenshots/iphone/replay/`.
Source shorthand: `RLV` = `Sources/KresUI/Shared/Screens/RustLibraryViews.swift`, `RSS` = `Sources/KresUI/Shared/Sharing/ReplayShareSheet.swift`.

**Test data.** The small simulator held 1 real play and the large one held none. To reach long lists, long names, Thai,
symbols and big numbers, play events were inserted straight into each simulator's own `kres.db`, which was backed up first.
Both databases were put back afterwards (1 and 0 plays). Findings marked *(test data)* were seen with those rows.

## Checklist
| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Base, text and card colours fit; gutter is 28 not 24, separators are 2 % brighter than the card, card edge is 9 % not 12 % |
| 2 | Layout | 3 | Page is orderly; on the large phone the share sheet's title starts 128 pt below the sheet's top |
| 3 | Hierarchy | 3 | Title and figures lead; section headings are small, and Done is the coloured action in a sheet about sharing |
| 4 | Typography | 3 | Song names use `.subheadline`, other song rows use `rowTitle` (`.body`); figures have no digit grouping |
| 5 | Consistency | 3 | `23154` on the page, `23,154` on its share card, `20,840` in its rows |
| 6 | Feedback | 3 | Pressed row only dims from `#FFFFFF` to `#EDEDED`; the playing song is not marked |
| 7 | States | 4 | Empty state is clear and disables Share; local rows look the same as playable ones |
| 8 | Usability | 3 | Range and sharing are easy to find; range control is 31 pt high |
| 9 | Accessibility | 3 | Text contrast passes (4.69:1 or better); headings have no header trait, secondary text ignores Increase Contrast |
| 10 | Responsive | 2 | A five-digit figure breaks in the middle on the small phone; song names are cut to 7 to 12 letters at the largest text |
| 11 | Copy | 3 | "0 min" for a 39-second play, "1 plays" on the share card |
| 12 | Motion and performance | 4 | Press spring comes from `RushMotion.press`; nothing on the page moves without cause. Frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 4 | Cards are solid, glass stays on the floating controls, chrome turns opaque with Reduce Transparency |

## Controls used
| Control | Device | Result |
|---|---|---|
| Menu button, then Replay | both | Opens the page, menu closes |
| Range: 7 days | small | Selected; figures reload |
| Range: All time | small | Selected; figures reload; share title becomes "My music" |
| Share… on the page | both | Opens the Share Replay sheet |
| Sheet: Color | small | Card background changes |
| Sheet: Dark | small | Card background changes |
| Sheet: Share… | small | Opens the system share sheet; closed again with nothing sent |
| System share sheet, tap outside | small | Closes, back to Share Replay |
| Sheet: Done | small | Closes the sheet |
| Sheet: swipe down | large | Closes the sheet |
| Top song row | small | Plays the song |
| Top artist row | small | Opens Search with the name, not the artist (see BUG-002) |
| Local song row *(test data)* | small | Nothing happens (see BUG-003) |

Not executed:
- 30 days and Cover: seen selected as the defaults, never tapped back to.
- Copy: it writes to the clipboard, which the Simulator can sync to the user's Mac. Its "Copied" state was read in code only.
- Every item inside the system share sheet: nothing may be shared, sent or saved.
- Share… while disabled: state seen in the empty page, not tapped.

## Findings

### IPHONE-REPLAY-001 · High · Responsive
- **Element:** "Minutes listened" figure. **State:** small phone, default text size, five digits *(test data)*.
- **Steps:** Replay with 23,154 minutes in the range.
- **Now:** breaks inside the number, `2315` over `4`. The card row grows from 105 pt to 139 pt high.
- **Should be:** one line at every size: `.lineLimit(1)` with `.minimumScaleFactor(0.6)`.
- **Rule:** `theme.md` rule 6; Apple, Accessibility, "Support larger text sizes".
- **Screenshot:** `small-many.png`. **Source:** `RLV:424-427`.
- **Fix:** add the two modifiers to the value text in `statCard`, as `RSS` already does for its figures.

### IPHONE-REPLAY-002 · Medium · Consistency, typography
- **Element:** the three figures on the page. **State:** any value above 999 *(test data)*.
- **Now:** `6028` and `23154`. The rows show `5,210× · 20,840 min` and the share card shows `23,154`.
- **Should be:** grouped digits everywhere, following the device's region.
- **Rule:** `theme.md` line 18, one type system; the page contradicts its own card.
- **Screenshot:** `small-many.png`, `small-ax-share.png`. **Source:** `RLV:353-355`.
- **Fix:** pass the number and use `Text(value, format: .number)`, as in `RSS:53`.

### IPHONE-REPLAY-003 · Medium · Accessibility, responsive
- **Element:** song rows. **State:** largest accessibility text, small phone *(test data)*.
- **Now:** the name is held to one line beside the count: "Song nu…", "Local fil…", "ที่ผ่านมา…". The count itself wraps to two or three lines.
- **Should be:** at accessibility sizes the count goes under the artist and the name gets two lines.
- **Rule:** Apple, Accessibility, "Support larger text sizes"; Lists and tables, "Consider ways to preserve readability of text that might otherwise get clipped or truncated".
- **Screenshot:** `small-ax-rows.png`. **Source:** `RLV:454-485`.
- **Fix:** switch the row on `textSize.isAccessibilitySize`, as the figure cards already do; `lineLimit(2)` for the name.

### IPHONE-REPLAY-004 · Medium · Layout
- **Element:** Share Replay sheet. **State:** large phone, default text size.
- **Now:** the content floats in the middle of a full-height sheet. The title starts 128 pt below the sheet's top and about 158 pt stay empty under the buttons.
- **Should be:** title 20 pt from the top (the sheet's own padding), or a sheet as high as its content.
- **Rule:** `theme.md` rule 10; Apple, Sheets.
- **Screenshot:** `large-share.png`. **Source:** `RSS:96-121`, `Sources/KresUI/Mobile/MobileWindowViews.swift:58-60`.
- **Fix:** align the content to the top, or give the sheet a height detent measured from its content.

### IPHONE-REPLAY-005 · Medium · Responsive
- **Element:** Share Replay sheet, title and buttons. **State:** largest text, small phone.
- **Now:** the buttons end 4 pt above the screen's bottom edge and the title's frame starts 4 pt below the sheet's top. "Share…" is cut to "Shar…", and Copy, Share and Done have three text sizes.
- **Should be:** 20 pt padding kept at both ends, whole labels, one text size.
- **Rule:** Apple, Accessibility, "Support larger text sizes"; Buttons, "Use style — not size — to visually distinguish the preferred choice".
- **Screenshot:** `small-ax-share.png`. **Source:** `RSS:101` (fixed 300 × 470 preview), `RSS:108-114`; `Sources/KresUI/Shared/Theme/RushButtonStyle.swift` (`minimumScaleFactor(0.6)`).
- **Fix:** let the preview shrink to the space left, and stack the buttons at accessibility sizes.

### IPHONE-REPLAY-006 · Medium · Accessibility
- **Element:** range control. **State:** all sizes.
- **Now:** 31 pt high on both phones, and its text stays the same size at the largest text setting while everything around it grows.
- **Should be:** 44 pt finger area; labels that grow, or a menu at accessibility sizes.
- **Rule:** `theme.md` line 22 and rule 6; Apple, Accessibility, "Offer sufficiently sized controls".
- **Screenshot:** `small-many.png`, `large-ax.png`. **Source:** `RLV:305-314`.
- **Fix:** `.controlSize(.large)` or a 44 pt frame on touch; `.pickerStyle(.menu)` when `isAccessibilitySize`.

### IPHONE-REPLAY-007 · Medium · Feedback
- **Element:** the song row that is playing. **State:** playing.
- **Steps:** tap a top song.
- **Now:** the row does not change; only the player shows what plays.
- **Should be:** `rowTitleActive` weight and the accent on the name or in place of the rank.
- **Rule:** `theme.md` line 14 (accent) with `RushTheme.rowTitleActive`; Apple, Lists and tables, "Provide appropriate feedback when people select a list item".
- **Screenshot:** `small-playing-tint.png`. **Source:** `RLV:446-485`.
- **Fix:** compare `entry.key` with the current track's id and pass an `isPlaying` flag to `replayRow`.

### IPHONE-REPLAY-008 · Medium · Accessibility
- **Element:** secondary text and card edges. **State:** Increase Contrast on.
- **Now:** unchanged: secondary text `#8E8E93` on `#19191B`, 5.38:1; card edge still 9 % white. The floating controls do get a stronger edge.
- **Should be:** a lighter secondary text and a stronger edge (`strongHairline`, 18 %) when contrast is raised.
- **Rule:** `theme.md` rule 9.
- **Screenshot:** `small-contrast-rt-rm.png`. **Source:** `RLV:14-18`, `Sources/KresUI/Shared/Theme/RushTheme.swift` (`secondaryText`).
- **Fix:** read `colorSchemeContrast` in the card, and offer a high-contrast value for `secondaryText`.

### IPHONE-REPLAY-009 · Medium · Accessibility
- **Element:** "Replay", "Top Songs", "Top Artists", and the figure cards.
- **Now:** the headings are plain text in the accessibility tree, while Home's "Song mixes" is a Heading. Each figure and its label are two separate elements, and the tree lists all labels before the figures.
- **Should be:** header trait on the three headings; each card one element, such as "Minutes listened, 23,154".
- **Rule:** Apple, VoiceOver (local copy `voiceover.md`).
- **Source:** `RLV:296`, `RLV:361`, `RLV:381`, `RLV:417-432`.
- **Fix:** `.accessibilityAddTraits(.isHeader)`; `.accessibilityElement(children: .combine)` on `statCard`. VoiceOver itself was not run.

### IPHONE-REPLAY-010 · Low · Copy
- **Element:** minutes for short listening. **State:** one play of 39 seconds (real data).
- **Now:** "Minutes listened 0" and "1× · 0 min", although the play counted.
- **Should be:** "<1 min" in rows and "<1" in the card while the total is above zero.
- **Rule:** `design:ux-copy`, clear; a counted play that lasted 0 minutes reads as an error.
- **Screenshot:** `small-default.png`. **Source:** `RLV:354`, `RLV:477`; whole minutes come from `rust/crates/kres-stats/src/lib.rs` (`total_ms / 60_000`).
- **Fix:** format from milliseconds in one shared helper.

### IPHONE-REPLAY-011 · Low · Copy
- **Element:** share card units. **State:** one play.
- **Now:** "1 plays". One minute would read "1 minutes" (from code).
- **Should be:** "1 play", "1 minute".
- **Rule:** Apple, Writing.
- **Screenshot:** `small-share-cover.png`. **Source:** `RSS:39-40`.
- **Fix:** plural variants in the string catalog, or `^[…](inflect: true)`.

### IPHONE-REPLAY-012 · Low · Hierarchy
- **Element:** Done in the Share Replay sheet.
- **Now:** Done is the only accent button; Share… and Copy are plain.
- **Should be:** the accent on Share…, Done plain.
- **Rule:** `theme.md` line 21, "accent only for the main action"; Apple, Buttons, prominent style "for the most likely action in a view".
- **Screenshot:** `large-share.png`. **Source:** `RSS:109-113`.
- **Fix:** `.rush` for Done, `.rushProminent` for the `ShareLink`.

### IPHONE-REPLAY-013 · Low · Theme match
- **Element:** page margins, row separators, card edges.
- **Now:** margin 28 (Home and Search use 24); separator `#1E1E20` on `#19191B`, hardly visible; card edge 9 % white.
- **Should be:** `RushTheme.pageGutter` 24; `RushTheme.hairline`, 12 % at 0.5 pt, for both lines.
- **Rule:** `theme.md` lines 12 and 17.
- **Screenshot:** `small-many-rows.png`. **Source:** `RLV:405`, `RLV:374`, `RLV:391`, `RLV:17`.
- **Fix:** use the tokens; replace the dimmed `Divider` with `RushHairline`.

### IPHONE-REPLAY-014 · Low · Typography
- **Element:** song and artist names; "Top Songs" and "Top Artists".
- **Now:** names are `.kres(13)`, which is `.subheadline` on touch; section headings are `.kres(14)` semibold at 88 % white.
- **Should be:** `RushTheme.rowTitle` and `rowSubtitle` for names; `RushTheme.sectionTitle()` for headings, as "Song mixes" on Home looks.
- **Rule:** `Sources/KresUI/Shared/Theme/RushTheme.swift`: "Song names are the text people read most, so on a touch screen they get the full reading size."
- **Screenshot:** `small-many.png`. **Source:** `RLV:361-363`, `RLV:381-383`, `RLV:464`.
- **Fix:** use the tokens. Do 003 in the same change, because larger names need the room.

### IPHONE-REPLAY-015 · Low · Feedback
- **Element:** song and artist rows. **State:** pressed.
- **Now:** scale 0.99 and opacity 0.92; the name goes from `#FFFFFF` to `#EDEDED` and the row's background does not change.
- **Should be:** a fill behind the pressed row (`insetFill`, 6 % white).
- **Rule:** Apple, Buttons, "Always include a press state for a custom button"; `theme.md` line 20 names 0.97.
- **Screenshot:** `large-row-pressed.png` (second row). **Source:** `RLV:451`.
- **Fix:** keep the small scale for a full-width row, add the fill while pressed.

## Bugs

### IPHONE-REPLAY-BUG-001 · Medium · Artists figure stops at 20
- **Steps:** open Replay with 28 different artists in the range *(test data)*.
- **Expected:** 28. **Actual:** 20.
- **Source:** `RLV:355`, `RLV:409`.
- **Likely cause:** the figure counts `summary.topArtists`, which is cut to `limit: 20`. The summary needs its own artist total.

### IPHONE-REPLAY-BUG-002 · Medium · A top artist opens Search, not the artist
- **Steps:** tap "Maithai Jaitawan" under Top Artists (real data).
- **Expected:** the artist's page. **Actual:** the Search page with the name typed in; the top result was a song.
- **Source:** `RLV:388`, `Sources/KresUI/State/AppState.swift:930-935`.
- **Likely cause:** the history keeps no artist id, and `openArtist(id: nil…)` falls back to a search. The code comment says "looked up by name", so this may be a known limit; if it stays, the row should say that it searches.

### IPHONE-REPLAY-BUG-003 · Low · Songs not from YouTube look playable and do nothing
- **Steps:** tap a song whose id is not 11 characters long *(test data: a local file)*.
- **Expected:** it plays, or the row looks unavailable. **Actual:** no response; the row looks like its neighbours.
- **Source:** `RLV:366-372`, `RLV:436`.
- **Likely cause:** `replayTrack` returns nil and the row is drawn without a button and without a different look.

## Measurements
| Text | Colours | Ratio |
|---|---|---|
| Subtitle on the page | `#8E8E93` on `#0B0B0D` | 6.03:1 |
| Card label, rank, count | `#8E8E93` on `#19191B` | 5.38:1 |
| Card label over a blue cover's tint | `#8E8E93` on `#1F232D` | 4.82:1 |
| Card label over a brown cover's tint | `#8E8E93` on `#30221E` | 4.69:1 |
| Figures | `#FFFFFF` on `#19191B` | 17.56:1 |

Corners: cards 14 pt continuous (`RLV:14`), share preview 14 pt continuous. The proposed `RushRadius.card` is 12.

## Modes
- System light mode: the page stays dark, as intended (small phone was in light mode throughout; large phone checked once).
- Reduce Motion, Reduce Transparency and Increase Contrast were switched on together on the small phone only, not one by one.
- Largest text: both phones; rows and share sheet on the small phone only.
- All settings were put back and both simulators shut down.

## Not tested
- Signed-in state.
- Frame rate: needs device check.
- VoiceOver running; only the accessibility tree was read.
- Loading and error states: the data is local and no loading or error view appeared.
- Copy and its "Copied" state; every action inside the system share sheet.
- Tapping back to 30 days and Cover.
- Reduce Motion, Reduce Transparency and Increase Contrast one by one, on the large phone, and in the share sheet.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
