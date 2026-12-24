# Audio Labs, iPhone 18 Pro, Round 1

Simulator 1ABAA0ED-EB30-4DB9-94FA-4A50571D74D0, iOS 27.3, build `r1.app`, signed out. Frames come from the accessibility tree (721 units = 402 pt).
Screenshots are in `audit/round-1/screenshots/iphone/audio-labs/`. `ALS` = `Sources/KresUI/Shared/Player/AudioLabsSheet.swift`.

**Result: FAIL.** Lowest score 2.

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Base `#0B0B0D`, card `#161619` and text colours match; gutter is 20/22 pt, not 24; headroom uses system orange; card radius 14 |
| Layout | 2 | Rows move when Reset, the timer text or a preset name appears; equalizer labels break at the largest text size |
| Hierarchy | 4 | Title, then Done, then four clearly separated cards |
| Type | 2 | Frequencies wrap into "12/5", "25/0", "16/K"; speed chips shrink unevenly |
| Consistency | 3 | Two selected styles; the equalizer switch is not where the other switches are |
| Feedback | 3 | Values update at once; a disabled equalizer looks disabled but accepts drags |
| Accessibility | 2 | Largest text size fails; accent button text 4.06:1; speed slider reports 0.33 |
| Motion | 4 | No decorative motion on the sheet; Reduce Motion run showed nothing different. Frame rate: needs device check |
| Apple design | 3 | Standard sheet, swipe dismiss and controls work; Dynamic Type and target size fall short |

## Controls used

| Control | Result |
|---|---|
| Entry: full-screen player top-right button, then "Audio Labs" in "Audio & Playback" | Sheet opens |
| Entry: More Options > Audio Labs (Cover tab) | Sheet opens |
| Entry: Settings > Playback > Open… | Nothing happens. Known, BUG-001; not logged again |
| Done | Closes, returns to the player |
| Swipe down | Closes |
| Speed slider | Dragged to 0.5x |
| Chips 0.75x, 1x, 1.25x, 1.5x, 2x | Each tapped; value and selection update |
| Reset (speed) | Back to 1x |
| Sleep Timer Off, 15m, 30m, 60m, End | Each tapped; "14:59 remaining" for 15m, "Stops at end of track" for End |
| Skip Silence | Disabled, tap does nothing |
| 10-Band Equalizer switch | On and off |
| Preset menu | Opened, all 7 items listed; chose Bass Boost and Flat |
| Band slider (500 Hz) | A swipe meant to scroll set it to +12; a tap at the middle set it back to 0 |
| Vibrant Bass | Disabled with equalizer off; dragged to 10 with it on |
| Prevent Distortion | Off and on; badge read 0.0 dB and -12.4 dB |
| Spatial Sound switch | On and off |
| Spatial Off, Studio, Wide Stage, Concert Hall | Each tapped |
| Largest text size | Run, screenshots 09 to 11 |
| Increase Contrast with system light mode | Run, screenshot 12; sheet stays dark |
| Reduce Motion and Reduce Transparency | Set with `defaults write`, app relaunched, screenshot 14; no visible change. Keys removed afterwards |

Not executed: "Choose .wav IR…" (not offered on iPhone); double tap to reset a band (not proven, two separate taps only); pressed states (no capture possible while holding); the timer running out; audible effect of any setting; VoiceOver; preset items other than Flat and Bass Boost; other iPhone sizes; signed-in state. The sheet has no text field, so the form tests do not apply. It has no loading, empty, error or no-results state.

Settings were put back: speed 1x, timer Off, equalizer off and Flat, bass 0, Prevent Distortion on, Spatial off with Studio; text size large, dark, Increase Contrast off.

## Findings

### IPHONE-AUDIO-LABS-001: Equalizer labels break apart at the largest text size
- Severity: High. Category: type, accessibility. Element: the 10 band columns.
- State: content size AX5. Steps: set the size, open Audio Labs, scroll to the equalizer.
- Now: each column is about 34 pt wide, so "125", "250", "500", "16K" wrap to "12/5", "25/0", "50/0", "16/K"; gain values sit on two different baselines.
- Should be: every label on one line and all values on one baseline.
- Rule: Apple `typography.md`, Dynamic Type support; brief point 5.
- Screenshots: `09-xxxl-top.png`, `10-xxxl-eq.png`. Source: ALS:172-203.
- Fix: limit the band labels and values to `.dynamicTypeSize(...DynamicTypeSize.xLarge)` with `lineLimit(1)`, and offer the large content viewer; or list the bands as horizontal rows at accessibility sizes.

### IPHONE-AUDIO-LABS-002: Controls move under the finger when a value changes
- Severity: Medium. Category: layout. Element: speed header, sleep timer, equalizer header.
- Now: Reset appearing pushes the slider and chips down 11 pt (slider y 419 to 439 units). The timer text adds 21 pt above the segments (688 to 725 units). The equalizer switch jumps sideways with the preset name ("Flat" to "Bass Boost" narrows the row by 57 pt, 469 to 367 units).
- Should be: fixed positions.
- Rule: Apple `layout.md`, consistent layout.
- Screenshots: `02-sheet-top.png`, `04-speed-125.png`, `05-sleep-15m.png`, `07-eq-bass-boost.png`. Source: ALS:49-55, 89-98, 140-169.
- Fix: keep Reset in the layout with `.opacity(0)` and disabled at 1x, or give the header a 44 pt minimum height; put the timer text on the title line; put the preset menu on its own line or give it a fixed width.

### IPHONE-AUDIO-LABS-003: White on the accent is below 4.5:1
- Severity: Medium. Category: accessibility, theme. Element: Done, selected speed chip.
- Now: white on `#CE5A46` is 4.06:1 (sampled); the text is about 15 pt. Black on the same fill is about 5.2:1.
- Should be: the colour that reads better, at least 4.5:1.
- Rule: `theme.md` "Text on accent: white or black, whichever reads better"; Apple rule 7.
- Screenshot: `02-sheet-top.png`. Source: `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:15-19` (keeps white down to 2.6:1).
- Fix: compare the two ratios and take the larger. This is shared by all accent buttons.

### IPHONE-AUDIO-LABS-004: Equalizer sliders are narrower than a finger target
- Severity: Medium. Category: target size. Element: 10 band sliders.
- Now: 28 pt wide (50 units), column pitch 34 pt; thumb 14 pt.
- Should be: 44 pt where possible; at least the whole column.
- Rule: `theme.md` "Finger area: 44 pt on touch". Apple's minimum of 28 pt is met.
- Screenshot: `02-sheet-top.png`. Source: ALS:194-195, 370-377.
- Fix: put the content shape on the full column (`.frame(maxWidth: .infinity)` before `.contentShape`) and set HStack spacing to 0 on touch.

### IPHONE-AUDIO-LABS-005: A red dash shows through every thumb while the equalizer is off
- Severity: Low. Category: visual state. Element: band thumbs.
- State: equalizer off, gain 0.
- Now: the 2 pt minimum accent fill is visible through the 45 % opaque thumb.
- Should be: a solid grey thumb with no accent.
- Rule: `theme.md` accent is for the main action; a disabled control should not show an active colour.
- Screenshot: `02-sheet-top.png`. Source: ALS:196, 364-368.
- Fix: draw no fill when `value == 0`, and add `.compositingGroup()` before the opacity.

### IPHONE-AUDIO-LABS-006: Speed slider is announced as a fraction
- Severity: Medium. Category: accessibility presentation. Element: Playback Speed and Vibrant Bass sliders.
- Now: the accessibility tree reports "0.3333" at 1x, "0.5" at 1.25x, and "1" for bass 10.
- Should be: "1x", "10 of 10", as the code intends.
- Rule: Apple `voiceover.md`, describe values. Confirm with VoiceOver: needs device check.
- Screenshot: `02-sheet-top.png`. Source: ALS:66-67, 221-224.
- Fix: verify on a device; if the value is ignored, wrap with `accessibilityRepresentation` or an adjustable element like the band sliders.

### IPHONE-AUDIO-LABS-007: Sleep Timer segments stop short of the card edge
- Severity: Low. Category: layout. Element: sleep timer picker.
- Now: fixed 280 pt, leaving about 53 pt empty on the right; Spatial Sound segments fill the card. Height is 31 pt.
- Should be: full card width; 44 pt finger area.
- Rule: `theme.md` finger area; consistency with the picker below.
- Screenshot: `02-sheet-top.png`. Source: ALS:116.
- Fix: apply the 280 pt frame on the Mac only.

### IPHONE-AUDIO-LABS-008: Side margins do not match the theme or each other
- Severity: Low. Category: spacing, theme.
- Now: header inset 22 pt, cards 20 pt.
- Should be: gutter 24 for both.
- Rule: `theme.md` Metrics, gutter 24.
- Screenshot: `02-sheet-top.png`. Source: ALS:31, 299.
- Fix: use the gutter token in both places.

### IPHONE-AUDIO-LABS-009: Two different looks for "selected"
- Severity: Low. Category: consistency. Element: speed chips against the two segmented pickers.
- Now: chips use an accent fill with a glow; segments use a grey thumb. With Done, two accent fills compete in one view.
- Should be: accent for Done only; a neutral selected fill on the chips.
- Rule: `theme.md` "accent only for the main action"; Apple rule 3.
- Screenshot: `02-sheet-top.png`. Source: ALS:74.
- Fix: a neutral selected variant of `.rush`.

### IPHONE-AUDIO-LABS-010: The equalizer switch sits in the middle of its row
- Severity: Low. Category: consistency. Element: "10-Band Equalizer" row.
- Now: switch, then the preset menu at the trailing edge. The other three switch rows end with the switch (Prevent Distortion ends with its badge).
- Should be: switch trailing; preset on its own "Preset" row.
- Rule: Apple `toggles.md`, list row placement.
- Screenshot: `02-sheet-top.png`. Source: ALS:140-169.
- Fix: two rows.

### IPHONE-AUDIO-LABS-011: Speed chips use different text sizes at the largest text size
- Severity: Low. Category: type.
- State: AX5.
- Now: "0.75x" and "1.25x" are visibly smaller than "1x", "1.5x", "2x".
- Should be: one size; wrap to a second line of chips.
- Rule: Apple `typography.md`, keep hierarchy when text grows.
- Screenshot: `09-xxxl-top.png`. Source: `Sources/KresUI/Shared/Theme/RushButtonStyle.swift:51-52` (`minimumScaleFactor(0.6)`), ALS:69-76.
- Fix: a wrapping layout for the chips.

### IPHONE-AUDIO-LABS-012: The header takes much of the sheet at the largest text size
- Severity: Low. Category: layout.
- State: AX5.
- Now: the fixed header, with a three-line description, is about 180 pt tall and does not scroll. Prevent Distortion wraps to seven lines beside its switch and badge.
- Should be: only title and Done fixed; description scrolls; badge below the row.
- Rule: Apple `typography.md`, keep content readable at large sizes.
- Screenshots: `09-xxxl-top.png`, `10-xxxl-eq.png`. Source: ALS:16-32, 230-252.
- Fix: move the description into the ScrollView; use `labsRow` for the distortion row.

### IPHONE-AUDIO-LABS-013: Wording
- Severity: Low. Category: wording.
- Now: "Skip Silence, Coming soon" shows a feature that does not exist; "End" does not say end of what; "15m" reads as metres; the Spatial Sound picker has "Off" beside an Off switch, so the switch can be on while the choice is Off.
- Should be: remove the Skip Silence row until it works; "15 min", "30 min", "1 hr", "End of Song"; drop "Off" from the spatial choices.
- Rule: Apple `writing.md`, clear labels.
- Screenshots: `02-sheet-top.png`, `08-spatial-on.png`. Source: ALS:108-112, 121-133, 271-275.
- Fix: as above.

### IPHONE-AUDIO-LABS-014: Increase Contrast does not change the app's own colours
- Severity: Low. Category: accessibility.
- State: Increase Contrast on.
- Now: secondary text stays `#8E8E93` and card hairlines stay white 12 %; only system controls change.
- Should be: brighter secondary text and stronger hairline (18 %).
- Rule: `theme.md` Apple rule 9.
- Screenshot: `12-increase-contrast-light.png`. Source: `Sources/KresUI/Shared/Theme/RushTheme.swift:22-30`.
- Fix: contrast-aware tokens.

## Bugs

### B1: Scrolling over the equalizer changes a band
- Severity: High.
- Steps: open Audio Labs, choose Bass Boost, start an upward swipe on the 500 Hz column.
- Expected: the sheet scrolls and no gain changes.
- Actual: the sheet did not scroll; 500 Hz went from 0 to +12 and the preset became Custom. By the code, the same drag also switches a disabled equalizer on (not run).
- Where: ALS:385-398, `DragGesture(minimumDistance: 0)` sets the value on first touch.
- Likely cause: the zero-distance drag wins over the ScrollView. The columns cover almost the full card width.

The `Open…` button in Settings still does nothing on this build. It is BUG-001 and is not logged again.

## Skills called
`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`
