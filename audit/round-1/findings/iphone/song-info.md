# Song Info, iPhone, Round 1

Device: iPhone 18 Pro simulator (216BDFA8-020A-417F-9678-2951915166AF), iOS 27.3, app `r1.app`, signed out.
Screen: `Sources/KresUI/Shared/Player/TrackInfoSheet.swift`, presented by `Shared/RootSplitView.swift:215`.
Frames are in points (tree and screenshot values in the 721-wide tap space divided by 1.794). Colours are sampled
from the 1206 x 2622 screenshots. Screenshots are in `audit/round-1/screenshots/iphone/song-info/`.

## Scores: FAIL

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Accent, hairlines and fills follow the theme. The custom glass panel sits inside the system glass sheet (003). |
| Layout | 2 | 278 pt empty above and 276 pt below the content at large detent (004); no reflow at accessibility sizes (001, 002). |
| Hierarchy | 3 | Cover, title, artist, album read in order. The heading floats mid-sheet and the only accent goes to dismiss (004, 010). |
| Type | 2 | Button labels become "Cop..." and "Go t..." (001); title and album truncate at default size (005). |
| Consistency | 3 | Two button label sizes in one row (012); proportional and monospaced values mixed (009). |
| Feedback | 3 | Press state is visible (`04`). Copy Title shows no confirmation (007). |
| Accessibility | 2 | Truncation at accessibility sizes (001, 002); small text at 3.94 to 4.36:1 at medium detent (006). |
| Motion | 4 | System sheet, detents and swipe dismiss work; press uses the shared style. Frame rate and Reduce Motion look: needs device check. |
| Apple design | 2 | Glass on glass, no layout adaptation for large text (001 to 003). |

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Row "More Options" then "Song Info…" | Sheet opens at medium detent (`01`, `02`), idle and while playing |
| 2 | Sheet drag up | Expands to large detent (`03`) |
| 3 | Sheet grabber tap | Large back to medium ("Half screen") |
| 4 | Swipe down | Sheet closes |
| 5 | Copy Title | Simulator pasteboard got `ยิ้มอันตราย — PORZAX`; pressed state visible (`04`); no confirmation |
| 6 | Go to Artist | Sheet closes, artist page "PUN" opens (first artist of "PUN, THE TOYS") |
| 7 | Done | Sheet closes |

Also seen: idle song (only Track ID), playing song (Duration, Track ID, Audio Format, Stream Source, `05`), Thai text,
long Thai and Latin title (`10`), text size accessibility-extra-extra-extra-large (`06`, `07`, `11`), Increase Contrast
(`08`), system light appearance (`09`, stays dark), Reduce Transparency and Reduce Motion (`10`, set with
`defaults write com.apple.Accessibility` and an app relaunch, then deleted). Under Reduce Transparency the panel is
opaque `#161619`.

Settings restored: text size `large`, Increase Contrast `disabled`, appearance `light` (the value found at start).
The simulator volume was turned down before playing a song and left low. Simulator shut down.

Not executed:
- Signed-in state: not tested.
- Other entry points (player bar and full-screen player menus): they belong to other screens.
- Long press on a value to copy it (`.textSelection`): not tried.
- Loudness row: the songs played did not show it.
- VoiceOver running: needs device check. Only the accessibility tree was read.
- Loading, error, empty, disabled: the sheet has no such state.
- Other screen sizes: not tested, by order.
- Forms: the sheet has no input.

## Findings

### IPHONE-SONG-INFO-001 · High · Accessibility, type · action row
- Size/state: text size accessibility-extra-extra-extra-large, medium and large detent.
- Steps: open Song Info, set the largest text size.
- Now: "Copy Title" shows as "Cop..." and "Go to Artist" as "Go t...". The labels are also drawn smaller than "Done".
- Should be: full labels, with the buttons stacked or wrapped at accessibility sizes.
- Rule: `typography.md` › Supporting Dynamic Type ("Keep text truncation to a minimum", "Consider adjusting your layout").
- Screenshots: `06-medium-ax5.png`, `07-large-ax5.png`, `11-medium-ax5-long-title.png`.
- Source: `Shared/Player/TrackInfoSheet.swift:74-101`; `Shared/Theme/RushButtonStyle.swift:51-52` (`lineLimit(1)`, `minimumScaleFactor(0.6)`).
- Fix: `ViewThatFits` or `AnyLayout` that turns the row into a column when `dynamicTypeSize.isAccessibilitySize`.

### IPHONE-SONG-INFO-002 · High · Accessibility, layout · whole sheet
- Size/state: largest text size.
- Now: the content does not scroll. At medium detent the title frame starts at y 427 pt, inside the grabber frame
  (411 to 434 pt), and the cover is pushed up with it. "AAC · 132 kbps" is cut to "AAC · 132 k…". The sheet also caps
  its type at `accessibility1`, so it never reaches the size the user chose, and it still truncates below that cap.
- Should be: a scrolling body that keeps a top inset under the grabber, follows the chosen text size, and stacks
  label over value at accessibility sizes.
- Rule: `typography.md` › Supporting Dynamic Type; `theme.md` line 46.
- Screenshots: `06-medium-ax5.png`, `07-large-ax5.png`.
- Source: `TrackInfoSheet.swift:15-104, 118-130`; `Mobile/MobileWindowViews.swift:58-63` (`.dynamicTypeSize(...DynamicTypeSize.accessibility1)`).
- Fix: wrap the body in a `ScrollView`, use `AnyLayout` in `infoRow`, and remove or raise the cap for this sheet. The
  cap is shared by every sheet that uses `sheetSize`.

### IPHONE-SONG-INFO-003 · High · Glass · sheet background
- Size/state: both detents, all text sizes, also with Reduce Transparency.
- Now: a custom `.thick` glass panel with a 20 pt radius is drawn on top of the system sheet surface. A second edge
  and a strip of the outer sheet show below it, about 32 pt at medium and 35 pt at large. The two corner curves differ.
- Should be: one surface, the system sheet, with its own corners.
- Rule: `theme.md` line 41 ("No glass on glass"); `materials.md` › Liquid Glass.
- Screenshots: `02-medium-idle.png`, `03-large-idle.png`, `10-long-thai-reduce-motion-transparency.png`.
- Source: `TrackInfoSheet.swift:105-112`.
- Fix: on iOS do not apply `rustGlassMaterial` to the sheet body. Keep it for the Mac. Tint the system sheet with
  `presentationBackground` only if the cover tint must stay.

### IPHONE-SONG-INFO-004 · Medium · Layout · content position
- Size/state: default text size.
- Now: the content is centred vertically. Large detent: cover top at 340 pt under a panel top of 62 pt (278 pt empty),
  and 276 pt empty below the buttons. Medium detent: about 102 pt above and below.
- Should be: content starts at the top, one 22 pt inset under the grabber, or the sheet uses a single detent that fits
  the content.
- Rule: `typography.md` line 85 (keep primary elements toward the top); `sheets.md` › Mobile (iOS, iPadOS), detents.
- Screenshots: `03-large-idle.png`, `02-medium-idle.png`.
- Source: `Mobile/MobileWindowViews.swift:59` (`maxHeight: .infinity`), `TrackInfoSheet.swift:104, 114`.
- Fix: `.frame(maxHeight: .infinity, alignment: .top)` on touch, or a measured `.height` detent.

### IPHONE-SONG-INFO-005 · Medium · Type · title and album
- Size/state: default text size, long name.
- Now: the title stops at two lines ("…[Mashup Versi...") and the album at one ("…[Mash..."). Nowhere on this sheet
  shows the full name. At the largest size the title shows "…อันตราย [...".
- Should be: the info sheet shows the whole title, artist and album (no line limit).
- Rule: `typography.md` › Supporting Dynamic Type (truncation).
- Screenshots: `10-long-thai-reduce-motion-transparency.png`, `11-medium-ax5-long-title.png`.
- Source: `TrackInfoSheet.swift:28, 43, 49`.
- Fix: remove the three `lineLimit` calls and let the scrolling body (002) take the height.

### IPHONE-SONG-INFO-006 · Medium · Contrast · row labels and album
- Size/state: medium detent over colourful content, default text size.
- Now: "Track ID"/"Duration" label (white 60 %) is 4.16:1 (`02`) and 4.28:1 (`05`). Album name (white 58 %) is 4.36:1
  (`02`) and 3.94:1 (`05`). At large detent they pass (5.0 and 4.78:1). "Done", white on the accent, measures 3.78 to
  4.13:1; the accent button is app-wide.
- Should be: at least 4.5:1 for text up to 17 pt.
- Rule: `theme.md` line 47.
- Screenshots: `02-medium-idle.png`, `05-medium-playing.png`.
- Source: `TrackInfoSheet.swift:48, 122`.
- Fix: use `.secondary` on the system sheet, or raise both to at least white 72 % and measure again.

### IPHONE-SONG-INFO-007 · Medium · Feedback · Copy Title
- Size/state: all.
- Now: after the tap only the press highlight and a selection haptic. Label and icon do not change.
- Should be: a brief visible confirmation, for example `doc.on.doc` to `checkmark` with "Copied" for about 1.5 s,
  also announced to VoiceOver.
- Rule: `feedback.md` › Best practices ("Make sure all feedback is accessible").
- Screenshot: `04-copy-pressed.png`.
- Source: `TrackInfoSheet.swift:75-80`.
- Fix: a `copied` state with `.contentTransition(.symbolEffect(.replace))` and an accessibility announcement.

### IPHONE-SONG-INFO-008 · Low · Wording · rows and button
- Now: "Track ID" shows a raw YouTube identifier, and for a song that is not playing it is the only row. "Stream
  Source", "Loudness … (rel. -14 LUFS)" are developer terms (Loudness read in code, not seen). "Copy Title" copies
  title and artist.
- Should be: "Copy Title and Artist" or copy the title only; keep technical rows under a "Technical" heading.
- Rule: `writing.md` › Best practices.
- Screenshots: `02-medium-idle.png`, `05-medium-playing.png`.
- Source: `TrackInfoSheet.swift:62-68, 76, 79`.

### IPHONE-SONG-INFO-009 · Low · Consistency · values
- Now: "AAC · 132 kbps" is set in monospaced type, which opens wide gaps around the dot and words; "YouTube Music"
  and "3:21" below and above are proportional.
- Should be: one face for all values, with `.monospacedDigit()` for numbers. Monospaced only for the identifier.
- Rule: `typography.md` › Conveying hierarchy ("Minimize the number of typefaces").
- Screenshot: `05-medium-playing.png`.
- Source: `TrackInfoSheet.swift:64, 67, 125`.

### IPHONE-SONG-INFO-010 · Low · Hierarchy · Done
- Now: the dismiss button is the only accent-filled control, at the bottom of the content, and there is no Close or
  Cancel in a top bar.
- Should be: a plain Close button in the sheet's top toolbar, or rely on grabber and swipe; keep the accent for a
  main action.
- Rule: `theme.md` line 21; `sheets.md` › Best practices and Mobile (iOS, iPadOS).
- Screenshot: `03-large-idle.png`.
- Source: `TrackInfoSheet.swift:96-100`.

### IPHONE-SONG-INFO-011 · Low · Accessibility · VoiceOver structure
- Now: each label and value is a separate element ("Track ID", then the code). The cover is an image with no label.
  The song title has no header trait.
- Should be: each row one element, the cover hidden from accessibility, the title marked as a header.
- Rule: `voiceover.md` (descriptions and grouping); `theme.md` line 50 (standard components first).
- Screenshot: `05-medium-playing.png`.
- Source: `TrackInfoSheet.swift:18, 26, 118-130`.
- Fix: `LabeledContent` or `.accessibilityElement(children: .combine)`, `.accessibilityHidden(true)`,
  `.accessibilityAddTraits(.isHeader)`.

### IPHONE-SONG-INFO-012 · Low · Consistency · action row at default size
- Now: "Go to Artist" is shrunk to fit and is visibly smaller than "Copy Title" beside it.
- Should be: both labels at the same size.
- Rule: `typography.md` › Conveying hierarchy.
- Screenshot: `03-large-idle.png`.
- Source: `TrackInfoSheet.swift:74-101`; `RushButtonStyle.swift:52`.
- Fix: same layout change as 001.

## Bugs

| Severity | Steps | Expected | Actual | Where | Likely cause |
|---|---|---|---|---|---|
| Low | Open Song Info on a song with two artists ("PUN, THE TOYS"), tap Go to Artist | A way to reach either artist | Only the first artist, "PUN", can be opened | `TrackInfoSheet.swift:82-92` | Only `track.artists.first` is used; `TrackContextMenu` does the same |

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
