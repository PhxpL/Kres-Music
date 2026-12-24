# iPhone, Round 1: Audio Labs

Build `r1.app`. Source: `Sources/KresUI/Shared/Player/AudioLabsSheet.swift` (`ALS` below).
Device: KresAudit small, 375 x 667 pt, 2x. Screenshots: `audit/round-1/screenshots/iphone/audio-labs/`.
All sizes are in points: accessibility tree values divided by 2.

**KresAudit large was not tested.** The simulator tool had no access grant for it and nobody answered the request, so
it was not driven or captured. The responsive score covers the small phone only.

## Result: FAIL (lowest score 2)

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Page samples `#0B0B0D`, cards `#161619`, secondary text `#8E8E93`: all exact. Card corner is 14, not the proposed 12. |
| 2 | Layout | 3 | The preset menu changes row with the length of its name; cards change height when a value is set. |
| 3 | Hierarchy | 4 | Title, cards and row names read in order. |
| 4 | Typography | 3 | Preset value is drawn at 17 pt beside a 15 pt row name; two spatial names are cut at the default text size. |
| 5 | Consistency | 3 | Accent Done here, neutral Done in Settings; margins 20 and 22 against the 24 token. |
| 6 | Feedback | 4 | Values, countdown and headroom follow each change at once. |
| 7 | States | 3 | Disabled band thumbs are see-through; Spatial Sound can be on and Off together. |
| 8 | Usability | 2 | The equalizer fills the card's width and takes vertical swipes meant to scroll (bug 1). |
| 9 | Accessibility | 2 | At the largest text the equalizer breaks: labels wrap mid-number and bands are out of line. |
| 10 | Responsive | 3 | Small phone only: truncated segments and wrapping preset row. Large phone not tested. |
| 11 | Copy | 3 | "End" and "a little" do not say what happens. |
| 12 | Motion and performance | 4 | No fault seen; Reduce Motion set and the sheet opened. Frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 4 | Content is solid, glass only in the system menu; no glass on glass. |

## Controls used

| Control | Result |
|---|---|
| Settings > Playback > Open… | **Nothing happens**, bug 2 |
| Full-screen player > More Options > Audio Labs | Opens the sheet |
| Full-screen player > slider icon > popover > Audio Labs | Opens the sheet |
| Playback Speed slider | Dragged 1.25x to 2x; value and chip follow |
| Speed chips | 1.25x tapped, works. 0.75x, 1x, 1.5x, 2x not tapped |
| Reset | Back to 1x, button goes away |
| Sleep Timer | 15m, 30m, 60m, End, Off tapped; 15m and 60m count down, End says "Stops at end of track" |
| Skip Silence | Disabled, not tapped |
| 10-Band Equalizer switch | Turned off by hand; turned on by moving a band |
| Preset menu | Opened, all 7 items seen, Electronic chosen. The other presets not chosen |
| Band slider | 500 Hz moved by swipe and by tap. The other 9 bands not moved |
| Band double-tap to 0 | Inconclusive: two tool taps left +8, but their spacing is unknown. Needs a finger |
| Vibrant Bass | Dragged 0 to 5.0; disabled when the equalizer is off |
| Prevent Distortion | Turned off, headroom goes to 0.0 dB |
| Spatial Sound switch | Turned on, enables the choices |
| Spatial choices | Concert Hall and Off tapped. Studio and Wide Stage not tapped |
| Done, and swipe down on the header | Both close the sheet |

Equalizer, bass and spatial settings were still there after the app was relaunched.

**Modes, small phone:** largest text (top, equalizer, bottom); Increase Contrast and system light (bottom part only);
Reduce Motion with Reduce Transparency (top part only, set through the simulator's accessibility preferences).
System light changes nothing, as intended. All were put back, and the saved audio settings were removed.

**Not tested:** large phone; signed-in state; VoiceOver itself (only the tree was read); whether each setting is
audible (the Mac was muted); the timer reaching zero; pressed looks; frame rate. "Choose .wav IR…" was not on
screen on the phone. The sheet has no text fields, so there were no form tests.

## Findings

### IPHONE-AUDIO-LABS-001: Equalizer breaks at large text
- Severity: high. Category: accessibility, layout. Element: the 10 bands.
- State: text size accessibility-extra-extra-extra-large (the sheet caps it at accessibility1).
- Steps: set the text size, open Audio Labs, scroll to the equalizer.
- Now: "125", "250", "500" and "16K" wrap to "12/5", "25/0", "50/0", "16/K". Those bands sit 30.5 pt higher than the
  others (slider top 221.5 against 252), so levels cannot be compared.
- Should be: every label on one line and all 10 tracks with the same top.
- Rule: `ios-design-guidelines` 3.2; `theme.md` Apple rule 6.
- Screenshot: `small-12-ax5-eq.png`. Source: ALS:172-203, labels at :175 and :198.
- Fix: `.lineLimit(1)` with `.minimumScaleFactor`, or cap only the band labels with `.dynamicTypeSize(...DynamicTypeSize.xLarge)`
  as `chromeTextSize()` does.

### IPHONE-AUDIO-LABS-002: Spatial choices cut off
- Severity: medium. Category: responsive, copy. Element: Spatial Sound segmented control.
- State: default text, 375 pt wide.
- Steps: open the sheet, scroll to the end.
- Now: "Wide Sta…" and "Concert…" in segments 76.5 to 77 pt wide.
- Should be: full names.
- Rule: `segmented-controls.md`, Content, similar size in each segment.
- Screenshot: `small-06-bottom.png`. Source: ALS:271-279.
- Fix: remove the Off segment (finding 003) so three segments share the 307 pt, or use a menu picker.

### IPHONE-AUDIO-LABS-003: Two off controls that can disagree
- Severity: medium. Category: states, usability. Element: Spatial Sound switch and its Off segment.
- Steps: turn Spatial Sound on, tap Off in the choices.
- Now: switch is on in accent while the choice says Off, and no spatial effect is active by the code.
- Should be: one control for off, the switch; choices Studio, Wide Stage, Concert Hall.
- Rule: `toggles.md`, Best practices, clearly identify what the toggle affects.
- Screenshot: `small-07-spatial-on-off.png`. Source: ALS:259-279; `Sources/RushCore/Playback/AudioDSPProcessor.swift:32-37`.
- Fix: leave `.off` out of the choices shown.

### IPHONE-AUDIO-LABS-004: Preset menu and switch jump about
- Severity: medium. Category: layout. Element: equalizer header row.
- Steps: change the preset from Custom to Electronic.
- Now: Flat and Custom sit beside the switch, whose right edge moves (271 pt with Flat, 239.5 with Custom).
  Electronic drops to its own row, the switch goes to the card's edge and the bands move down 38 pt.
- Should be: the same place for every preset.
- Rule: `ios-design-guidelines` 1.4, flexible layouts.
- Screenshots: `small-01-top.png`, `small-05-scroll-over-eq.png`, `small-10-reopened.png`. Source: ALS:140-169, :313-321.
- Fix: on touch always give the preset its own row, with a "Preset" name at the left.

### IPHONE-AUDIO-LABS-005: Preset value larger than its row name
- Severity: low. Category: typography. Element: preset menu label.
- State: default text.
- Now: the value looks like 17 pt regular (judged from the screenshot), beside "10-Band Equalizer" at 15 pt semibold.
- Should be: `.kres(13)`, which is 15 pt subheadline on touch.
- Rule: `theme.md` Type; `T/TouchDesign.swift:6-19`.
- Screenshot: `small-01-top.png`. Source: ALS:149-168.
- Fix: a `Menu` with its own label in `.kres(13)`, if the picker ignores `.font`.

### IPHONE-AUDIO-LABS-006: Cards change height when a value is set
- Severity: low. Category: layout, feedback. Elements: Reset, sleep timer status.
- Steps: tap 1.25x; tap 15m.
- Now: Reset appears and moves the chips down 11 pt under the finger. The timer line appears and moves the
  segments down 21 pt.
- Should be: 0 pt of movement for the control just tapped.
- Rule: `ios-design-guidelines` 8.7, feedback; `theme.md` Apple rule 8.
- Screenshots: `small-01-top.png`, `small-02-speed-changed.png`, `small-03-timer-60.png`. Source: ALS:49-55, :89-98.
- Fix: keep Reset in the layout with opacity 0 and hidden from accessibility; always show a status line, "Off" when off.

### IPHONE-AUDIO-LABS-007: White on the cover's accent is under 4.5:1
- Severity: medium. Category: accessibility. Elements: Done, chosen speed chip.
- State: song accent from the cover, here `#CB5945` as drawn. Same with Increase Contrast.
- Now: white 15 pt semibold on `#CB5945` is 4.15:1; the 13 pt chip on `#CC5A47` is 4.1:1.
- Should be: 4.5:1 or more. Black at 86 % on the same fill computes to about 4.5:1.
- Rule: `theme.md` Text on accent, "whichever reads better", and Apple rule 7.
- Screenshots: `small-01-top.png`, `small-14-increase-contrast.png`. Source: `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:16-20`,
  which keeps white down to 2.6:1.
- Fix: choose the higher of the two ratios. This is app-wide, so decide it once.

### IPHONE-AUDIO-LABS-008: Disabled band thumbs are see-through
- Severity: low. Category: states. Element: band thumbs with the equalizer off.
- Now: opacity 0.45 on each layer shows the accent bar through the thumb (`#B89792` on `#7F7F81`).
- Should be: a solid dimmed thumb, as the Vibrant Bass slider below it has.
- Rule: `theme.md` Apple rule 10, standard components first.
- Screenshot: `small-09-eq-off.png`. Source: ALS:196.
- Fix: `.compositingGroup()` before `.opacity`.

### IPHONE-AUDIO-LABS-009: Headings and the chosen speed are not announced
- Severity: medium. Category: accessibility. Elements: "Audio Labs", card names, speed chips.
- Now: the tree gives the title and names such as "Playback Speed" as plain text, and the chosen chip has no Selected
  trait. The Settings page title and the sleep timer segments do have theirs.
- Should be: header trait on the title and card names, Selected on the chosen chip.
- Rule: WCAG 1.3.1 and 4.1.2.
- Screenshot: `small-01-top.png`. Source: ALS:18, :41, :71-75, :86.
- Fix: `.accessibilityAddTraits(.isHeader)`, and `.isSelected` when the rate matches.

### IPHONE-AUDIO-LABS-010: Side margins off the token
- Severity: low. Category: consistency. Elements: header and cards.
- Now: header text starts at 22 pt, cards at 20 pt.
- Should be: 24 pt for both, `RushTheme.pageGutter`.
- Rule: `theme.md` Metrics.
- Screenshot: `small-01-top.png`. Source: ALS:31, :299.
- Fix: use the token. It takes 8 pt from the bands' width, so do it together with finding 001.

### IPHONE-AUDIO-LABS-011: Done differs from the Settings sheet
- Severity: low. Category: consistency. Element: Done.
- Now: accent fill here, neutral fill in Settings. All changes here apply at once, so Done only closes.
- Should be: the same style on both sheets, neutral `.rush`.
- Rule: `theme.md` Buttons, accent only for the main action.
- Screenshots: `small-01-top.png`, `small-bug-settings-open-dead.png`. Source: ALS:26-29.
- Fix: `.buttonStyle(.rush)`.

### IPHONE-AUDIO-LABS-012: Copy that does not say what happens
- Severity: low. Category: copy. Elements: timer segments, Prevent Distortion.
- Now: "End" does not say of what. "Lowers the level a little" stood beside -12.0 dB.
- Should be: "Song End"; "Lowers the level so that boosts do not distort".
- Rule: `design:ux-copy`, Clear.
- Screenshots: `small-04-timer-end.png`, `small-06-bottom.png`. Source: ALS:112, :236.
- Fix: change the strings, and check that "Song End" fits its 56 pt segment; let the control fill the card if not.

### IPHONE-AUDIO-LABS-013: Vibrant Bass is disabled without a reason
- Severity: low. Category: states, usability. Element: Vibrant Bass slider.
- State: equalizer off.
- Now: the slider is dimmed, its name and value are not, and nothing says the equalizer controls it.
- Should be: a line such as "Turn on the equalizer to use this", or the slider turns it on, as the bands do.
- Rule: `design:ux-copy`, Useful.
- Screenshot: `small-09-eq-off.png`. Source: ALS:221-222.
- Fix: add the line, or set `isEQEnabled` when the slider moves.

### IPHONE-AUDIO-LABS-014: Card corner is not a proposed token
- Severity: low. Category: theme. Element: the four cards.
- Now: 14, continuous.
- Should be: 12, continuous, if the proposed `RushRadius.card` is adopted.
- Rule: `theme.md` Proposed tokens.
- Screenshot: `small-01-top.png`. Source: ALS:80, :136, :255, :297.
- Fix: use the token once it exists.

## Bugs

### 1. Scrolling over the equalizer changes the sound
- Severity: high.
- Steps: equalizer off and Flat, swipe up starting on the 500 Hz band, from y 650 to y 350.
- Expected: the sheet scrolls.
- Actual: it does not scroll. 500 Hz goes to +12 dB, the preset becomes Custom and the equalizer turns on.
- Screenshot: `small-05-scroll-over-eq.png`. Source: ALS:385-399, with :183-189.
- Likely cause: `DragGesture(minimumDistance: 0)` on each band inside the ScrollView. The bands cover nearly the
  card's whole width. A likely fix is to start the drag only on the thumb, or after a short hold.

### 2. "Open…" in Settings does nothing
- Severity: high.
- Steps: menu > Settings > Playback > Open… beside Audio Labs.
- Expected: Audio Labs opens over Settings.
- Actual: nothing in 5 taps, across two launches. Other Settings pages still opened between taps.
- Screenshot: `small-bug-settings-open-dead.png`. Source: `Sources/KresUI/Shared/Settings/SettingsPages.swift:378`, :405, :408-413.
- Likely cause: not found. Check first whether the button's action runs, then whether the `.sheet` on the
  `SettingsGroup` inside the Settings sheet is presented.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, apple-liquid-glass
