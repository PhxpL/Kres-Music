# iPhone, Share Lyrics, Round 1

**Result: FAIL.** Lowest score 2. Build `r1.app`. Date 2026-12-24.

Tested on `KresAudit small` only (750 × 1334 px, 375 × 667 pt, 2x). All frames below are points.
**The large iPhone was not tested.** The desktop app asked the user for access to `KresAudit large` and got no answer,
so it was not driven or captured. It was booted, the app was installed and launched, and it was shut down again.

Songs used: Queen "Bohemian Rhapsody" (cover missing) and bodyslam "แสงสุดท้าย" (real cover, mostly light, Thai lines).
Screenshots are in `audit/round-1/screenshots/iphone/share-lyrics/`.

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Sheet samples as `#161619` (`elevatedSurface`), secondary text `#8E8E93`, buttons are the shared `.rush` styles |
| 2 | Layout | 3 | The line list, the main control, gets 136 of 667 pt and shows 3 rows (001) |
| 3 | Hierarchy | 3 | The only accent button is Done, not Share (003) |
| 4 | Typography | 4 | Text styles, clear steps; smallest text in the sheet's own interface is Footnote. Text inside the preview is a scaled picture |
| 5 | Consistency | 4 | Same buttons and card styles as the theme; row and container corners do not nest exactly (008) |
| 6 | Feedback | 3 | Copy confirms with "Copied", but a tap that throws away a selection of lines says nothing (006) |
| 7 | States | 4 | Normal, selected, pressed and copied are all distinct |
| 8 | Usability | 3 | Long scrolling through a 3-row window, and a middle tap resets the choice (001, 006) |
| 9 | Accessibility | 2 | Rows 37.5 pt high; at the largest text the list is 53.5 pt high and labels are cut; pickers have no name (002, 004, 005) |
| 10 | Responsive | 2 | Breaks at the largest text size on the small phone (002). Large phone not tested |
| 11 | Copy | 3 | The button that opens the sheet promises a clip that iPhone does not offer (007) |
| 12 | Motion and performance | 4 | Reduce Motion removes the 0.97 press scale. Frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 4 | Solid sheet, no glass on glass; system segmented controls, share sheet and swipe to close |

## Controls used

| Control | Result |
|---|---|
| Share Lyrics button in the lyrics footer | Opens the sheet on the current line |
| Line, next to the choice | Joins it; tried up to 4 lines |
| Line, a fifth in a row | Joins, and the first line leaves; always 4 at most |
| Line, inside a choice of 4 | Choice becomes that line alone (006) |
| Line, held down | Text dims while pressed, no fill (`small-10-row-pressed.png`) |
| Line list, scrolled to both ends | Works; the last line can be reached |
| Square, Story | Card changes shape, choice of lines kept |
| Cover, Color, Dark | Background changes; tried in the Square shape |
| Copy | Label becomes "Copied" with a tick, then returns; the simulator's clipboard held an image |
| Copy, held down | Fill gets lighter |
| Share… | Opens the system share sheet with a preview and the name "Bohemian Rhapsody – Queen"; closed again |
| Done | Closes the sheet, player unchanged |
| Swipe down on the sheet | Closes the sheet |

Not executed:
- Every target inside the system share sheet, Save Image included: the brief forbids sharing and saving.
- Save Image…, Save Clip… and Cancel of the app: not drawn on iPhone, because `FilePanel.isAvailable` is `false`
  (`Sources/KresUI/Mobile/MobileWindowViews.swift:24`).
- Forms: the sheet has no text field. Thai was tested through a song's lyrics; a very long line was not found or tested.

## Modes

| Mode | Result |
|---|---|
| Largest text (AX5; the sheet stops at AX1) | Fails, see 002 and 005 |
| Increase Contrast | The system segmented controls get lighter; no visible change in the app's own text, list or buttons. Sheet text already passes: subtitle 5.54:1, unselected line 7.08:1, selected line 10.6:1 |
| System light mode | No pixel differs below the status bar |
| Reduce Motion | Press scale is off: the left edge of Copy stays at 20 pt while held |
| Reduce Transparency | Setting written before the app was launched; sheet looks the same. Not confirmed that the app received the setting |

All settings were put back.

## Findings

### IPHONE-SHARE-LYRICS-001
- **Severity:** Medium. **Category:** layout, usability.
- **Element:** the list of lines.
- **Where:** small phone, normal text, all states.
- **Steps:** play a song, open the full-screen player, Lyrics, Share Lyrics.
- **Now:** the preview area is fixed at 250 × 260 pt and the two pickers add 86 pt with their gaps. The list keeps
  136 pt: 3 whole rows. Four lines can be chosen, so a full choice never fits in view.
- **Should be:** at least 4 rows of 44 pt and their gaps visible, about 194 pt, by letting the preview shrink to about 200 pt.
- **Rule:** Apple, Layout: give essential content enough space. The sheet's own text says "Pick up to four lines".
- **Screenshot:** `small-01-open.png`, `small-02-fifth-line.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:48-52`, `:80`.
- **Fix:** in the compact branch take the preview height from the height available (for example 200 pt under 700 pt),
  and give `lineList` a minimum height.

### IPHONE-SHARE-LYRICS-002
- **Severity:** High. **Category:** accessibility, responsive.
- **Element:** the list of lines at large text.
- **Where:** small phone, largest text size.
- **Steps:** open the sheet, set the text size to the largest.
- **Now:** the list is 53.5 pt high and shows one line of text. A lyric that wraps is 89.5 pt high, so it cannot be
  seen whole. The chosen line was out of view, so nothing in the list showed what was selected.
- **Should be:** at least two whole rows visible, with the chosen line in view.
- **Rule:** `theme.md` Apple rule 6; Apple, Typography, Supporting Dynamic Type: keep content usable at large sizes.
- **Screenshot:** `small-05-largest-text.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:36-66`.
- **Fix:** at accessibility sizes put header, preview, pickers and lines in one scroll view and keep only the footer
  fixed. Scroll to the choice again when the text size changes.

### IPHONE-SHARE-LYRICS-003
- **Severity:** Medium. **Category:** hierarchy.
- **Element:** Done and Share….
- **Where:** all states.
- **Now:** Done has the accent fill (`#E1445A` with the default accent). Share…, the reason the sheet exists, is a
  grey capsule, the same as Copy.
- **Should be:** Share… with `.rushProminent`; Done with the standard style, or a close button at the top.
- **Rule:** `theme.md`, Buttons: "accent only for the main action"; Apple rule 3; Apple, Sheets, iOS: the Done button
  belongs on the trailing edge of the top toolbar.
- **Screenshot:** `small-01-open.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:171-172`, `Sources/KresUI/Shared/Sharing/CardExport.swift:111`.
- **Fix:** move the prominent style from Done to the `ShareLink`. `CardButtons` is also used by Share Replay, so
  change both sheets together.

### IPHONE-SHARE-LYRICS-004
- **Severity:** Medium. **Category:** accessibility, target size.
- **Element:** rows of the list; segments of the two pickers.
- **Where:** normal text.
- **Now:** a row is 323 × 37.5 pt with a 2 pt gap. A segment is 32 pt high (system control).
- **Should be:** rows at least 44 pt high. The system segmented control may stay as it is.
- **Rule:** `theme.md`, Finger area: 44 pt on touch; Apple rule 6.
- **Screenshot:** `small-01-open.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:137-141`.
- **Fix:** add `.frame(minHeight: TouchDesign.fingerSize)` to the row on touch.

### IPHONE-SHARE-LYRICS-005
- **Severity:** Medium. **Category:** accessibility.
- **Element:** Copy and Share… at large text; names for VoiceOver.
- **Where:** largest text size for the labels; every size for VoiceOver.
- **Now:** (a) the labels are cut to "Co…" and "Sha…". (b) In the accessibility tree both pickers are groups without a
  name, although the code calls them "Shape" and "Background". (c) "Share Lyrics" is plain text, not a heading.
  (d) The preview is read as separate tiny pieces (cover, title, artist, each line, KresMusic), not as one picture.
- **Should be:** whole labels; pickers named Shape and Background; the title as a heading; one preview element such as
  "Card preview".
- **Rule:** Apple, VoiceOver and Typography; WCAG 1.3.1 and 4.1.2.
- **Screenshot:** `small-05-largest-text.png`; (b) to (d) were read from the accessibility tree, not heard in VoiceOver.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:39`, `:80-91`, `:157-174`; label cut by
  `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:51-52`.
- **Fix:** put the footer in two rows when it does not fit (`ViewThatFits`); add `.accessibilityLabel` to the pickers,
  `.accessibilityAddTraits(.isHeader)` to the title, and `.accessibilityElement(children: .ignore)` with a label to the preview.

### IPHONE-SHARE-LYRICS-006
- **Severity:** Low. **Category:** feedback, wording.
- **Element:** choosing lines.
- **Steps:** choose 4 lines, then tap the second one.
- **Now:** the other three lines are dropped at once. Nothing explains it and there is no undo. The rule is written in
  the code on purpose (`LyricSnippet.toggling`), so this is not listed as a bug.
- **Should be:** a person can tell what a tap will do. Say it in the subtitle, for example
  "Pick up to four lines in a row. Tap another line to start over."
- **Rule:** Apple, Feedback: help people understand the result of an action.
- **Screenshot:** `small-02-fifth-line.png` before, `small-03-copied.png` after.
- **Source:** `Sources/RushCore/Sharing/LyricSnippet.swift:33-37`, `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:41`.
- **Fix:** change the subtitle; "in a row" is also shorter than "that follow each other".

### IPHONE-SHARE-LYRICS-007
- **Severity:** Low. **Category:** copy.
- **Element:** the button that opens this sheet.
- **Now:** its VoiceOver name is "Share Lyrics as a Card or Clip". On iPhone the sheet has no clip.
- **Should be:** "Share Lyrics as a Card" where clips are not available.
- **Rule:** Apple, Writing: labels describe what the action does.
- **Source:** `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:248`; the clip is hidden at
  `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:159`.
- **Fix:** choose the text by `FilePanel.isAvailable`.

### IPHONE-SHARE-LYRICS-008
- **Severity:** Low. **Category:** corners, small layout shift.
- **Element:** list container and rows; Copy button.
- **Now:** (a) container radius 12, padding 6, row radius 8. (b) When Copy becomes "Copied" it grows from 95 to 106.5 pt
  and pushes Share… 11.5 pt to the right for 2 seconds.
- **Should be:** (a) row radius 6 (12 minus 6). (b) Share… stays in place.
- **Rule:** (a) `theme.md`, Proposed tokens: nested = outer minus padding; Apple rule 5.
  (b) Apple, Layout: keep controls in a stable place.
- **Screenshot:** `small-02-fifth-line.png`, `small-03-copied.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:121-123`, `:140`;
  `Sources/KresUI/Shared/Sharing/CardExport.swift:94`.
- **Fix:** row radius 6; give Copy the width of its longer label.

### IPHONE-SHARE-LYRICS-009
- **Severity:** Medium. **Category:** colour, contrast.
- **Element:** the artist's name on the card, Cover background, light covers.
- **Steps:** open the sheet for bodyslam "แสงสุดท้าย".
- **Now:** the darkened cover is `#737373` beside the header. White at 72 % on it is 3.29:1 by calculation. On the
  grey picture of the other song the sampled pair is 2.89:1. The card is exported like this.
- **Should be:** at least 4.5:1, as in the app.
- **Rule:** `theme.md` Apple rule 7. The name is 32 px on a 1080 px card, about 11 pt when the card fills this phone.
- **Screenshot:** `small-09-thai-light-cover.png`, `small-01-open.png`.
- **Source:** `Sources/KresUI/Shared/Sharing/LyricCard.swift:51`, `:128`.
- **Fix:** raise the black over the cover from 0.42 to about 0.60 for light covers, or draw the artist in white at 90 %
  together with a darker cover. Measure again with a white cover.

## Bugs

### Missing cover becomes YouTube's grey placeholder on the shared card
- **Severity:** Medium.
- **Steps:** search "Queen Bohemian Rhapsody Remastered 2011", Play Top Result, open the lyrics, Share Lyrics.
- **Expected:** the song's cover, or the card without a cover and the colour background, which the code already has.
- **Actual:** YouTube's grey "…" picture is the cover, and its blur is the background. Copy and Share… use the same card.
  The full-screen player shows the same picture.
- **Source:** `Sources/KresUI/Shared/Components/ImageCache.swift:171-173`.
- **Likely cause (from reading the code, not proven):** a missing preview is answered with 404 and a small grey
  picture. Line 185 rejects it, but the session uses the same `URLCache` (line 53), which may keep the answer. The next
  request returns the kept data at line 172 without looking at the status.
- **Screenshot:** `small-01-open.png`.

## Not tested
- Large iPhone (`97B8F0C9`): the access request was not answered.
- Signed-in state.
- Sharing or saving to any target.
- Frame rate: needs device check.
- VoiceOver speech; only the accessibility tree was read.
- Lyrics without timing, a very long line, a slow or failed cover download.
- That Reduce Transparency reached the app.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`.
