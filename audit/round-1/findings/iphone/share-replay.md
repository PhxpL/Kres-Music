# Share Replay, iPhone, Round 1

Device: iPhone 18 Pro simulator `216BDFA8-020A-417F-9678-2951915166AF`, 402 x 874 pt, signed out. Build `r1.app`.
Reached by: three-line button > Replay > Share….
Screenshots: `audit/round-1/screenshots/iphone/share-replay/`. Points = tap-space pixels / 1.793.

**Result: FAIL.** Lowest score 3.

| Item | Score | Evidence |
|---|---|---|
| Theme | 4 | Panel `#161619`, accent only on Done, capsule buttons. Gutter is 20 pt, not 24 |
| Layout | 3 | 87 pt empty above the title, 117 pt empty below the buttons, three different content widths |
| Hierarchy | 3 | Card leads and Done is clear, but the title and exit sit where a sheet toolbar should be |
| Type | 3 | Sheet text stops growing at accessibility1; "Share…" shrinks below its neighbours |
| Consistency | 3 | No top toolbar; preview 264 pt, picker 300 pt, button row 362 pt |
| Feedback | 4 | Copy shows "Copied" with a check, then reverts; picker redraws the card |
| Accessibility | 3 | Card is read as loose texts and two unnamed images; text size capped |
| Motion | 4 | System sheet and segmented control only; no custom animation in the sheet. Frame rate: needs device check |
| Apple design | 3 | `sheets.md`: Done belongs at the top trailing edge and needs a companion or should be Close |

## Controls used

| Control | Result |
|---|---|
| Share… on Replay | Sheet opens at the large detent (`01-sheet-cover.png`) |
| Replay range "All time", then Share… | Card title "My music" (`07-all-time.png`) |
| Replay range "7 days", then Share… | Card title "My week in music" (`08-7-days.png`); 30 days gives "My month in music" |
| Background: Cover | Blurred cover backdrop |
| Background: Color | Flat brown backdrop (`02-sheet-color.png`) |
| Background: Dark | Near-black backdrop (`03-sheet-dark.png`) |
| Copy | Label becomes "Copied", reverts; simulator pasteboard holds an image (`05-copied.png`, `06-copy-reverted.png`) |
| Share… in sheet | System share sheet opens with the card and title; dismissed, nothing chosen (`04-system-share.png`) |
| Done | Sheet closes |
| Swipe down | Sheet closes |

Modes: largest text (`09-largest-text.png`), Increase Contrast (`10-increase-contrast.png`: only the segmented control changes;
text stays readable), system light (`11-system-light.png`: stays dark, expected), Reduce Motion and Reduce Transparency
(`12-reduce-motion-transparency.png`: set with `defaults write` and an app relaunch, no visible difference; that the
simulator honoured them is not proven). All settings put back. Thai song titles on the card draw without clipping.

Contrast sampled: white on the backdrop 8.9:1 and 9.3:1 (Cover, upper and middle), 5.8:1 (Cover, lower), 7.8:1 (Color),
19.4:1 (Dark).

## Not executed

- Choosing a destination or "Save Image" in the system share sheet: nothing may be saved or sent.
- Empty state: the sheet cannot open with no plays (Share… is disabled by code). Not reached, as history must not be cleared.
- One play or one minute, offline first load: not reproduced, read from code.
- Pressed state: not captured.
- VoiceOver running for real: not done; accessibility tree read instead.
- Signed-in state: not tested: signed-in state.
- Other iPhone sizes: not tested, by the user's order.
- Frame rate: needs device check.

## Findings

### IPHONE-SHARE-REPLAY-001 (Medium, Apple design)
- Element: title "Share Replay" and "Done". Size/mode/state: all.
- Steps: Replay > Share….
- Now: title is a plain left-aligned text in the body. The only dismiss button, "Done", is at the bottom right. Nothing is confirmed or saved by it.
- Should be: a sheet toolbar (`NavigationStack`), inline title centred, a Close (`xmark`) button at the top. Copy and Share… stay at the bottom.
- Rule: `sheets.md` "Platform considerations > Mobile" (button placement) and "Best practices" (Done needs an alternative).
- Screenshot: `01-sheet-cover.png`. Source: `Shared/Sharing/ReplayShareSheet.swift:98`, `:111`.
- Fix: on touch, wrap in `NavigationStack` with `.navigationTitle` and `.toolbar`; keep the Mac row as it is.

### IPHONE-SHARE-REPLAY-002 (Medium, layout)
- Element: whole sheet column. Size/mode/state: standard text.
- Now: the column floats in the middle of a full-height sheet. Sheet top at y 62 pt, title at y 150 pt; buttons end at y 757 pt of 874.
- Should be: title at the top of the sheet, actions pinned to the bottom safe area, preview taking the space between.
- Rule: `layout.md` (place items to convey importance, align to the top and leading side); `theme.md` metrics.
- Screenshot: `01-sheet-cover.png`. Source: `ReplayShareSheet.swift:97`, `:101`, `:117`.
- Fix: on touch, top-align and let `CardPreview` fit the available height instead of the fixed 300 x 470.

### IPHONE-SHARE-REPLAY-003 (Low, layout)
- Element: preview, picker, button row.
- Now: preview x 69 to 333 pt (264 wide), picker x 51 to 351 pt (300), button row x 20 to 382 pt (362). Gutter 20 pt.
- Should be: picker and button row on one shared width, gutter 24 pt.
- Rule: `theme.md` "Metrics | gutter 24".
- Screenshot: `01-sheet-cover.png`. Source: `ReplayShareSheet.swift:101`, `:106`, `:116`.
- Fix: `.padding(24)`; picker `.frame(maxWidth: .infinity)` on touch.

### IPHONE-SHARE-REPLAY-004 (High, accessibility)
- Element: all sheet text. Size/mode/state: `accessibility-extra-extra-extra-large`.
- Now: the sheet is capped at `.accessibility1`. About 117 pt stays empty below the buttons at standard size, and space remains at the largest size.
- Should be: text follows the person's size; the column scrolls and the button row wraps when it no longer fits.
- Rule: `accessibility.md` (let people enlarge text, at least 200 percent); `typography.md` Dynamic Type.
- Screenshot: `09-largest-text.png`. Source: `Mobile/MobileWindowViews.swift:62` (shared by every sheet that calls `sheetSize`).
- Fix: put the sheet in a `ScrollView`, use `ViewThatFits` to stack the buttons, then raise the cap.

### IPHONE-SHARE-REPLAY-005 (Low, type)
- Element: "Share…" button. Size/mode/state: largest text.
- Now: the label is scaled down (`minimumScaleFactor` 0.6), visibly smaller than "Copy" and "Done" beside it.
- Should be: the same text size in all three; stack the buttons when they do not fit.
- Rule: `typography.md` (keep the hierarchy at larger sizes).
- Screenshot: `09-largest-text.png`. Source: `Shared/Theme/RushButtonStyle.swift:52`, `ReplayShareSheet.swift:107`.
- Fix: `ViewThatFits(in: .horizontal)` around the button row.

### IPHONE-SHARE-REPLAY-006 (Medium, accessibility)
- Element: card preview.
- Now: the accessibility tree exposes about 27 separate items inside the picture ("1", "12", "minutes", …) and two images with no label (cover, app icon).
- Should be: one element, role image, with a label that sums up the card (title, minutes, plays, top song, top artist).
- Rule: `voiceover.md` (describe meaningful images, group related elements).
- Screenshot: `01-sheet-cover.png`. Source: `ReplayShareSheet.swift:101`, `:8-49`.
- Fix: `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(…)`, `.accessibilityAddTraits(.isImage)` on the `CardPreview`.

### IPHONE-SHARE-REPLAY-007 (Low, theme)
- Element: card preview edge. Size/mode/state: Background "Dark".
- Now: card `#0d0d0f` on sheet `#161619`, 1.08:1; the lower edge of the card cannot be made out.
- Should be: 0.5 pt hairline, white 12 %, on the preview (not in the exported image).
- Rule: `theme.md` "Hairline | 0.5 pt, white 12 %".
- Screenshot: `03-sheet-dark.png`. Source: `Shared/Sharing/CardExport.swift:134`.
- Fix: `.overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(…))` in `CardPreview`.

### IPHONE-SHARE-REPLAY-008 (Low, wording)
- Element: card units. State: exactly one play or one minute. From code, not reproduced.
- Now: fixed strings "minutes" and "plays" under the number, so "1 plays", "1 minutes".
- Should be: plural-aware strings ("1 play", "1 minute").
- Rule: `writing.md` (clear, correct wording).
- Screenshot: `01-sheet-cover.png` (the element). Source: `ReplayShareSheet.swift:35-36`, `:58`.
- Fix: plural variations in the string catalog, keyed on the count.

### IPHONE-SHARE-REPLAY-009 (Low, wording)
- Element: card title. State: range "All time".
- Now: "My music". It does not say which period, unlike "My week in music" and "My month in music".
- Should be: "My all-time music".
- Rule: `writing.md` (say what it is); `design:ux-copy` consistency.
- Screenshot: `07-all-time.png`. Source: `Shared/Screens/RustLibraryViews.swift:290`.
- Fix: change the string and its translations.

## Bugs

### Card can be copied or shared before its backdrop is drawn
- Severity: Low. **From code, not reproduced.**
- Steps: open Share Replay on a slow connection; tap Copy before the cover arrives.
- Expected: the actions wait, or the card has a fallback backdrop.
- Actual (read from code): `backdrop` stays nil until the cover and palette requests return, so the card is drawn over an empty image while Copy and Share… are enabled.
- `Shared/Sharing/ReplayShareSheet.swift:121-139`.
- Likely cause: `drawBackdrop()` is called only after both network awaits. Draw once with the app palette first.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`. `apple-liquid-glass` and `liquid-glass` not called: the sheet has no glass of its own.
