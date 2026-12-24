# iPhone, Replay: Round 1

Device: iPhone 18 Pro simulator (iOS 27.3), 402 x 874 pt, upright, signed out. App: `r1.app`.
Result: **FAIL** (lowest score 2).

`RLV` = `Sources/KresUI/Shared/Screens/RustLibraryViews.swift`, `RSS` = `Sources/KresUI/Shared/Sharing/ReplayShareSheet.swift`.
Screenshots are in `audit/round-1/screenshots/iphone/replay/`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| theme | 3 | Gutter 28 pt (theme 24), card fill white 6 % (theme `#161619`), hairline 9 % (12 %), Done uses the accent though it is not the main action |
| layout | 3 | Three stat values sit on two baselines; at the largest text the side capsule covers the last row |
| hierarchy | 3 | "Top Songs" is 20 pt from the block above and 20 pt from its own card |
| type | 2 | At the largest text the song and artist names cut to "ไม่ได้ตั้ง…" and "BLVCKH…" |
| consistency | 3 | Page edge and top inset differ from Home; "1 plays" on the card |
| feedback | 2 | Row press is a 0.99 scale only; no row shows that its song is playing |
| accessibility | 2 | VoiceOver order is all three stat labels, then all three values; no heading traits; rows truncate |
| motion | 4 | Range change is instant and page has only press scaling; frame rate: needs device check |
| Apple design | 3 | Sheet has its only dismiss button at the bottom and large empty bands; rows give no hint of what a tap does |

## Controls used

| Control | Result |
|---|---|
| 7 days | Selected; same data (one play, today) |
| 30 days | Default; selected again after All time |
| All time | Selected; same data |
| Share… (page) | Opens the Share Replay sheet. Disabled, dimmed, in the empty state |
| Top Songs row | Plays the song (0:05 of 3:56 seen), volume lowered. Held press gives no highlight |
| Top Artists row | Goes to Search with "BLVCKHEART" (by design, `AppState.swift:930`) |
| Sheet: Cover / Color / Dark | Preview changes for each |
| Sheet: Copy | Label becomes "Copied", returns after about 2 s |
| Sheet: Share… | System share sheet opens; closed without choosing anything |
| Sheet: Done | Closes the sheet |
| Sheet: swipe down | Closes the sheet |

States seen: data, empty, disabled Share, playing. The empty state was reached by moving `kres.db*` out of this simulator's app container, then putting the same files back.
Modes: largest text, Increase Contrast, Reduce Motion, Reduce Transparency, system light. All put back (text `large`, contrast disabled, appearance `light` as found, both Reduce settings off). The simulator volume was left lowered. Simulator shut down.

Not executed: signed-in state (not tested: signed-in state); choosing a share target or saving the image (safety rule); forms (the screen has none); long, special-character and no-results data (history holds one song); loading state (too short to capture); VoiceOver running for real; other device sizes; frame rate (needs device check).

## Findings

### IPHONE-REPLAY-001: Rows cut names at large text
- Severity: High. Category: type / accessibility.
- Element: Top Songs and Top Artists rows. Size/mode: `accessibility-extra-extra-extra-large`; also default size for a long title.
- Steps: set the largest text, open Replay, scroll to the end.
- Now: title shows 6 Thai characters ("ไม่ได้ตั้ง…"), artist "BLVCKHE…" / "BLVCKH…"; "1× · 0 min" keeps its full width. At default size the title is "ไม่ได้ตั้งตัว (Without Good…".
- Should be: at accessibility sizes, play count under the name and names on two or more lines; two lines for the title at default size.
- Rule: `typography.md` › Supporting Dynamic Type ("Keep text truncation to a minimum", stacked layout at large sizes).
- Screenshot: `08-axxxl-rows.png`, `01-default.png`.
- Source: `RLV:454-487` (`lineLimit(1)`, fixed `HStack`).
- Fix: use `AnyLayout` as the stat cards do; `lineLimit(textSize.isAccessibilitySize ? nil : 2)`.

### IPHONE-REPLAY-002: VoiceOver reads stat labels apart from their values
- Severity: High. Category: accessibility presentation.
- Element: Plays, Minutes listened, Artists cards. Size/mode: default.
- Steps: open Replay, read the accessibility tree.
- Now: separate texts in the order "Plays", "Minutes listened", "Artists", "1", "1", "0" (at the largest text, stacked, the order is correct but still two elements per card).
- Should be: one element per card, for example "Plays, 1".
- Rule: `voiceover.md` › Navigation ("Specify how elements are grouped, ordered, or linked").
- Screenshot: `01-default.png`.
- Source: `RLV:418-431`.
- Fix: `.accessibilityElement(children: .combine)` on each card.

### IPHONE-REPLAY-003: No heading traits
- Severity: Medium. Category: accessibility presentation.
- Element: "Replay", "Top Songs", "Top Artists".
- Now: plain StaticText. Home section titles carry the Header trait.
- Should be: `.accessibilityAddTraits(.isHeader)` on all three.
- Rule: `voiceover.md` › Descriptions ("Use titles and headings").
- Screenshot: `01-default.png`.
- Source: `RLV:294-303`, `:362`, `:382`.
- Fix: add the trait.

### IPHONE-REPLAY-004: Row press is nearly invisible
- Severity: Medium. Category: feedback.
- Element: song and artist rows. State: pressed.
- Now: `pressedScale: 0.99` (about 3 pt on a 346 pt row), no fill change.
- Should be: theme press 0.97, or a row highlight fill (white 6 %).
- Rule: `theme.md` line 20 "Press: scale 0.97 on pages and cards"; `lists-and-tables.md` › Best practices (feedback on selection).
- Screenshot: `05-row-pressed.png`.
- Source: `RLV:451`.
- Fix: pressed fill behind the row.

### IPHONE-REPLAY-005: Playing song is not marked
- Severity: Medium. Category: visual state.
- Element: Top Songs row. State: its song is playing.
- Now: row is identical before and during playback; only the player changes.
- Should be: accent title or a playing symbol in the rank column, plus the Selected trait.
- Rule: `lists-and-tables.md` › Best practices (show the selected item).
- Screenshot: `06-playing.png`.
- Source: `RLV:454-487`.
- Fix: compare `entry.key` with the current track id.

### IPHONE-REPLAY-006: Rows do not show what a tap does
- Severity: Low. Category: Apple design.
- Element: both lists.
- Now: rank, text and count only; a single row looks like a static card. One row plays, the other leaves the page for Search.
- Should be: artist row has a trailing chevron or search symbol; song row has a cover or play symbol.
- Rule: judgement; `lists-and-tables.md` › Style.
- Screenshot: `01-default.png`.
- Source: `RLV:364-395`, `:454-487`.
- Fix: add the trailing symbol.

### IPHONE-REPLAY-007: Stat values on different lines
- Severity: Medium. Category: layout.
- Element: three stat cards. Size: default.
- Now: "Minutes listened" wraps to two lines; its value is at y 365 pt, the others at 346 pt (19 pt apart).
- Should be: all three values on one baseline.
- Rule: `layout.md` › Visual hierarchy (alignment).
- Screenshot: `01-default.png`.
- Source: `RLV:418-431`.
- Fix: shorter label "Minutes", or pin the value to the bottom of the card.

### IPHONE-REPLAY-008: Section titles float between groups
- Severity: Medium. Category: hierarchy / spacing.
- Element: "Top Songs", "Top Artists".
- Now: 20 pt above and 20 pt below each title.
- Should be: about 24 pt above and 8 pt below, so the title belongs to its card.
- Rule: `layout.md` › Visual hierarchy (group related items).
- Screenshot: `01-default.png`.
- Source: `RLV:325` (one `spacing: 20` for all).
- Fix: wrap each title and card in a `VStack(spacing: 8)`.

### IPHONE-REPLAY-009: Page inset differs from Home
- Severity: Low. Category: theme / consistency.
- Element: whole page.
- Now: `.padding(28)`: left edge 28 pt, title centre y 176 pt. Home: 24 pt and 163 pt.
- Should be: `RushTheme.pageGutter` (24) at the sides, 16 on top.
- Rule: `theme.md` line 17 "gutter 24".
- Screenshot: `01-default.png`.
- Source: `RLV:405`; compare `HomeAndExploreViews.swift:31-32`.
- Fix: use the same insets as Home.

### IPHONE-REPLAY-010: Cards do not use theme surface values
- Severity: Low. Category: theme.
- Element: stat and list cards.
- Now: fill white 6 % (sampled `#19191B`), hairline white 9 %, radius 14 continuous.
- Should be: `elevatedSurface #161619`, hairline white 12 %, radius 12 (proposed `RushRadius.card`).
- Rule: `theme.md` lines 10 and 12, and "Proposed tokens".
- Screenshot: `01-default.png`.
- Source: `RLV:14-19`.
- Fix: use the theme tokens in `OpaqueContentCard` (shared with Downloads).

### IPHONE-REPLAY-011: Side capsule covers the last row
- Severity: Medium. Category: layout.
- Element: Top Artists row under the scrolled-state player capsule. Size: largest text (the only length that scrolls with this data).
- Steps: set the largest text, open Replay with a song loaded, scroll to the end.
- Now: capsule (x 12-64 pt, about 262 pt tall) hides the rank and the row's left edge, and the content cannot scroll further.
- Should be: the last row can scroll clear of the capsule. The capsule itself is not a finding.
- Rule: `layout.md` › Guides and safe areas.
- Screenshot: `08-axxxl-rows.png`.
- Source: `RLV:405-407`.
- Fix: add a bottom content margin equal to the capsule height while the player is shrunk.

### IPHONE-REPLAY-012: Secondary text ignores Increase Contrast
- Severity: Low. Category: accessibility / colour.
- Element: all grey text. Mode: Increase Contrast.
- Now: stays `#8E8E93`. Ratio 5.38:1 on a card by default; 4.52 to 5.19:1 on the cover-tinted page with Increase Contrast on. Hairlines also unchanged.
- Should be: a lighter secondary (about `#AEAEB2`) and stronger hairline (18 %) with the setting on.
- Rule: `accessibility.md` › Vision; `theme.md` "Must hold with ... Increase Contrast".
- Screenshot: `09-increase-contrast-light.png`.
- Source: `Sources/KresUI/Shared/Theme/RushTheme.swift:29-30`.
- Fix: make `secondaryText` follow `colorSchemeContrast`.

### IPHONE-REPLAY-013: Done is an accent button at the bottom
- Severity: Medium. Category: Apple design / theme.
- Element: Share Replay sheet buttons.
- Now: "Done" is the only accent-filled control, bottom trailing; the sheet's main action, "Share…", is grey. No close button at the top and no grabber.
- Should be: a neutral Close at the top of the sheet; the accent on "Share…".
- Rule: `theme.md` line 21 "accent only for the main action"; `sheets.md` › Mobile (iOS, iPadOS) (dismiss buttons in the top toolbar).
- Screenshot: `02-share-cover.png`.
- Source: `RSS:108-114`.
- Fix: move dismiss to a top bar; make Share prominent on touch.

### IPHONE-REPLAY-014: Sheet wastes height around a small preview
- Severity: Low. Category: layout.
- Element: Share Replay sheet.
- Now: content is centred; about 87 pt empty above the title and 117 pt below the buttons, while the preview is capped at 300 x 470 pt.
- Should be: title at the top with 20 pt inset and the preview using the free height, or a sheet no taller than its content.
- Rule: `layout.md` › Visual hierarchy.
- Screenshot: `02-share-cover.png`.
- Source: `RSS:96-117` (`CardPreview(... fitting: CGSize(width: 300, height: 470))`, `sheetSize(width: 480)`).
- Fix: size the preview from the space available.

### IPHONE-REPLAY-015: Preview card is read as loose fragments
- Severity: Low. Category: accessibility presentation.
- Element: card preview.
- Now: about 14 separate elements, including "0", "1", "minutes", "plays", two unlabelled images.
- Should be: one image element with a summary label.
- Rule: `voiceover.md` › Descriptions.
- Screenshot: `02-share-cover.png`.
- Source: `RSS:101`.
- Fix: `.accessibilityElement(children: .ignore)` with a label and the image trait.

### IPHONE-REPLAY-016: "1 plays", "0 min"
- Severity: Low. Category: wording.
- Element: share card figures and row count.
- Now: "1 plays" on the card; "0 min" / "0 minutes" after a counted play (a play counts from 30 s).
- Should be: "1 play" (plural variant); "<1 min" under one minute.
- Rule: `writing.md` › Best practices.
- Screenshot: `02-share-cover.png`, `01-default.png`.
- Source: `RSS:35-36`, `RLV:483`.
- Fix: plural rules in the string catalog; format short durations.

### IPHONE-REPLAY-017: "Share…" shrinks alone at large text
- Severity: Low. Category: type.
- Element: sheet button row. Mode: largest text.
- Now: "Share…" text is visibly smaller than "Copy" and "Done" beside it (`minimumScaleFactor(0.6)`).
- Should be: all three at one size; stack or wrap the row when they do not fit.
- Rule: `typography.md` › Supporting Dynamic Type.
- Screenshot: `12-axxxl-sheet.png`.
- Source: `RSS:108-114`, `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:52`.
- Fix: `ViewThatFits` with a vertical fallback.

## Bugs

| ID | Severity | Steps | Expected | Actual | Where | Likely cause |
|---|---|---|---|---|---|---|
| R-BUG-1 | Low | Open Replay with history, or change the range | Nothing, or a loading state, until data is read | From code, not observed: "No Replay Data Yet" is drawn while `summary` is still nil, and Share is disabled | `RLV:351-403` | The `else` branch covers both "not loaded" and "no plays" |

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`
