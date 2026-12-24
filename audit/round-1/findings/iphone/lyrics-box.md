# Lyrics box: iPhone, Round 1

Screen: the floating Lyrics box opened from the small player pill (`panelBox` + `SidePanelColumn` + `WordSyncedLyricsView(compact: true)`).
Device: iPhone 18 Pro simulator `216BDFA8-020A-417F-9678-2951915166AF`, iOS 27.3, signed out, build `r1.app`.
Box measured 300 x 540 pt, radius 22. Screenshots are in `audit/round-1/screenshots/iphone/lyrics-box/`.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, design:design-system, apple-design, apple-liquid-glass, liquid-glass

## Verdict: FAIL (lowest score 2)

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Text whites .90/.84/.68/.62 outside the theme's white and `#8E8E93` (013) |
| Layout | 3 | Insets 14 and 18 pt; footer 17 pt at the sides, 12 pt below (011); footer hit areas overlap (005) |
| Hierarchy | 3 | Before the song starts the first line is dimmer than the second (008) |
| Type | 2 | Lyrics barely grow at the largest text size (003) |
| Consistency | 3 | A line wraps differently when it is sung (001); source icon looks like a button (009) |
| Feedback | 3 | Offset and translate error show clearly; empty state offers no action (010) |
| Accessibility | 2 | Past lines 2.1:1, unchanged by Increase Contrast (004); VoiceOver order and value (006, 007) |
| Motion | 2 | Lines reflow and draw doubled during the change (001). Frame rate: needs device check |
| Apple design | 3 | Context menu has no preview platter and draws over other lines (002) |

## Findings

### IPHONE-LYRICS-BOX-001 | High | motion | lyric line becoming active
- State/steps: word-synced song playing, default settings. Watch a line become the sung line.
- Now: the sung line uses its own word layout (word gap `max(7, 0.24 x size)`), so it wraps differently from the plain line. "Never gonna make you cry" is one line when waiting (`06-offset.png`) and two when sung (`07-minus.png`). The list jumps, and mid-change both layouts draw over each other (`11-reloaded.png`).
- Should be: same line breaks and word positions in both states; only colour changes.
- Rule: `motion.md` Best practices (purposeful motion); theme.md "Motion: RushMotion".
- Source: `Sources/KresUI/Shared/Player/WordSyncedLyricsView.swift:513-530`, `:643-645`.
- Fix: draw waiting lines with the same `WrappingHStack` (progress 0), or give the sweep the natural space width; no crossfade between the two views.

### IPHONE-LYRICS-BOX-002 | High | Apple design | long press on a line
- Steps: long press a line while a song plays.
- Now: the menu shows "Share This Line…", the lifted line has no platter, sits offset over other lines, and the list keeps scrolling below, so text is doubled and unreadable (`12-context-menu.png`).
- Should be: an opaque preview card (`elevatedSurface #161619`, radius 12 continuous) of the pressed line; auto-scroll held while the menu is open.
- Rule: `context-menus.md` (preview of the content); theme.md "Content is solid".
- Source: `WordSyncedLyricsView.swift:116-128`, `:151-156`.
- Fix: `.contextMenu { … } preview: { card }` or `.contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))`.

### IPHONE-LYRICS-BOX-003 | High | type | lyrics at accessibility-XXXL
- Steps: `content_size accessibility-extra-extra-extra-large` with the box open (`17-ax-xxxl.png` against `15-seek-paused.png`).
- Now: one lyric line is 47 tap-space units (26 pt) high against 45 (25 pt) at Large, about 4 % more. The page behind grows about 75 %.
- Should be: lyrics, which are the content of the box, follow Dynamic Type at least to `.accessibility2`; only the fixed header and footer stay capped.
- Rule: `typography.md` Supporting Dynamic Type; theme.md "text style on touch".
- Source: `RootSplitView.swift:1022` (`.chromeTextSize()` on the whole box), `Theme/TouchDesign.swift:63-65`.
- Fix: move the cap to the header and footer and give the lyric list `.pageTextSize()`.

### IPHONE-LYRICS-BOX-004 | High | accessibility | waiting and sung lines
- State: playing; also after scrolling, and with Increase Contrast.
- Now (sampled): line three back `#4D4F52` on `#1A1C20` = 2.08:1; scrolled away from the sung line = 2.10:1; with Increase Contrast a past line = 2.51:1 (`05-active-line.png`, `13-scrolled.png`, `18-increase-contrast.png`). Lines are 21 pt bold.
- Should be: 3:1 or more for every readable line; higher with Increase Contrast.
- Rule: theme.md Apple rules 7 and 9; `accessibility.md` Vision.
- Source: `WordSyncedLyricsView.swift:496-505`.
- Fix: floor the opacity at .45, and at .6 when `colorSchemeContrast == .increased`.

### IPHONE-LYRICS-BOX-005 | Medium | accessibility | footer buttons
- State: synced lyrics.
- Now: seven 44 pt hit areas are drawn 34 to 38 pt apart. Reload x 132-176 pt and Translate 166-210 pt share 10 pt; Translate/Share and Earlier/Reset/Later share 6 pt (tree frames, `04-synced.png`).
- Should be: 44 pt areas that do not overlap.
- Rule: theme.md "Finger area 44 pt on touch"; `buttons.md` Best practices (hit region).
- Source: `WordSyncedLyricsView.swift:179`, `:247`, `:272`; `Theme/TouchDesign.swift:39-46`.
- Fix: seven areas need 308 pt and the box has about 270; move the offset stepper to its own row or into a menu.

### IPHONE-LYRICS-BOX-006 | Medium | accessibility | box over the page (needs device check with VoiceOver)
- Now: page rows stay in the accessibility tree while the box covers part of the page. A hit test at the centre of Reset or Later returns the list row behind ("Learning English with Aly and Tina…"), and "Later by 0.2s" is listed after all lyric lines, away from Earlier and Reset. Touch taps do reach the buttons.
- Should be: VoiceOver reads tabs, lyrics, then the footer in order, and never an element hidden under the box.
- Rule: `voiceover.md` (order and hidden content).
- Source: `RootSplitView.swift:313-335`, `WordSyncedLyricsView.swift:270-314`.
- Fix: make the box a contained accessibility element with `.isModal`, or hide the covered content; keep the stepper one contained group.

### IPHONE-LYRICS-BOX-007 | Medium | accessibility | "Reset Timing Offset"
- Steps: tap + twice (shows +0.4s, `06-offset.png`).
- Now: the tree gives the label "Reset Timing Offset" with no value, so the offset is not spoken.
- Should be: value "+0.4 seconds".
- Rule: `voiceover.md` (describe state).
- Source: `WordSyncedLyricsView.swift:283-299`.
- Fix: `.accessibilityValue(...)` with the offset.

### IPHONE-LYRICS-BOX-008 | Medium | hierarchy | lines before the first line is sung
- State: song just started, no active line (`04-synced.png`, Thai `19-thai-reduce.png`).
- Now: first line 3.25:1 (opacity .34), second line 7.43:1 (.64). The next line to be sung is the dimmest of the two.
- Should be: the first line brightest, fading down the list.
- Source: `WordSyncedLyricsView.swift:102`, `:499-504` (distance 0 falls to the far-line value).
- Fix: when `activeIndex` is nil use `distance = idx + 1`.

### IPHONE-LYRICS-BOX-009 | Low | consistency | source icon in the footer
- Now: an accent-coloured waveform or quote icon sits first inside the button capsule, does nothing, and the source name is hidden in this 300 pt box. It reads as a selected button.
- Should be: secondary grey `#8E8E93` and outside the button group, or the name shown on its own caption line.
- Rule: theme.md "accent only for the main action".
- Source: `WordSyncedLyricsView.swift:181-194`, `:167-168`.

### IPHONE-LYRICS-BOX-010 | Medium | wording and state | no track, and no lyrics found
- Steps: open the box with nothing playing (`01-empty-no-track.png`); play a song with no lyrics (`02-playing.png`).
- Now: description 3.1:1 (`#716567` on `#231718`, and `#71686B` on `#241C1E`). "No lyrics were found for this song." has no next step; Reload exists only when lyrics exist.
- Should be: description `#8E8E93` or lighter at 4.5:1; with a track, a "Try Again" button.
- Rule: theme.md Apple rule 7; `writing.md` (empty states give a next step).
- Source: `WordSyncedLyricsView.swift:53-60`.

### IPHONE-LYRICS-BOX-011 | Low | layout | insets and footer corners
- Now: tabs and hairline 14 pt from the box edge, lyric text about 18 pt, footer about 17 pt at the sides and 12 pt below; footer capsule radius about 16 pt inside a 22 pt box.
- Should be: one inset (14 pt) on all sides of header, lyrics and footer; concentric capsule.
- Rule: theme.md Apple rule 5; `layout.md`.
- Source: `RootSplitView.swift:998-1010`, `WordSyncedLyricsView.swift:136`, `:316-317`.

### IPHONE-LYRICS-BOX-012 | Low | wording | "Already in en" (read in source, not reached on screen)
- Now: the message inserts the language code.
- Should be: "Already in English" (`Locale.current.localizedString(forLanguageCode:)`), in a localised string.
- Source: `WordSyncedLyricsView.swift:415`.

### IPHONE-LYRICS-BOX-013 | Low | theme | footer and status text colours
- Now: white at .90, .84, .68, .62.
- Should be: `RushTheme` primary white and secondary `#8E8E93`.
- Rule: theme.md "Text: white, #8E8E93".
- Source: `WordSyncedLyricsView.swift:47`, `:191`, `:198`, `:215`, `:234`, `:295`, `:342`.

## Bugs

### B1 | Medium | Translate Lyrics fails
- Steps: play "Never Gonna Give You Up" (Rick Astley), or the Thai song "เด้อ" (JOEY PHUWASIT); tap Translate.
- Expected: English lyrics say they are already in English; Thai lyrics are translated.
- Actual: both show "Couldn't translate these lyrics. Try again." (`08-translate.png`, `20-thai-translate.png`). The message stays until Reload or a track change.
- Source: `WordSyncedLyricsView.swift:408-421`, `rust/crates/kres-ffi/src/lib.rs:436`.
- Likely cause: not diagnosed; the request behind `LyricsRepository::translate` returns an error.

### B2 | Medium | auto-scroll pulls the reader back
- Steps: scroll the lyrics while the song plays; wait for the next line.
- Expected: the list stays where the reader put it for a while, or offers a way back.
- Actual: at the next line it jumps to the sung line (`13-scrolled.png`, then `14-after-scroll.png`).
- Source: `WordSyncedLyricsView.swift:151-156`.
- Likely cause: `scrollTo` on every index change, with no check for a user scroll.

## Controls used

| Control | Result |
|---|---|
| Lyrics button on the pill | Opens the box (used again to reopen) |
| Pause on the pill | Pauses; the word sweep freezes |
| Queue tab | Tapped to switch |
| Lyrics tab | Tapped to switch back |
| Close | Box closes |
| Scroll lyrics | Scrolls; pulled back (B2) |
| Tap a line | Seeks to it |
| Long press a line | Menu opens (002) |
| Share This Line… | Share sheet with that line selected |
| Reload Lyrics | Reloads, clears the translate error |
| Translate Lyrics | Fails (B1) |
| Share Lyrics as a Card or Clip | Sheet opens |
| Later by 0.2s | +0.2 s each tap |
| Earlier by 0.2s | -0.2 s |
| Reset Timing Offset | Back to +0.0s |
| Share sheet: Square | Selected |
| Share sheet: Color | Tapped |
| Share sheet: Dark | Selected |
| Share sheet: a lyric line | Added to the card |
| Share sheet: Done | Closes |

States seen: nothing playing, no lyrics found, word-synced, line-synced Thai, paused, offset changed, translate error.
Modes: largest text, Increase Contrast, system light (the simulator was in light all along; the app stays dark), Reduce Motion and Reduce Transparency together (simulator defaults; box is solid, `19-thai-reduce.png`). All settings were put back.

## Not executed
- Copy and Share… in the share sheet: they write to the clipboard or send.
- Loading state ("Fetching lyrics…"): lyrics arrived before a screenshot caught it.
- Plain (unsynced) lyrics, instrumental dots, right-aligned and backing lines: no song met had them.
- Box opening animation and frame rate: needs device check.
- Desktop Lyrics button: Mac only.
- Full-screen player lyrics pane: not this screen.
- Signed-in state: by order.
- Other iPhone sizes: by order.
