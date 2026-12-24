# Player bar: iPhone, Round 1

Device: iPhone 18 Pro simulator (402 × 874 pt, iOS 27.3), signed out. The full bar at the bottom of Home. The small pill
is a separate screen. Paths below start at `Sources/KresUI/`. Screenshots are in `../../screenshots/iphone/player-bar/`.

**Result: FAIL** (lowest score 2).

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Play is a 12 pt rounded rectangle, not a capsule or circle; a spring outside `RushMotion` |
| Layout | 3 | Idle subtitle is cut at the default text size; finger areas of the transport buttons overlap |
| Hierarchy | 3 | On a dark-blue cover the main button and the progress fill disappear into the bar |
| Type | 3 | Text stops growing at xLarge and there is no Large Content Viewer |
| Consistency | 3 | Cover corner is `.circular`, the bar is `.continuous`; idle shows enabled and disabled controls with no logic |
| Feedback | 3 | Press circle and hold-to-seek work; idle controls look live and do nothing |
| Accessibility | 2 | Progress fill 1.15:1 and Play fill 1.02:1 on a blue cover; unfilled track 1.7:1 also with Increase Contrast |
| Motion | 4 | Bar-to-pill change is skipped under Reduce Motion (from code); smoothness `needs device check` |
| Apple design | 3 | Clear glass under text when idle |

## Controls used

| Control | Action | Result |
|---|---|---|
| Song title and cover | tap, playing | Full-screen player opens |
| Song title and cover | tap, idle | Nothing |
| Previous | tap, playing | Back to 0:01 |
| Previous | hold 2 s | Rewinds (2:02 to 1:23) |
| Previous | tap, idle | Nothing |
| Play / Pause | tap, playing and paused | Toggles |
| Play | tap, idle | Nothing |
| Next | tap, playing | Next song |
| Next | hold 12 s | Seeks to the end, then stuck (Bugs) |
| Next | tap, idle | Nothing |
| Full-Screen Player | tap, playing | Opens |
| Playback Position | drag both ways | Seeks; a right drag near the left edge also opens the side menu (Bugs) |
| Playback Position | drag, idle | Thumb and time move with no song (Bugs) |
| Bar background, strip below the thumb row | tap, playing | Nothing, no click-through |
| Page scroll | down, up, back to top | Bar becomes the pill and returns |

Modes: default text, largest text, Increase Contrast, Reduce Transparency with Reduce Motion (bar turns solid),
system light mode (bar stays dark, as intended). Settings were put back. The simulator volume was lowered by 12 steps
and left low.

**Not executed:** error state (no way to cut the network for one simulator); loading spinner (not captured); Private
Session eye icon (needs a settings change); like, shuffle, repeat, lyrics, queue, AirPlay, volume and Audio Labs (not
in the bar at this width); signed-in state; other screen sizes (by order); VoiceOver running for real; frame rate
(`needs device check`).

## Findings

### IPHONE-PLAYER-BAR-001: a dark cover colour makes progress and Play vanish
- Severity: High. Category: colour, contrast. Element: progress fill, Play/Pause fill.
- Size, mode, state: 402 pt, default, playing a song with a dark-blue cover.
- Steps: play "ไม่ได้ตั้งตัว (Without Goodbye)".
- Now: fill `#0E1BAD` on bar `#2E2B45` = 1.15:1; fill against empty track `#515065` = 1.51:1; Play fill `#141EA2`
  against the bar beside it `#443553` = 1.06:1.
- Should be: at least 3:1 against the bar for the accent. Lift the extracted accent's luminance until it passes.
- Rule: `accessibility.md` contrast; `theme.md` "Contrast 4.5:1 up to 17 pt, 3:1 from 18 pt or bold" (3:1 for
  non-text is WCAG 1.4.11).
- Screenshot: `02-playing-loading.png`.
- Source: `Shared/Theme/ArtworkPalette.swift:119-123` (floor is HSB brightness 0.68, which is very dark for blue).
- Fix: clamp the accent by relative luminance, not by HSB brightness.

### IPHONE-PLAYER-BAR-002: unfilled track is faint and ignores Increase Contrast
- Severity: Medium. Category: contrast. Element: scrubber track.
- State: all; checked idle, playing, paused, Increase Contrast.
- Now: white 18 %, 1.64:1 to 1.75:1 against the bar; same with Increase Contrast.
- Should be: 3:1, at least under Increase Contrast.
- Rule: `theme.md` Apple rule 9; WCAG 1.4.11.
- Screenshot: `11-increase-contrast.png`.
- Source: `Shared/Theme/RustGlassEngine.swift:625`.
- Fix: raise the track's opacity when `colorSchemeContrast == .increased`, and to about 30 % otherwise.

### IPHONE-PLAYER-BAR-003: idle controls look enabled
- Severity: Medium. Category: visual state. Element: title button, Previous, Play, Next, scrubber.
- State: idle ("Not Playing").
- Steps: launch and tap each.
- Now: Previous, Play and Next are full white, the scrubber thumb is solid and draggable; none does anything useful.
  Only Full-Screen Player is dimmed and disabled (3.17:1).
- Should be: all of them `.disabled(!hasTrack)` with the same dimmed look.
- Rule: `buttons.md` states; `feedback.md`.
- Screenshot: `01-idle-home.png`, `14-idle-scrubbed-clear-glass.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:371-450` and `:612`.
- Fix: disable the transport cluster and the scrubber when there is no track.

### IPHONE-PLAYER-BAR-004: clear glass under the idle bar's text
- Severity: Medium. Category: glass. Element: bar surface.
- State: idle, page content behind.
- Now: material `.clear`; song rows and covers show through behind the title, subtitle and times.
- Should be: `.regular`, as when playing.
- Rule: `theme.md` Apple rule 2 (regular for text-heavy surfaces, clear only over rich media with dimming).
- Screenshot: `14-idle-scrubbed-clear-glass.png`, `01-idle-home.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:201`.
- Fix: always use `.regular`; keep the tint only when there is a track.

### IPHONE-PLAYER-BAR-005: idle subtitle is cut off
- Severity: Medium. Category: wording. Element: subtitle.
- State: idle, default text size.
- Now: "Select a track to start..." (the string is "Select a track to start KresMusic").
- Should be: a line that fits, such as "Choose a song to play". The app also says "song" elsewhere.
- Rule: `writing.md`; `typography.md` (avoid truncation).
- Screenshot: `01-idle-home.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:307`.
- Fix: shorten the string and update its translations.

### IPHONE-PLAYER-BAR-006: large text is capped with no other way to read it
- Severity: Medium. Category: accessibility, type. Element: title, artist, times.
- State: `accessibility-extra-extra-extra-large`.
- Now: the title grows about 12 % and stops at xLarge; no Large Content Viewer.
- Should be: keep the cap for the fixed bar, and add `accessibilityShowsLargeContentViewer` to its labels and buttons.
- Rule: `accessibility.md` text size; `typography.md` Dynamic Type.
- Screenshot: `10-largest-text.png`.
- Source: `Shared/Theme/TouchDesign.swift:63-65`, applied at `Shared/RootSplitView.swift:119`.
- Fix: add the large content viewer on the bar.

### IPHONE-PLAYER-BAR-007: Play is a rounded rectangle
- Severity: Low. Category: theme, shape. Element: Play/Pause.
- Now: 40 × 36 pt, radius 12; the full-screen player's Play is a circle.
- Should be: circle or capsule.
- Rule: `theme.md` "Buttons: capsule, circle for icons".
- Screenshot: `05-paused.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:403`.
- Fix: `shape: .circle`.

### IPHONE-PLAYER-BAR-008: corners are not concentric
- Severity: Low. Category: corners. Element: bar and cover.
- Now: bar radius 24 `.continuous`, 12 pt from the sides and 10 pt from the bottom of a much rounder screen; cover
  radius 10 `.circular`, inset 14 pt / 10 pt.
- Should be: `.continuous` on the cover; bar radius concentric with the display (for example
  `ConcentricRectangle` with a minimum of 24).
- Rule: `theme.md` Apple rule 5.
- Screenshot: `01-idle-home.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:171`, `:223`.
- Fix: as above.

### IPHONE-PLAYER-BAR-009: finger areas of the transport buttons overlap
- Severity: Low. Category: target size. Element: Previous, Play, Next, Full-Screen.
- Now: each area is 44 pt, centres are 41, 41 and 39 pt apart, so neighbours overlap by 3 to 5 pt.
- Should be: centres at least 44 pt apart.
- Rule: `theme.md` Apple rule 6; `accessibility.md` control size.
- Screenshot: `05-paused.png` (frames from the accessibility tree).
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:249`, `:372`.
- Fix: widen the spacing and take the room from the title, which already scrolls.

### IPHONE-PLAYER-BAR-010: scrolling title is chopped at its left edge
- Severity: Low. Category: type, visual. Element: long title.
- State: playing a long Thai title.
- Now: letters are cut hard at the leading edge while scrolling; only the trailing edge fades.
- Should be: the same 14 pt fade on the leading edge while the text is moved.
- Rule: judgment; consistency of the two edges.
- Screenshot: `04-end-after-hold-20s.png`.
- Source: `Shared/Theme/TouchDesign.swift:205-213`.
- Fix: add a leading gradient to the mask while `offset != 0`.

### IPHONE-PLAYER-BAR-011: the cover placeholder is read by VoiceOver
- Severity: Low. Category: accessibility. Element: cover.
- State: idle.
- Now: the accessibility tree has an image labelled "Song" over the cover spot; when playing, an unlabelled image.
- Should be: hidden, as the code intends.
- Rule: `voiceover.md` (hide decorative images).
- Screenshot: `01-idle-home.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:220-241`.
- Fix: cause not proven. Check that `.accessibilityHidden(true)` covers the placeholder inside `ArtworkImage`.

### IPHONE-PLAYER-BAR-012: spring outside the motion tokens
- Severity: Low. Category: motion. Element: bar-to-pill change.
- Now: `.spring(response: 0.48, dampingFraction: 0.86)`.
- Should be: a `RushMotion` token (`ui` is 0.38 / 0.86), or a new named one.
- Rule: `theme.md` Motion line and "Springs" drift.
- Screenshot: `08-scrolled-small.png`.
- Source: `Shared/Player/FloatingGlassPlayerBar.swift:95-97`.
- Fix: name the token.

## Bugs

### Scrubbing from near the left edge opens the side menu
- Severity: High.
- Steps: play a song; drag right on the scrubber, starting within 60 pt of the screen edge (the thumb sits there at
  the start of a song).
- Expected: only seeks.
- Actual: seeks and the side menu opens. Seen twice (start x about 50 and 45 pt); not at about 61 pt or more.
- Where: `Shared/RootSplitView.swift:138`, `State/AppFeature.swift:108`. Screenshot `07-scrub-opens-menu.png`.
- Likely cause: the page's simultaneous edge swipe takes any right drag with `startX < 60`, the bar included.

### Holding Next to the end of a song leaves the player stuck
- Severity: Medium.
- Steps: play a song; hold Next until the time reaches the end, then let go.
- Expected: the next song starts.
- Actual: stays at 3:56 / 3:56 showing Pause for about 30 s. Tapping Next recovers. Tried once.
- Where: `RushCore/Playback/DualDeckAudioEngine.swift:625-628`, `Shared/Components/GesturePrimitives.swift:362-366`.
- Likely cause: not proven; repeated seeks to the end may miss the end-of-item event.
- Screenshot `04-end-after-hold-20s.png`.

### The scrubber moves with no song
- Severity: Low.
- Steps: launch; drag the scrubber.
- Expected: nothing.
- Actual: the thumb stays where dropped and the time reads 0:01 beside "--:--".
- Where: `Shared/Player/FloatingGlassPlayerBar.swift:612` onwards.
- Likely cause: no `hasTrack` guard on the seek.
- Screenshot `14-idle-scrubbed-clear-glass.png`.

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.

HIG pages read, in part: `sliders.md`, `playing-audio.md`, `materials.md` (Liquid Glass), `buttons.md`,
`accessibility.md`, `typography.md`. `feedback.md`, `writing.md` and `voiceover.md` are cited from the skill's map and
were not opened.
