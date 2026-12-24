# iPhone, Lyrics box (Round 1)

Small: 375 x 667 pt (`KresAudit small2`). Large: 440 x 956 pt (`KresAudit large2`). Build `r1.app`, signed out.
Screenshots: `audit/round-1/screenshots/iphone/lyrics-box/`. Frames are in points, from the accessibility tree.
Colours are sampled from screenshots, so glass makes them vary a little with the page behind.

**Result: FAIL. Lowest score 2.**

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Dark glass, 0.5 pt hairlines, accent from the cover, fills and not glass inside the panel. Corner is 22 pt. |
| Layout | 2 | Small phone with the full player bar: the top buttons cover Close and part of the header (001). The box also overlaps the pill by 5 pt (008). |
| Hierarchy | 4 | The sung line is clearly first: white at 17.3:1, against 7.9:1 for the next line. |
| Typography | 3 | 21 pt bold lyrics read well, Thai included, but word-synced lines have wider word gaps and wrap differently (003). |
| Consistency | 3 | Active and inactive lines use two different text layouts (003). |
| Feedback | 3 | Seek, translate and timing respond at once. The state colour can be almost invisible (004). |
| States | 3 | Empty, loading, none found, plain, synced and word-synced all exist. None found has no retry (009). |
| Usability | 2 | The visible Close button opens Search instead on a small phone (001). |
| Accessibility | 2 | Largest text size adds about 4 % (002), tab selection and timing value are not exposed (006), faint lines stay faint (005). |
| Responsive | 2 | Good on the large phone. Broken on the small one with the full bar (001). |
| Copy | 3 | "Already in en" shows a language code (007). |
| Motion and performance | 3 | Opening from the button and the Reduce Motion fade are good. Lines ghost and re-wrap on each change (003). Frame rate: needs device check. |
| Liquid Glass and Apple design | 3 | Dimmed regular glass, solid with Reduce Transparency. Two glass surfaces overlap (008). |

## Controls used

| Control | Result |
|---|---|
| Lyrics button in the pill | Opens and closes the box; it grows out of the button |
| Queue tab | Switches to the queue (empty state seen) |
| Close | Works with the pill. With the full bar on the small phone the visible icon is covered (001) |
| Tap a synced line | Seeks to the line and centres it |
| Tap a plain line | No visible action, as expected without timing; still exposed as a button (006) |
| Scroll by hand | Scrolls, then jumps back at the next line (B2) |
| Long press a line | Menu with one item, "Share This Line…"; the lifted line is clipped (010) |
| Share This Line… | Opens Share Lyrics with that line selected; closed with Done |
| Reload Lyrics | Jumps to the top while paused (B1); code shows it only re-reads the cache (B3) |
| Translate Lyrics / Show Original Lyrics | Thai to English and back works. English to English: see B4 |
| Share Lyrics as a Card or Clip | Opens Share Lyrics at the current line; closed with Done |
| Earlier by 0.2s | +0.2 to 0.0 to -0.2 |
| Reset Timing Offset | Back to +0.0s |
| Later by 0.2s | +0.0 to +0.2 |

Not executed:
- Lyrics tab: seen selected, not tapped to come back from Queue.
- Copy and Share… in Share Lyrics, and Start Party in Queue: another screen, and forbidden by the brief.
- Show Desktop Lyrics: not offered on iPhone.
- Offline and failed translation: the simulator shares the Mac's network, so it was not cut. Read in code only.
- VoiceOver itself: only the accessibility tree was read.
- Signed-in state: not tested: signed-in state.
- Pressed look of the buttons: not captured.
- Frame rate: needs device check.

Modes: Increase Contrast, Reduce Motion, Reduce Transparency and system light mode were seen on the small phone; the
largest text size on both. Reduce Motion and Reduce Transparency were set together, with a relaunch. All settings were
put back.

## Findings

### IPHONE-LYRICS-BOX-001: the top buttons cover Close
- Severity: critical. Category: layout, usability. Element: box header.
- Where: small phone, full player bar showing, any page scrolled to its top.
- Steps: open the box from the pill, then tap Search, or scroll the page behind back to its top.
- Now: the box moves up to y 36 pt. Search (307,20, 56 x 56) and Explore (235,20, 56 x 56) lie over Close
  (309,46, 44 x 44) and the end of the Queue tab. A tap where the X is drawn (331,68) reaches Search and the box stays.
  Only a strip of about 14 pt under the Search button still closes it. The pill, the other way to close, is gone.
- Should be: the top of the box at or below y 84 pt (8 pt under the 76 pt bottom of the round buttons), so height is
  about 428 pt here instead of 476.
- Rule: Apple Buttons, "Best practices" (space around a button, 44 x 44 pt hit region); theme.md:22.
- Screenshots: `small-close-covered.png`, `small-page-scrolled-back.png`.
- Source: `Sources/KresUI/State/AppFeature.swift:74-89`, `Sources/KresUI/Shared/RootSplitView.swift:313-333`.
- Fix: take the height of the top button row (`FoldingMenu.room`) off the page before `PanelBox.frame` limits the height.

### IPHONE-LYRICS-BOX-002: the lyrics hardly grow with the text size setting
- Severity: high. Category: accessibility. Element: lyric lines and all box text.
- Where: accessibility-extra-extra-extra-large; lyrics on the small phone, the "No lyrics" state on the large one.
- Steps: set the largest text size with the box open.
- Now: the lines grow about 4 % (21 pt to about 22 pt); the whole panel is capped at `.xLarge`.
- Should be: lyric lines follow Dynamic Type at least to `.accessibility2`, the cap pages already use. Header and
  footer may keep the `.xLarge` cap.
- Rule: Apple Accessibility, "Vision" (enlarge text by at least 200 percent); theme.md:18.
- Screenshots: `small-ax5.png`, `large-ax5.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:1022`,
  `Sources/KresUI/Shared/Theme/TouchDesign.swift:63-65`.
- Fix: put `chromeTextSize()` on the header and the footer, and `pageTextSize()` on the lyric scroll view.

### IPHONE-LYRICS-BOX-003: a word-synced line changes its wrapping when it is sung
- Severity: high. Category: motion, typography. Element: active word-synced line.
- Where: both sizes, word-synced songs, normal motion.
- Steps: play "All I Want for Christmas Is You" and watch a line become active.
- Now: "There is just one thing / I need" becomes "There is just one thing I / need". Word gaps are fixed at 7 pt, wider
  than the normal space, and row spacing differs too. Both versions cross-fade, so doubled words show for a moment, and
  the lines below move by about 5 pt.
- Should be: the same line breaks, word gaps and row height before, during and after a line is sung. Only colour changes.
- Rule: Apple Motion, "Best practices"; theme.md:48 (motion is brief).
- Screenshots: `large-word-crossfade.png`, `large-word-rewrapped.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:513-530`, `:643-648`.
- Fix: use the measured width of a space in the same font for `horizontalSpacing`, the font's own line spacing for
  `verticalSpacing`, and draw inactive word-synced lines with the same layout.

### IPHONE-LYRICS-BOX-004: the cover accent can vanish on the box's icons
- Severity: medium. Category: colour, accessibility. Element: Translate when on, source icon.
- Where: small phone, songs with dark red covers.
- Now: Translate on `#C32410` on `#524644`, 1.54:1. Source icon 2.17:1, and `#AD130E` on `#392F2F`, 1.77:1.
- Should be: at least 3:1 for any cover. Translate on: white icon on the filled circle.
- Rule: Apple Accessibility, "Vision" (contrast); Apple Color, "Liquid Glass color" (colour the background, not the
  symbol); theme.md:43.
- Screenshots: `small-translated-offset.png`, `small-already-in-en.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:184`, `:234`.
- Fix: lighten the accent until it reaches 3:1 before it is used as a symbol colour, and show "on" with the fill.

### IPHONE-LYRICS-BOX-005: faint text, also with Increase Contrast
- Severity: medium. Category: colour, accessibility. Element: far lines, empty and loading text.
- Now: a line two before the active one `#655A58` on `#251715`, 2.60:1 (bold 21 pt needs 3:1). With Increase Contrast the
  opacities stay the same; the last visible line measures 2.75:1, partly inside the edge fade. "Play a song to see
  lyrics" is 3.42:1, "No lyrics were found for this song." 3.26:1 and "Fetching lyrics…" 3.38:1 (these need 4.5:1).
- Should be: lines at least 3:1, small text at least 4.5:1. With Increase Contrast, lines at least 4.5:1.
- Rule: theme.md:47; Apple Accessibility, "Vision".
- Screenshots: `small-already-in-en.png`, `small-increase-contrast.png`, `small-empty.png`, `large-no-lyrics.png`,
  `small-loading.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:28`, `:55-59`, `:496-506`.
- Fix: raise the lowest line opacities (0.22, 0.28) to about 0.36, read `colorSchemeContrast` for a higher set, and give
  the status texts white at 0.68, as the translation status already has.

### IPHONE-LYRICS-BOX-006: VoiceOver is missing state
- Severity: medium. Category: accessibility. Element: tabs, timing, lines.
- Now, in the accessibility tree: Lyrics and Queue have no Selected trait. The timing button says "Reset Timing Offset"
  and never the value (+0.2s). The line being sung is not marked. The instrumental dots are a button with no label.
  Lines of plain lyrics are buttons that do nothing.
- Should be: `.isSelected` on the open tab and the sung line, the offset as `accessibilityValue`, "Instrumental" as the
  label of the dots, and no button role on plain lines.
- Rule: Apple VoiceOver, "Descriptions" and "Navigation".
- Screenshots: `small-lyrics-thai.png`, `small-plain.png` (what is on screen; the gaps are in the tree).
- Source: `Sources/KresUI/Shared/RootSplitView.swift:944`, `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:115-131`,
  `:283-299`, `:609-631`.
- Fix: add those traits, values and labels, and attach the accessibility action only when `doc.isSynced`.

### IPHONE-LYRICS-BOX-007: "Already in en"
- Severity: low. Category: copy. Element: translation status.
- Steps: play an English song and tap Translate.
- Now: "Already in en", a language code.
- Should be: "These lyrics are already in English."
- Rule: Apple Writing, "Best practices".
- Screenshot: `small-already-in-en.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:415`.
- Fix: `Locale.current.localizedString(forLanguageCode:)` inside a localised sentence.

### IPHONE-LYRICS-BOX-008: the box overlaps the player pill
- Severity: medium. Category: layout, Liquid Glass. Element: left edge of the box.
- Where: small phone with the pill.
- Now: the pill ends at x 64 pt and the box starts at x 59 pt, so two glass surfaces overlap by 5 pt.
- Should be: 8 pt between them: box from x 72 pt, 287 pt wide on this phone.
- Rule: theme.md:41 (no glass on glass); Apple Materials, "Liquid Glass".
- Screenshots: `small-lyrics-thai.png`, `small-empty.png`.
- Source: `Sources/KresUI/State/AppFeature.swift:75-88`.
- Fix: limit the width to the page width minus the pill's right edge, 8 pt and the 16 pt margin.

### IPHONE-LYRICS-BOX-009: no way to try again when no lyrics are found
- Severity: medium. Category: states. Element: "No lyrics available".
- Steps: play a brown noise track and open the box.
- Now: title and text say the same thing twice, and Reload is missing because the footer only shows with lyrics. From the
  code, a failed connection gives the same message (not reproduced).
- Should be: a "Try Again" button under the text, and a separate message for a failed connection.
- Rule: Apple Feedback, "Best practices".
- Screenshot: `large-no-lyrics.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:53-61`, `Sources/KresUI/State/AppState.swift:1277-1290`.
- Fix: add the button as an action of `ContentUnavailableView`, calling `refreshLyrics()`, and pass on network errors.

### IPHONE-LYRICS-BOX-010: Thai marks are cut off in the long-press preview
- Severity: low. Category: typography. Element: lifted lyric line.
- Steps: long press "ถ้าหากว่าวันพรุ่งนี้ฉันไม่รู้ไม่ชี้".
- Now: the tone marks above นี้ and ชี้ are cut at the top of the preview, which has no padding around the text.
- Should be: every mark visible, about 8 pt of padding and a 10 pt continuous corner.
- Rule: Apple Typography, "Ensuring legibility".
- Screenshot: `small-line-menu.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:116-128`.
- Fix: give the row vertical padding and a `contentShape(.contextMenuPreview, …)` that includes it.

### IPHONE-LYRICS-BOX-011: finger areas in the footer overlap
- Severity: low. Category: target size. Element: footer buttons.
- Now: each area is 44 pt but centres are 34 to 38 pt apart: Reload and Translate share 10 pt, Translate and Share 6 pt,
  minus and Reset 5.5 pt, Reset and plus 6.5 pt.
- Should be: areas that do not overlap, so centres at least 44 pt apart.
- Rule: theme.md:22; Apple Buttons, "Best practices".
- Screenshot: `small-lyrics-thai.png`.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:179-314`.
- Fix: the row is 272 pt wide and has six buttons, so move Reload into a menu and spread the other five.

## Bugs

### B1: Reload leaves the lyrics at the top while paused
- Severity: medium.
- Steps: play a synced song, let it run past the first screen, pause, tap Reload.
- Expected: the current line stays centred. Actual: the list shows the first lines, all dim, with no active line in view.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:151-156`. Screenshot: `small-reload-paused-top.png`.
- Likely cause: the scroll view is rebuilt, but `activeLineIndex` keeps its value, so `onChange` never scrolls.

### B2: scrolling by hand is undone at the next line
- Severity: medium.
- Steps: play a synced song and scroll ahead to read.
- Expected: following pauses while the person reads. Actual: within 8 seconds the list was back at the sung line.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:151-156`.
  Screenshots: `small-scrolled-by-hand.png`, `small-snapped-back.png`.
- Likely cause: every change of line scrolls, with no check for a recent drag.

### B3: Reload Lyrics never fetches again
- Severity: medium. Found in code; on screen Reload finished with no loading state seen.
- Steps: with lyrics showing, tap Reload.
- Expected: a new request to the lyrics sources. Actual: `fetchLyrics` returns the cached document first.
- Source: `Sources/KresUI/State/AppState.swift:1272-1275`, `Sources/RushCore/Lyrics/LyricsRepository.swift:43-46`.
- Likely cause: `refreshLyrics()` neither clears the cache entry nor asks to skip it.

### B4: Translate turns on although nothing is translated
- Severity: low.
- Steps: English song, tap Translate ("Already in en" appears), tap Translate again.
- Expected: it stays off and the message goes away. Actual: the button turns on, the text does not change and the message
  stays.
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:380-388`, `:413-415`.
- Likely cause: `translatedLines` is stored even when `alreadyInTargetLang` is true.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, apple-liquid-glass
