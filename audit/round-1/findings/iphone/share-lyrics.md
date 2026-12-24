# iPhone, Round 1: Share Lyrics

Device: iPhone 18 Pro simulator, iOS 27.3 (`1ABAA0ED-EB30-4DB9-94FA-4A50571D74D0`), 402×874 pt, build `r1.app`, signed out.
Songs: "We Are Never Ever Getting Back Together" (long title), "ยิ้มอันตราย" (Thai lyrics).
Sizes are in points (accessibility-tree value ÷ 1.794). Screenshots are in `../../screenshots/iphone/share-lyrics/`.

**Verdict: FAIL** (lowest score 2).

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Sheet is `#161619`; the accent sits on Done, not on the main action (004) |
| Layout | 3 | No grabber, Done bottom right (005); at the largest text size the list is about 184 pt high (001) |
| Hierarchy | 3 | Done is the only filled button, Copy and Share… look secondary (004) |
| Type | 3 | "Share…" is cut to "Shar…" (001); choosing a line changes its weight and rewraps it (006) |
| Consistency | 3 | Preview radius 14, list 12/8, own shadow and white opacities (009); no grabber unlike Song Info (005) |
| Feedback | 4 | Fill, weight and preview follow each tap; Copy turns to "Copied" |
| Accessibility | 2 | Lines 37 pt, segments 32 pt (002, 003); preview read as loose elements (007); truncation (001) |
| Motion | 4 | System sheet and segmented controls; preview changes are not animated (013). Frame rate: needs device check |
| Apple design | 3 | Sheet and target-size guidance missed (002, 003, 005) |

## Controls used

| Control | Result |
|---|---|
| Share Lyrics button in the lyrics footer | Sheet opens with the current line chosen |
| Line menu "Share This Line…" (long press) | Sheet opens with that line chosen and in view |
| Lyric lines: add neighbours up to 4 | Added; preview follows |
| Lyric lines: 5th neighbour | First line drops with no message (010) |
| Lyric lines: far line | Selection starts again with that line |
| Lyric lines: tap a chosen edge line | It leaves the selection |
| List scroll | Scrolls |
| Square, Story | Preview changes shape |
| Cover, Color, Dark | Preview changes background |
| Copy | "Copied" with a check, back to "Copy" afterwards; pasting not tested |
| Share… | System share sheet opens with a thumbnail; closed without choosing. Nothing had changed about 1.6 s after the first tap: needs device check |
| Done | Sheet closes |
| Swipe down | Sheet closes |

Modes: largest text size (the sheet stops at accessibility1), Increase Contrast, system light (app stays dark), Reduce Motion and Reduce Transparency (set with `defaults write` and an app relaunch; the effect was not confirmed independently; no difference seen in this sheet). All settings were put back.

Not executed: Save Image… and Save Clip… (not shown on iPhone, see Bugs); clip progress, Cancel and error states (unreachable); choosing a share destination (nothing may be shared); no-lyrics, loading and unsynced-lyrics states (the entry button exists only with lyrics, and no unsynced song was reached); pressed state (not captured); VoiceOver running; signed-in state: not tested; other iPhone sizes; frame rate (needs device check). The screen has no text fields, so the form tests do not apply.

## Findings

### IPHONE-SHARE-LYRICS-001
- Severity: High. Category: accessibility, layout.
- Element: footer buttons, line list. Size/mode/state: largest text size (clamped to accessibility1).
- Steps: set the largest text size, open Share Lyrics.
- Now: "Share…" shows as "Shar…"; preview stays 260 pt; the list shrinks to about 184 pt (from about 268 pt) and shows about two lines. Only the list scrolls.
- Should be: every label whole; preview and lines scroll together, or the preview shrinks.
- Rule: `theme.md` Apple rules 6 and 9; `typography.md`, Dynamic Type (minimise truncation).
- Screenshot: `04-axxxl.png`, `05-axxxl-reopened.png`.
- Source: `Sources/KresUI/Shared/Sharing/LyricShareSheet.swift:48-51`, `:155-175`; `Sources/KresUI/Mobile/MobileWindowViews.swift:62`.
- Fix: at accessibility sizes put preview and list in one `ScrollView` and stack the footer buttons (`ViewThatFits`).

### IPHONE-SHARE-LYRICS-002
- Severity: Medium. Category: target size.
- Element: lyric line rows. Size/mode/state: default.
- Steps: open the sheet, inspect the rows.
- Now: one-line rows are 37 pt high, 1 pt to 2 pt apart.
- Should be: at least 44 pt.
- Rule: `theme.md` "Finger area: 44 pt on touch"; `buttons.md`, Best practices.
- Screenshot: `01-default.png`.
- Source: `LyricShareSheet.swift:139`.
- Fix: `.frame(minHeight: 44)` on the row label on touch.

### IPHONE-SHARE-LYRICS-003
- Severity: Medium. Category: target size.
- Element: Square/Story and Cover/Color/Dark. Size/mode/state: default.
- Steps: open the sheet, inspect the segments.
- Now: 32 pt high (frames 57 units).
- Should be: 44 pt finger area; the drawing may stay smaller.
- Rule: `theme.md` "Finger area"; `accessibility.md`, Mobility (default 44×44 pt).
- Screenshot: `01-default.png`.
- Source: `LyricShareSheet.swift:84-91`.
- Fix: use a large control size on touch, or an own segmented control with a 44 pt hit area.

### IPHONE-SHARE-LYRICS-004
- Severity: Medium. Category: hierarchy, colour.
- Element: Done, Share…. Size/mode/state: default.
- Steps: open the sheet.
- Now: Done, which only closes, is the single accent-filled button (white on `#9d6c58`, 4.45:1 at 13 pt semibold, needs 4.5:1). Share… is a plain fill.
- Should be: Share… prominent; Done plain.
- Rule: `theme.md` "accent only for the main action"; `buttons.md`, Style.
- Screenshot: `01-default.png`.
- Source: `LyricShareSheet.swift:171-172`; `Sources/KresUI/Shared/Sharing/CardExport.swift:110-113`.
- Fix: move `.rushProminent` to the ShareLink on touch.

### IPHONE-SHARE-LYRICS-005
- Severity: Medium. Category: Apple design, consistency.
- Element: sheet chrome. Size/mode/state: default.
- Steps: open the sheet.
- Now: no grabber; the only close button is Done at the bottom right. Swipe down works but nothing shows it.
- Should be: `.presentationDragIndicator(.visible)`, as on Song Info, and the close button in the top trailing corner.
- Rule: `sheets.md`, Mobile (Done on the trailing edge of the top toolbar) and the grabber guidance for resizable sheets.
- Screenshot: `01-default.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:212-214` (compare `:221`); `LyricShareSheet.swift:171`.
- Fix: add the indicator; on touch put Done on the title row.

### IPHONE-SHARE-LYRICS-006
- Severity: Medium. Category: type, layout.
- Element: lyric line rows. Size/mode/state: default, choosing a line.
- Steps: choose lines up to "Then you come around again and say, "Baby".
- Now: chosen text turns semibold, wraps to two lines, and the row grows from 37 pt to 62 pt, pushing the rows below.
- Should be: row height the same chosen or not.
- Rule: judgment; `theme.md` asks no rule here. A list must not move under the finger.
- Screenshot: not saved separately; compare the rows in `01-default.png` (measured from the tree, 67 and 112 units).
- Source: `LyricShareSheet.swift:134`.
- Fix: keep one weight and show the choice with the fill and a checkmark.

### IPHONE-SHARE-LYRICS-007
- Severity: Medium. Category: accessibility presentation.
- Element: card preview. Size/mode/state: any.
- Steps: inspect the accessibility tree.
- Now: the preview exposes an unlabeled 18 pt image, title and artist about 6 pt high, every chosen line again, the app icon and "KresMusic" as separate elements.
- Should be: one element, label "Card preview" with the chosen lines as its value.
- Rule: `accessibility.md`, Vision (describe the interface for VoiceOver).
- Screenshot: `01-default.png`.
- Source: `LyricShareSheet.swift:82-84`.
- Fix: `.accessibilityElement(children: .ignore)` plus a label and value on `CardPreview`.

### IPHONE-SHARE-LYRICS-008
- Severity: Low. Category: feedback, layout.
- Element: Copy / Copied. Size/mode/state: after Copy.
- Steps: tap Copy.
- Now: the button grows from 95 pt to 106 pt and Share… jumps 11 pt right, then back.
- Should be: constant width.
- Rule: judgment (stable layout during feedback).
- Screenshot: `01-default.png` shows the resting width; the Copied width is from the tree (191 against 170 units).
- Source: `CardExport.swift:94` (shared with Share Replay).
- Fix: reserve the width of the longer label.

### IPHONE-SHARE-LYRICS-009
- Severity: Low. Category: theme, corners, shadow.
- Element: preview card, line list. Size/mode/state: any.
- Steps: open the sheet.
- Now: preview radius 14 with shadow black 0.4, radius 14, y 6; list radius 12 with 6 pt padding around rows of radius 8; list fill white 0.04, idle text white 0.62.
- Should be: preview radius `card` 12; nested rows 12 − 6 = 6, or outer 14; fill white 0.03 or 0.06; idle text `#8E8E93` or white.
- Rule: `theme.md` Metrics, Inset, Text, proposed `RushRadius`; Apple rule 5.
- Screenshot: `01-default.png`.
- Source: `CardExport.swift:134-135`; `LyricShareSheet.swift:122-123`, `:135`, `:140`.
- Fix: use the tokens.

### IPHONE-SHARE-LYRICS-010
- Severity: Low. Category: wording.
- Element: subtitle. Size/mode/state: four lines chosen.
- Steps: choose four neighbouring lines, then the next one; or tap a far line.
- Now: "Pick up to four lines that follow each other." Nothing says the first line will drop, or that a far line starts again.
- Should be: for example "Tap neighboring lines, up to four." plus a count such as "4 of 4".
- Rule: judgment (say what a tap will do); `theme.md` sets no wording.
- Screenshot: `09-thai-four-square.png`.
- Source: `LyricShareSheet.swift:41`; `Sources/RushCore/Sharing/LyricSnippet.swift:24-38`.
- Fix: add the count under the subtitle.

### IPHONE-SHARE-LYRICS-011
- Severity: Low. Category: accessibility.
- Element: subtitle, lines, chosen fill. Size/mode/state: Increase Contrast.
- Steps: turn on Increase Contrast with the sheet open.
- Now: the app's own colours do not change (subtitle `#8e8e93` on `#161619`, 5.54:1; chosen fill `#4d3b36` against the list, about 1.7:1). Only the system segments change (white on `#7a7a81`, 4.26:1).
- Should be: a stronger chosen fill or an outline, and lighter secondary text.
- Rule: `theme.md` Apple rule 9; `accessibility.md`, Vision (higher contrast scheme with Increase Contrast).
- Screenshot: `06-increase-contrast.png`.
- Source: `LyricShareSheet.swift:135`, `:140`.
- Fix: read `colorSchemeContrast` and add an 18 % white stroke to chosen rows.

### IPHONE-SHARE-LYRICS-012
- Severity: Low. Category: type, layout.
- Element: song title on the exported card. Size/mode/state: long title, both shapes.
- Steps: share a line of "We Are Never Ever Getting Back Together".
- Now: one line, "We Are Never Ever Getting Back Toge…", also in the image that gets shared.
- Should be: up to two lines.
- Rule: judgment (the card is the product of this screen).
- Screenshot: `01-default.png`, `02-square-color.png`.
- Source: `Sources/KresUI/Shared/Sharing/LyricCard.swift:130`.
- Fix: `lineLimit(2)` for the title and take that height into `fontSize(for:in:)`. Also changes the Mac card.

### IPHONE-SHARE-LYRICS-013
- Severity: Low. Category: motion.
- Element: preview card and line fill. Size/mode/state: changing shape, background or lines.
- Steps: tap Square, then Story.
- Now: no animation is written for these changes (read from source; a still screenshot cannot prove it).
- Should be: `RushMotion` ui (0.38/0.86), none with Reduce Motion.
- Rule: `theme.md` Motion.
- Screenshot: `02-square-color.png` (end state).
- Source: `LyricShareSheet.swift:82-91`, `:131`.
- Fix: animate on `format` and `snippet`.

## Bugs

### IPHONE-SHARE-LYRICS-B01: no way to make a clip on iPhone
- Severity: High.
- Steps: open Share Lyrics on a song with timed lyrics.
- Expected: a clip can be made; the mobile spec lists "Lyric cards and clips" as Yes for iPhone and iPad (`docs/superpowers/specs/2026-12-23-mobile-apps-design.md:207`).
- Actual: only Copy, Share… and Done. No Save Clip.
- File: `LyricShareSheet.swift:159-163`; `Sources/KresUI/Mobile/MobileWindowViews.swift:22-30`.
- Likely cause (from code): the button is inside `if FilePanel.isAvailable`, which is `false` on a phone, and no share path exists for the movie.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
(The sheet has no glass of its own; the only glass near it is the system share sheet.)
