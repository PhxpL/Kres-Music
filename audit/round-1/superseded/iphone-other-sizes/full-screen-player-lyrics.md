# iPhone, Round 1: Full-screen player, Lyrics

**Result: FAIL** (lowest score 2). Build `r1.app`, signed out.
Small simulator `0542CC61`, 375 x 667 pt. All frames are in points, measured in the accessibility tree (tree pixels / 2).
**The large simulator was not tested.** Access to `KresAudit large` was requested and not answered, so it was not driven
or captured. It was booted, the app was installed and launched on it, and it was shut down again.

Screenshots: `audit/round-1/screenshots/iphone/full-screen-player-lyrics/`.
Source shorthand: `INP` = `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift`,
`WSL` = `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift`,
`FGB` = `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Cover accent, SF type, continuous corners and capsules follow the theme |
| Layout | 2 | Player card 241 pt high, lyrics about 205 pt, 31 % of the screen |
| Hierarchy | 3 | The sung line is clear, but the card outweighs the lyrics and the first line starts dimmest |
| Typography | 3 | Lyrics 30 pt bold; title and artist get 99 pt and are cut |
| Consistency | 3 | Glyph on accent is black on the tab and white on Play; one button has two names |
| Feedback | 3 | Translate shows progress; Reload does nothing for loaded lyrics |
| States | 3 | Synced, word-synced, plain and none all have a layout; none has no retry |
| Usability | 3 | A manual scroll is pulled back at the next line; no way back while paused |
| Accessibility | 2 | Lyrics stay about 30 pt at the largest text size; Play glyph 2.30:1; Shuffle state and offset not spoken |
| Responsive | 2 | Little room at 375 x 667 and no reflow for large text; large iPhone not tested |
| Copy | 3 | "Already in en"; the empty state says the same thing twice |
| Motion and performance | 3 | The line wraps again when it becomes active; frame rate `needs device check` |
| Liquid Glass and Apple design | 2 | Three glass surfaces inside the glass player card |

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Close | Closes the player |
| 2 | Drag down on the player card | Closes the player |
| 3 | AirPlay | Nothing appeared on the simulator; `needs device check` |
| 4 | Audio Labs (top) | Opens "Audio & Playback" as a full-height sheet, see 005 |
| 5 | Audio Labs button in that sheet, then Done | Opens the Audio Labs sheet; Done returns to the player |
| 6 | Like | Signed out: opens the sign-in sheet. Cancelled, nothing typed |
| 7 | More Options | Menu opens, all items legible |
| 8 | Go to Artist | Page opens behind the player, see BUG-1 |
| 9 | Start Karaoke, then Leave Karaoke | Both work |
| 10 | Song Info…, then Done | Works |
| 11 | Copy Title | Menu closes; clipboard not read |
| 12 | Playback Position | Drag while paused moved 1:11 to 2:44 and the lyrics followed |
| 13 | Shuffle | On and off; accent circle |
| 14 | Previous | Restarts the song |
| 15 | Play / Pause | Works |
| 16 | Next | Works |
| 17 | Repeat | Off to All; value spoken. "One" not reached |
| 18 | Tap a synced line | Seeks to it |
| 19 | Long press a line, Share This Line… | Share Lyrics sheet opens; closed with Done |
| 20 | Scroll the lyrics | Scrolls, then is pulled back, see BUG-4 |
| 21 | Reload Lyrics | No visible change, see BUG-2 |
| 22 | Translate Lyrics / Show Original Lyrics | Thai to English and back; see BUG-3 |
| 23 | Share Lyrics as a Card or Clip | Sheet opens on the sung line; closed with Done |
| 24 | Earlier by 0.2s | -0.2s |
| 25 | Reset Timing Offset | +0.0s |
| 26 | Later by 0.2s, twice | +0.4s |
| 27 | Cover | Changes the pane |
| 28 | Lyrics | Changes the pane |
| 29 | Queue | Changes the pane |

**Modes checked (small):** largest text, Increase Contrast, Reduce Transparency with Reduce Motion (no-lyrics state),
Reduce Motion with plain lyrics, system light mode (stays dark, correct). Reduce Transparency is good: solid cards with
hairlines. All system settings were put back. The app's volume on this simulator was set to 6 % and left there.

**Not executed:** Play Now, Play Next, Add to Queue and Audio Labs in the menu (shared menu, not specific to this screen);
Go to Album; hold on Previous and Next; Share… and Copy in the share sheet (safety rule); controls inside Audio & Playback.

## Findings

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-001
- **Severity:** High. **Category:** accessibility, responsive. **Element:** lyric lines.
- **Size/mode:** 375 x 667, `accessibility-extra-extra-extra-large`.
- **Steps:** play a song with lyrics, open Lyrics, set the largest text size.
- **Now:** lyrics look almost the same as at Large. `.chromeTextSize()` on the whole player caps text at xLarge, so the
  `@ScaledMetric` made for lyrics cannot grow past it.
- **Should be:** lyrics are reading content and follow the setting to at least `accessibility2`, the `pageTextSize()` cap.
- **Rule:** `theme.md` Apple rule 6; `typography.md`, Supporting Dynamic Type.
- **Screenshot:** `small-13-largest-text.png`, compare `small-11-word-sweep.png`.
- **Source:** INP:93, `Theme/TouchDesign.swift:63`, WSL:490.
- **Fix:** put `.chromeTextSize()` on the top bar, the card, the lyrics footer and the pane bar, and `.pageTextSize()` on
  the lyric scroll view.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-002
- **Severity:** High. **Category:** Liquid Glass. **Element:** transport capsule, Like, More Options in the player card.
- **Size/mode:** all, normal.
- **Now:** the card is `.regular` glass, radius 20. Inside it are a `.regular` glass capsule with its own shadow and two
  `.clear` glass circles.
- **Should be:** one glass surface; inner controls are fills, as `RustGlassInnerButton` already does.
- **Rule:** `theme.md` "Inside a glass panel buttons are fills, not more glass" and Apple rule 1; `materials.md`, Liquid Glass.
- **Screenshot:** `small-02-active-line.png`.
- **Source:** card INP:519, transport INP:858, Like INP:725, More INP:763.
- **Fix:** when stacked, drop the glass of the transport capsule and give Like and More a white fill. Keep the glass in the
  Cover pane, where there is no card.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-003
- **Severity:** High. **Category:** layout. **Element:** player card and lyrics area.
- **Size/mode:** 375 x 667, normal.
- **Now:** the card is 241 pt high (y 88 to 329), 36 % of the screen. Lyrics get about 205 pt (y 344 to 549): the sung line
  and parts of two others. A translated line of four rows fills it alone. Plain lyrics begin with a 72 pt blank.
- **Should be:** lyrics are the largest area, at least about half of the height.
- **Rule:** `layout.md`, Visual hierarchy.
- **Screenshot:** `small-02-active-line.png`, `small-18-translate-already-en.png`.
- **Source:** INP:428 to 526, WSL:96.
- **Fix:** without the nested capsule (002) its 9 pt vertical padding can go. Reduce the card's spacing and padding on short
  screens, and use the 72 pt blank only for synced lyrics. Moving controls out of the card needs the user's decision.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-004
- **Severity:** High. **Category:** accessibility, colour. **Element:** Play / Pause glyph.
- **Size/mode:** all, song with a bright cover.
- **Steps:** play "Bohemian Rhapsody" by Felix Pando, open Lyrics.
- **Now:** white `#FFFFFF` on `#E29D3C`, 2.30:1. The selected Lyrics tab on the same accent uses a black glyph.
- **Should be:** `appState.onAccent`; at least 3:1.
- **Rule:** `theme.md` "Text on accent: white or black, whichever reads better", and Apple rule 7.
- **Screenshot:** `small-16-bright-cover.png`.
- **Source:** INP:820; the tab does it right at INP:394.
- **Fix:** `.foregroundStyle(hasTrack ? appState.onAccent : .white)`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-005
- **Severity:** High. **Category:** layout, consistency. **Element:** Audio & Playback panel.
- **Size/mode:** 375 x 667, normal.
- **Steps:** tap the sliders icon at the top right.
- **Now:** the popover becomes a full-height sheet. A 296 pt wide glass card floats in the middle of an empty grey page,
  with no grabber and no Done button. The button is called "Audio Labs", the panel "Audio & Playback", and it holds another
  button called "Audio Labs".
- **Should be:** a sheet as tall as its content, with a grabber and no card inside. One name per thing.
- **Rule:** `popovers.md`, "Avoid displaying popovers in compact views"; `sheets.md`, "Include a grabber in a resizable sheet";
  `writing.md`, "Build language patterns".
- **Screenshot:** `small-07-audio-panel-as-sheet.png`.
- **Source:** INP:292, INP:270, FGB:662, FGB:771.
- **Fix:** on iPhone show it with `.presentationDetents([.medium, .large])` and `.presentationDragIndicator(.visible)`, at full
  width without the inner glass card, and rename the top button "Audio & Playback".

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-006
- **Severity:** Medium. **Category:** typography. **Element:** song title and artist in the card.
- **Size/mode:** 375 x 667, normal.
- **Now:** both get about 99 pt and are cut: "ไม่ได้เลวขน…", "Brown Noi…", "JOEY PHUW…".
- **Should be:** the whole title can be read.
- **Rule:** `typography.md`, Supporting Dynamic Type (minimise truncation).
- **Screenshot:** `small-10-long-title.png`, `small-17-no-lyrics-reduce-transparency.png`.
- **Source:** INP:438 to 445.
- **Fix:** use the existing `ScrollingTitle` (`Theme/TouchDesign.swift:167`) for the title, and allow two lines
  under Reduce Motion.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-007
- **Severity:** Medium. **Category:** motion. **Element:** word-synced line as it becomes active.
- **Size/mode:** 375 x 667, normal.
- **Now:** inactive lines are one `Text`; the active line is a `WrappingHStack` with other word gaps. The same line breaks as
  "…เตง / ว่าไง" when idle and "…เตงว่า / ไง" when sung. Two-row height goes from 72 to 76 pt, so the lines below move.
- **Should be:** the same line breaks and height in both states.
- **Rule:** `theme.md` Apple rule 8; `motion.md`, Best practices.
- **Screenshot:** `small-10-long-title.png` (idle), `small-11-word-sweep.png` (sung).
- **Source:** WSL:512 to 530, WSL:643 to 648.
- **Fix:** draw word-synced lines with `WordSweepText` in both states, with a fixed progress when idle.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-008
- **Severity:** Medium. **Category:** accessibility. **Element:** Shuffle, timing offset, the sung line.
- **Size/mode:** all, VoiceOver (read from the accessibility tree).
- **Now:** Shuffle reads the same on and off, while Repeat has a value. The middle timing button is "Reset Timing Offset" with
  no value while it shows "+0.4s". The sung line is not marked as selected.
- **Should be:** Shuffle and the sung line have the selected trait; the timing button has the offset as its value.
- **Rule:** `voiceover.md`; WCAG 4.1.2.
- **Screenshot:** `small-08-shuffle-repeat-on-scrubbed-paused.png`, `small-04-translated-offset.png`.
- **Source:** INP:780 to 792, WSL:283 to 299, WSL:129.
- **Fix:** `.accessibilityAddTraits(isOn ? .isSelected : [])` and `.accessibilityValue(...)`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-009
- **Severity:** Medium. **Category:** target size. **Element:** lyrics footer buttons.
- **Size/mode:** 375 x 667, normal.
- **Now:** each hit area is 44 pt, but the centres are only 34 to 38.5 pt apart, so they overlap: Reload and Translate by
  10 pt, Translate and Share by 6 pt, timing buttons by 5.5 and 6.5 pt. Translate keeps 28 pt of its own.
- **Should be:** 44 pt each without overlap.
- **Rule:** `theme.md` "Finger area 44 pt on touch", and Apple rule 6.
- **Screenshot:** `small-02-active-line.png`.
- **Source:** WSL:207 to 238, WSL:248, WSL:273 to 309, WSL:331.
- **Fix:** six 44 pt targets need 264 pt, which fits in 339 pt if the source name leaves the row, for example into the
  More menu.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-010
- **Severity:** Medium. **Category:** states, hierarchy. **Element:** first line before the singing starts.
- **Size/mode:** all, synced lyrics, during the intro.
- **Now:** the next line to be sung has opacity 0.34, measured `#827775` on `#3B2329`, 3.32:1. The code gives the second line
  0.64, so the order is reversed.
- **Should be:** the coming line is the brightest idle line, 0.64.
- **Rule:** `layout.md`, Visual hierarchy.
- **Screenshot:** `small-01-thai-lyrics.png`.
- **Source:** WSL:102 (`activeIndex ?? 0` gives distance 0), WSL:500 to 503 (0 falls into `default`).
- **Fix:** use `activeIndex ?? -1` for the distance.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-011
- **Severity:** Medium. **Category:** copy. **Element:** message after Translate.
- **Size/mode:** all, English song on an English phone.
- **Now:** "Already in en". It is still there after the song restarts, and takes a row from the lyrics.
- **Should be:** "These lyrics are already in English.", gone after about 3 seconds.
- **Rule:** `writing.md`; `feedback.md`.
- **Screenshot:** `small-18-translate-already-en.png`.
- **Source:** WSL:415, WSL:44.
- **Fix:** `Locale.current.localizedString(forLanguageCode:)` in a localized string, then clear the status.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-012
- **Severity:** Medium. **Category:** states, copy. **Element:** no-lyrics state.
- **Size/mode:** all.
- **Now:** "No lyrics available" and "No lyrics were found for this song." say the same thing. The footer is hidden, so there
  is no Reload where it is needed most.
- **Should be:** title "No Lyrics", text "We couldn't find lyrics for this song.", button "Try Again".
- **Rule:** `writing.md`, "Provide clear next steps on any blank screens".
- **Screenshot:** `small-17-no-lyrics-reduce-transparency.png`.
- **Source:** WSL:55 to 59.
- **Fix:** use the `actions:` part of `ContentUnavailableView` with `appState.refreshLyrics()`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-013
- **Severity:** Medium. **Category:** accessibility, contrast. **Element:** idle lyrics, small text on the card.
- **Size/mode:** Increase Contrast; normal with a bright cover.
- **Now:** with Increase Contrast the words still to come stay at 0.42 (`#817B72` on `#241A0C`, 4.08:1, was 4.10:1). With a
  bright cover the elapsed time is `#D2CABA` on `#725928`, 4.06:1, and the artist `#DAD6C9` on `#705F2E`, 4.29:1.
- **Should be:** Increase Contrast raises idle lyrics to at least 0.64; small text is 4.5:1 or more.
- **Rule:** `theme.md` Apple rules 7 and 9; `accessibility.md`.
- **Screenshot:** `small-14-increase-contrast.png`, `small-16-bright-cover.png`.
- **Source:** WSL:496 to 506, WSL:661, INP:444, INP:988.
- **Fix:** read `colorSchemeContrast` in `LyricLineRow` and `WordSweepText`; use white 0.84 for the artist and the times.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-014
- **Severity:** Low. **Category:** accessibility. **Element:** Close.
- **Size/mode:** 375 x 667, after changing from Cover to Lyrics.
- **Now:** the accessibility frame of Close becomes 339 x 44 pt and lies over AirPlay and Audio Labs. It is 44 x 44 when the
  player opens directly on Lyrics. A tap in the middle does not close, so only the frame is wrong.
- **Should be:** 44 x 44 always.
- **Rule:** `voiceover.md`.
- **Screenshot:** none, measured in the accessibility tree.
- **Source:** INP:152 to 175.
- **Fix:** not proven. Try giving the glass of Close its own `glassEffectID`, or moving it out of the shared container.

## Bugs

### BUG-1: Go to Artist opens the page behind the player
- **Severity:** High.
- **Steps:** Lyrics, More Options, Go to Artist.
- **Expected:** the player closes and the artist page shows.
- **Actual:** nothing seems to happen. The artist page is there after the player is closed by hand
  (`small-06-artist-opened-behind-player.png`).
- **Source:** `Sources/KresUI/Shared/Components/TrackRowView.swift:472`.
- **Likely cause:** the menu calls `openArtist` without `isNowPlayingExpanded = false`, which INP:613 and
  `TrackInfoSheet.swift:86` do. Go to Album (`TrackRowView.swift:477`) has the same code; not tried.

### BUG-2: Reload Lyrics does not load again
- **Severity:** Medium.
- **Steps:** tap Reload Lyrics on a song that shows lyrics.
- **Expected:** the lyrics sites are asked again.
- **Actual:** the same lyrics stay. The network was not watched; the cause is read from the code.
- **Source:** `Sources/KresUI/State/AppState.swift:1272`, `Sources/RushCore/Lyrics/LyricsRepository.swift:43`.
- **Likely cause:** `fetchLyrics` returns the cached document first, and `refreshLyrics` has no way to skip the cache.

### BUG-3: The sung line is not centred again after switching the translation
- **Severity:** Medium.
- **Steps:** Translate Lyrics, Show Original Lyrics, then pause before the next line.
- **Expected:** the sung line stays in the middle.
- **Actual:** it sits in the top fade, partly erased, and stays there while paused
  (`small-05-after-translation-off-not-recentred.png`).
- **Source:** WSL:151, WSL:369 to 389.
- **Likely cause:** the scroll position only changes with `activeIndex`, not when the line heights change.

### BUG-4: The lyrics pull a manual scroll back, and do not return while paused
- **Severity:** Medium.
- **Steps:** (a) scroll ahead while a song plays. (b) Pause, then tap the empty middle of the top row.
- **Expected:** (a) following stops for some seconds after a touch. (b) There is a way back to the sung line.
- **Actual:** (a) the list jumped back to the sung line within about 5 seconds, at the next line. (b) The list went to its top
  and stayed there; there is no control to return.
- **Source:** WSL:151 to 156.
- **Likely cause:** `scrollTo` runs on every line change without checking for a touch. For (b), probably the system's
  scroll-to-top; not proven.

## Not tested

- Large iPhone (`97B8F0C9`): simulator access was not granted.
- Signed-in state: Like and Unlike.
- Loading state "Fetching lyrics…": the lyrics came before a screenshot could be taken.
- Error states: no network, failed translation.
- Lyrics with nothing playing: the full-screen button is disabled without a song.
- Synced and word-synced lyrics with Reduce Motion or Reduce Transparency.
- Duets, instrumental dots, Repeat One, AirPlay route list.
- Frame rate, blur cost and haptics: `needs device check`.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`.
