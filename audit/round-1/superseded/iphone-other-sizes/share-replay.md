# iPhone, Share Replay, Round 1

Build `r1.app`. Small: 375 x 667 pt (6D7BE30E). Large: 440 x 956 pt (1CDA77F8). Signed out. Result: **FAIL**.

Screenshots are in `audit/round-1/screenshots/iphone/share-replay/`. Source paths start at `Sources/KresUI/`.
`ReplayShareSheet.swift`, `CardExport.swift` and `LyricCard.swift` are in `Shared/Sharing/`.
Frames come from the accessibility tree, converted to points. Contrast is text blended at its source opacity over the
background colour sampled next to it.

## Scores

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Sheet `#161619` and theme buttons. Edge 20 pt instead of the 24 pt gutter (006). |
| 2 | Layout | 3 | On the large phone the content floats: 128 pt empty above the title, about 159 pt below the buttons (002). |
| 3 | Hierarchy | 3 | The accent is on Done. Share, the purpose of the sheet, is grey (003). |
| 4 | Typography | 4 | Clear scale on the card. Long and Thai names end in an ellipsis without clipped marks. |
| 5 | Consistency | 4 | Same buttons and picker as the theme. Card radius 14 is outside the proposed tokens (006). |
| 6 | Feedback | 4 | Copy turns into a check and "Copied", then back. The change moves Share by 11.5 pt (005). |
| 7 | States | 4 | Long, Thai, special characters, large numbers, one play and no cover all draw. See also the bugs. |
| 8 | Usability | 4 | All controls work, and a swipe closes the sheet. |
| 9 | Accessibility | 2 | White text on a bright cover falls to 2.07:1 (001). Title is not a heading, card is up to 26 loose elements (007). |
| 10 | Responsive | 3 | Small phone, largest text: "Shar…" and 4 pt left under the buttons (004). |
| 11 | Copy | 3 | "1 minutes" and "1 plays" on a picture made to be posted (008). |
| 12 | Motion and performance | 4 | System sheet motion, no custom animation in this sheet. Frame rate: `needs device check`. |
| 13 | Liquid Glass and Apple design | 4 | Solid content, fills for buttons, no glass on glass. System share sheet used. |

Lowest score: 2.

## Controls

| Control | Small | Large | Result |
|---|---|---|---|
| Share… on Replay (opens this sheet) | used | used | Sheet opens. |
| Cover | seen selected | seen selected | Default choice; blurred cover shown. Not tapped to return to it. |
| Color | used | used | Backdrop changes to the cover's colours. |
| Dark | used | used | Backdrop changes to dark. |
| Copy | used | used | "Copied" with a check, back to "Copy" within about 3 s. Small: the simulator clipboard then offered an image. |
| Share… | used | used | System share sheet opens with title and thumbnail. Closed without choosing anything. |
| Done | used | used | Closes the sheet; the chosen period on Replay stays. |
| Swipe down | used | not used | Closes the sheet. |

Not executed: every target inside the system share sheet, "Save Image" included, because sharing and saving are not
allowed. The app does contain `NSPhotoLibraryAddUsageDescription`.

## States and modes

- Periods opened: 7 days, 30 days, All time. Titles: "My week in music", "My month in music", "My music".
- Small only: long, Thai and special-character names, 15,011 minutes, one play, top song without a cover, All time,
  Increase Contrast, system dark. For these, test rows were written to this simulator's own `play_events` table. The
  table was put back from a backup afterwards.
- System light mode: both simulators were in it; the sheet stays dark, as intended.
- Largest text: both sizes.
- Reduce Motion and Reduce Transparency: the flags were written with `defaults` on the small phone and removed later.
  The sheet looked the same. It was not confirmed that the app read the flags.
- Empty: Share… is disabled in the source when there are no plays (`Shared/Screens/RustLibraryViews.swift`,
  `shareButton`). Not seen running.

## Findings

### IPHONE-SHARE-REPLAY-001, high, accessibility: text on a bright cover
- **Element, state:** card, background Cover, top song with a white cover. Large, normal text.
- **Steps:** Replay, 30 days, "All I Want for Christmas Is You" as top song, Share….
- **Now:** background `#939393`. "minutes" and "Top Songs" 2.34:1, rank numbers 2.07:1, KresMusic 2.59:1, title
  3.08:1, song and artist names about 3.2:1. The red cover on the small phone gave 4.57:1 or more.
- **Should be:** 4.5:1 for the regular and medium text, 3:1 for the bold text.
- **Rule:** `theme.md`, Apple rules applied, 7.
- **Screenshot:** `large-cover.png`.
- **Source:** `LyricCard.swift:51` (fixed black 0.42); `ReplayShareSheet.swift:60, :69, :74` (white 0.72 and 0.6).
- **Fix:** choose the dimming from the brightness of the blurred cover so that white at 0.72 reaches 4.5:1. On a white
  cover, black at about 0.65 is needed. Raise the rank numbers from 0.6 to 0.72.

### IPHONE-SHARE-REPLAY-002, medium, layout: content floats in the middle of a tall sheet
- **Element, state:** whole sheet, large, normal text.
- **Steps:** open the sheet on the 440 x 956 phone.
- **Now:** sheet top at 62 pt, title at 190 pt, so 128 pt are empty above it. About 159 pt are empty below the
  buttons. The preview stays 264 x 470 pt.
- **Should be:** title 20 to 24 pt under the sheet top, buttons just above the bottom safe area, preview filling the
  height between them.
- **Rule:** `ios-design-guidelines` 1.4 (flexible sizes); Apple, Sheets, Mobile (buttons belong in the top toolbar).
- **Screenshot:** `large-cover.png`.
- **Source:** `ReplayShareSheet.swift:97-117` (centred stack, fixed 300 x 470);
  `Mobile/MobileWindowViews.swift:58-60` (`maxHeight: .infinity`).
- **Fix:** on touch, fit the preview to the free height and pin title and buttons to top and bottom.

### IPHONE-SHARE-REPLAY-003, medium, hierarchy: the accent is on Done, not on Share
- **Element, state:** button row, both sizes.
- **Steps:** open the sheet.
- **Now:** Done is the only accent button. Share… and Copy are the same grey `#323235`.
- **Should be:** Share… `.rushProminent`; Done a plain button at the top right.
- **Rule:** `theme.md`, Buttons ("accent only for the main action"); Apple, Buttons, Role; Apple, Sheets, Mobile (Done
  on the trailing edge of the top toolbar).
- **Screenshot:** `small-cover.png`.
- **Source:** `ReplayShareSheet.swift:108-114`; `CardExport.swift:111`.
- **Fix:** move Done to the title row in the `.rush` style and give the ShareLink `.rushProminent`. `CardButtons` is
  shared code, so check the lyrics sheet too.

### IPHONE-SHARE-REPLAY-004, medium, responsive: buttons do not fit at the largest text
- **Element, state:** button row, small, largest text (the sheet stops at accessibility1).
- **Steps:** set the largest text size, open the sheet.
- **Now:** Share… reads "Shar…", its text is smaller than Done's, and the button frames end 4 pt above the screen edge.
  At normal text that distance is 17.5 pt. The large phone fits.
- **Should be:** full words in one size, and the 20 pt padding kept.
- **Rule:** `ios-design-guidelines` 3.2 (reflow, never truncate essential text).
- **Screenshot:** `small-largest-text.png`.
- **Source:** `ReplayShareSheet.swift:101, :108-114`; `Shared/Theme/RushButtonStyle.swift:51-52`.
- **Fix:** the flexible preview of 002 gives the height back. Moving Done to the title row (003) gives the width.

### IPHONE-SHARE-REPLAY-005, low, feedback: Copy moves its neighbour
- **Element, state:** Copy and Share…, after a tap on Copy, both sizes.
- **Steps:** tap Copy.
- **Now:** Copy grows for "Copied" and Share… jumps right by 11.5 pt (small) and 11 pt (large), then jumps back. The
  source posts no VoiceOver announcement for the change.
- **Should be:** no movement, and "Copied" announced.
- **Rule:** `ios-design-guidelines` 8.7 (feedback for each action), 5.1.
- **Screenshot:** `small-dark.png` against `small-copied.png`.
- **Source:** `CardExport.swift:94-98`.
- **Fix:** reserve the width of the longer label with a hidden copy of it, and post an announcement.

### IPHONE-SHARE-REPLAY-006, low, consistency: spacing and corner outside the tokens
- **Element, state:** sheet padding and card preview, both sizes.
- **Steps:** open the sheet.
- **Now:** side padding 20 pt, preview radius 14 pt, shadow black 0.4 radius 14 y 6 written by hand.
- **Should be:** gutter 24; `RushRadius` card 12; a `RushShadow` token.
- **Rule:** `theme.md`, Metrics, and Proposed tokens (still a proposal).
- **Screenshot:** `small-cover.png`.
- **Source:** `ReplayShareSheet.swift:116`; `CardExport.swift:134-135`.
- **Fix:** use the tokens once they exist.

### IPHONE-SHARE-REPLAY-007, medium, accessibility: no heading, and the card is loose pieces
- **Element, state:** title and card, both sizes.
- **Steps:** read the accessibility tree.
- **Now:** "Share Replay" is plain text with no Header trait. The card with four songs is 26 separate elements, listed
  as "11", "11", "minutes", "plays". VoiceOver itself was not run.
- **Should be:** title with the header trait; the card one element that reads its content in order.
- **Rule:** `ios-design-guidelines` 5.2; WCAG 1.3.1.
- **Screenshot:** `small-cover.png`.
- **Source:** `ReplayShareSheet.swift:98, :101, :51-63`.
- **Fix:** `.accessibilityAddTraits(.isHeader)` on the title; on the preview, ignore the children and set one label.

### IPHONE-SHARE-REPLAY-008, medium, copy: wrong plural
- **Element, state:** figures on the card with a value of 1, small and large.
- **Steps:** a period with one play of 70 seconds, Share….
- **Now:** "1 minutes" and "1 plays".
- **Should be:** "1 minute" and "1 play".
- **Rule:** `design:ux-copy`, Clear.
- **Screenshot:** `small-one-play.png`; "1 minutes" also in `large-cover.png`.
- **Source:** `ReplayShareSheet.swift:35-36`; `Resources/Localizable.xcstrings:67786, :67922`.
- **Fix:** give both words plural forms that depend on the number.

### IPHONE-SHARE-REPLAY-009, low, visual: the app mark on the card
- **Element, state:** icon beside "KresMusic", all backgrounds.
- **Steps:** compare Cover and Dark.
- **Now:** the icon is a hard square `#101010`. On Dark (`#0D0D0F`) the tile disappears and a small arrow is left.
- **Should be:** a rounded icon that keeps its outline on every background.
- **Rule:** `theme.md`, Hairline 0.5 pt white 12 %; Apple rules applied, 5.
- **Screenshot:** `small-cover.png`, `small-dark.png`.
- **Source:** `LyricCard.swift:186-188`.
- **Fix:** clip to a continuous rounded rectangle of about 22 % of the height and add a thin white 12 % edge.

## Bugs

### BUG 1, medium: Cover and Color are the same picture when there is no cover
- **Steps:** top song with an id that is not a YouTube id (test row `local-audit-1`), Share…, then tap Color.
- **Expected:** Cover is disabled or left out when there is no cover.
- **Actual:** both can be chosen and give the same card. Every pixel of the card area is equal (largest difference 0).
- **Screenshots:** `small-long-nocover-reduced.png`, `small-long-nocover-color.png`.
- **Source:** `LyricCard.swift:43-56`; `ReplayShareSheet.swift:102-104, :123-124`.
- **Likely cause:** `.cover` falls back to `colours` without telling the picker.

### BUG 2, medium, from the source, not reproduced: card without a background while the cover loads
- **Steps:** slow or missing network, cover not in the cache, open the sheet, tap Copy or Share… at once.
- **Expected:** a background from the first frame, or buttons that wait.
- **Actual by the code:** `drawBackdrop()` first runs after the cover and palette requests end. Until then the backdrop is
  an empty 1 x 1 image, and Copy and Share… are enabled, so they would export white text on transparency.
- **Seen here:** with a normal network the cover arrived during the opening animation, so no empty card was noticed.
- **Source:** `ReplayShareSheet.swift:121-129, :137`.
- **Likely cause:** no first call of `drawBackdrop()` before the wait.

## Not tested

- Signed-in state.
- Targets inside the system share sheet, and the exported file itself.
- Slow or missing network (BUG 2).
- VoiceOver speech, Bold Text and Full Keyboard Access.
- Whether the app read the Reduce Motion and Reduce Transparency flags.
- On the large phone: Increase Contrast, Reduce Motion, Reduce Transparency, system dark, swipe to close, long names.
- Languages other than English.
- Frame rate: `needs device check`. The system share sheet took about 2 s to appear on the simulator, also
  `needs device check`.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`.
