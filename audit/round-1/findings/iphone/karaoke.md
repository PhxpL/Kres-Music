# Karaoke, iPhone, Round 1

iPhone 18 Pro simulator, signed out, 402 x 874 pt, build `r1.app`. Verdict: **FAIL** (lowest score 2).
Screenshots are in `audit/round-1/screenshots/iphone/karaoke/`. Source is `Sources/KresUI/Shared/Player/KaraokeView.swift` unless said otherwise.
Frames are tap-space values from the accessibility tree divided by 1.794 to give points.

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | 32 pt side margin (gutter is 24), a hand-written `.easeInOut`, lyric white 40 % |
| Layout | 3 | Clean at `large`; "Leave Karaoke" is cut off at the largest text size |
| Hierarchy | 3 | The sung line is very clear; Play/Pause looks the same as its three neighbours |
| Type | 2 | Title, artist and lyrics keep a fixed size at the largest text size |
| Consistency | 3 | The way out differs from the full-screen player's Close in shape, side and height |
| Feedback | 3 | The word sweep and states read well; the empty state loses its controls after 3 s |
| Accessibility | 2 | Hidden controls leave the accessibility tree with no labelled way to bring them back |
| Motion | 3 | 0.3 s ease-in-out instead of `RushMotion`; no fade when play state changes visibility |
| Apple design | 3 | Switch outside a list row, 28 pt tall |

## Controls used

| Control | Result |
|---|---|
| Full-screen player > More Options > Start Karaoke | Opened Karaoke, Quieter Vocals on (`01`, `02`) |
| Tap on the background | Brought hidden controls back; a tap where Pause was hidden did not pause |
| Previous | Acted (restarted the song) |
| Pause / Play | Pause held the song and the controls stayed up (`05`) |
| Next | Went to the next song, which had no timed lyrics (`07`) |
| Start Over | Lyrics returned to the first lines |
| Quieter Vocals | Value 1 to 0, switch drawn off (`06`); audible effect not tested |
| Leave Karaoke | Returned to the full-screen player |
| Swipe down | Nothing |
| Auto-hide (3 s) | Controls, title and artist go; Leave Karaoke stays (`03`) |

States seen: before the first line (`02`), word sweep (`04`), paused (`05`), no timed lyrics (`07`, `08`), largest text (`09` to `12`), Increase Contrast (`13`), Reduce Transparency (`14`), Reduce Motion (`15`), system light appearance (the whole run; the screen stayed dark).
Settings put back: text size `large`, Increase Contrast off, Reduce Motion and Reduce Transparency keys removed. Appearance was not changed.

## Not executed

- "Fetching lyrics..." loading state: it did not stay long enough to capture.
- Pressed state of the buttons: not captured.
- Nothing-playing state: Karaoke cannot be opened without a song.
- Instrumental dots, Thai or very long lyric lines: no such song was reached.
- Reduce Motion and Reduce Transparency were set with simulator defaults while the app ran. The stills show no difference, so whether the app picked them up: `needs device check`.
- Motion smoothness and frame rate: `needs device check`.
- VoiceOver itself: not run. Judged from the accessibility tree.
- Keep-awake during a song: `needs device check`.
- Other screen sizes: not tested, by the user's order. Signed-in state: not tested.

## Findings

### IPHONE-KARAOKE-001: Hidden controls cannot be found with assistive technology
- Severity: High. Category: accessibility. Element: transport, switch, title.
- State: playing, 3 s after the last background tap.
- Steps: Start Karaoke, wait 5 s, read the accessibility tree.
- Now: the tree holds only Leave Karaoke and the lyric lines. Previous, Pause, Next, Start Over, Quieter Vocals, title and artist are gone. The only way back is an unlabelled `onTapGesture` on the background.
- Should be: with VoiceOver or Switch Control running, controls stay up; or a named accessibility action "Show Controls".
- Rule: theme.md "Finger area" and "Buttons" do not cover this; `going-full-screen.md` > Best practices (controls persistently available or easy to reveal); `accessibility.md`.
- Screenshot: `03-karaoke-hidden.png`. Source: `:25-30`, `:39-49`.
- Fix: skip the 3 s hide when `accessibilityVoiceOverEnabled` or `accessibilitySwitchControlEnabled`, and add `.accessibilityAction(named: "Show Controls")`.

### IPHONE-KARAOKE-002: Title, artist and lyrics ignore text size
- Severity: High. Category: type. Element: heading and lyric lines.
- Size: `accessibility-extra-extra-extra-large`.
- Now: title frame 149 x 41 pt and lyric line height 26 pt, the same as at `large`. Buttons, switch label and empty state grow around them, so the title is the smallest text on the screen.
- Should be: `.kres` / text-style fonts for title (headline) and artist (footnote), lyric size scaled with `@ScaledMetric`, with a sensible cap.
- Rule: theme.md "Type: `.kres`: exact size on Mac, text style on touch"; `typography.md` (support Dynamic Type).
- Screenshot: `09-xxxl-first.png`, `12-xxxl-lyrics.png`. Source: `:53`, `:99`, `:109`, `:111`.
- Fix: replace the four `.system(size:)` uses on touch.

### IPHONE-KARAOKE-003: "Leave Karaoke" is cut off at the largest text
- Severity: High. Category: layout. Element: Leave Karaoke button.
- Size: `accessibility-extra-extra-extra-large`.
- Now: reads "Leave Ka..." in a 160 x 65 pt capsule.
- Should be: the whole label, or an icon-only circle with the label kept for VoiceOver.
- Rule: `typography.md` (keep text from truncating as size grows).
- Screenshot: `09-xxxl-first.png`, `12-xxxl-lyrics.png`. Source: `:118-121`; `Shared/Theme/RushButtonStyle.swift:51-52`.
- Fix: `.labelStyle(.iconOnly).buttonStyle(.rushIcon)` on touch.

### IPHONE-KARAOKE-004: Empty state hides the song and the controls it asks for
- Severity: Medium. Category: feedback. Element: "No Timed Lyrics".
- State: playing a song without timed lyrics.
- Now: after 3 s only the message and Leave Karaoke remain. The message says "Try another one", but Next is hidden and the screen does not say which song has no lyrics.
- Should be: controls and heading stay while there are no lyrics to watch (same for loading).
- Rule: `going-full-screen.md` > Best practices (keep essential controls visible); `writing.md` (empty states point to the next action).
- Screenshot: `07-no-timed-lyrics.png` (hidden), `08-empty-controls.png` (shown). Source: `:25`, `:68-74`.
- Fix: `isShown = showsControls || !engine.isPlaying || appState.currentLyrics?.isSynced != true`.

### IPHONE-KARAOKE-005: Quieter Vocals is a small switch outside a list
- Severity: Medium. Category: Apple design / target size. Element: Quieter Vocals.
- Size: all.
- Now: accessibility frame 180 x 28 pt (281 x 47 pt at the largest text, where the switch itself stays small).
- Should be: a toggle button (capsule, filled when on), at least 44 pt tall, like the other controls.
- Rule: theme.md "Finger area: 44 pt on touch"; `toggles.md` > Mobile (switch only in a list row).
- Screenshot: `02-karaoke-controls.png`. Source: `:138-144`.
- Fix: `.toggleStyle(.button)` drawn with the `.rush(isSelected:)` look on touch.

### IPHONE-KARAOKE-006: Exit control does not match the full-screen player
- Severity: Medium. Category: consistency. Element: Leave Karaoke.
- Now: text capsule 153 x 44 pt at top right, top edge 113 pt. The full-screen player it opens from has a 44 pt round Close at top left, x 18, top edge 70 pt.
- Should be: the same round button in the same corner.
- Rule: theme.md "Buttons: capsule, circle for icons"; `apple-design` consistency. The position part is judgment.
- Screenshot: `02-karaoke-controls.png`. Source: `:33`, `:104-126`.
- Fix: icon-only round Close in the player's position.

### IPHONE-KARAOKE-007: Play/Pause has no emphasis
- Severity: Medium. Category: hierarchy. Element: transport row.
- Now: four identical 44 pt grey circles. The full-screen player draws Play/Pause at 54 pt with an accent fill.
- Should be: Play/Pause larger and prominent.
- Rule: `buttons.md` > Style (prominent style for the most likely action); theme.md "accent only for the main action".
- Screenshot: `04-karaoke-active-line.png`. Source: `:130-137`, `:157`.
- Fix: `.buttonStyle(.rush(isSelected: true))` with a circle shape on Play/Pause.

### IPHONE-KARAOKE-008: Side margin is not the gutter
- Severity: Low. Category: theme. Element: heading.
- Now: 32 pt (title and artist at x = 32).
- Should be: `RushTheme` gutter, 24.
- Rule: theme.md "Metrics: gutter 24".
- Screenshot: `02-karaoke-controls.png`. Source: `:32`.
- Fix: use the gutter token.

### IPHONE-KARAOKE-009: Show and hide animation is outside the motion tokens
- Severity: Low. Category: motion. Element: heading and controls.
- Trigger: the 3 s timer or a background tap; play/pause.
- Now: `.easeInOut(duration: 0.3)` tied to `showsControls` only, so a change of `engine.isPlaying` alone switches visibility with no animation (read from source).
- Should be: `RushMotion.ui(reduceMotion:)` tied to `isShown`.
- Rule: theme.md "Motion: `RushMotion` ui 0.38/0.86".
- Screenshot: `03-karaoke-hidden.png`. Source: `:35`.
- Fix: as above.

### IPHONE-KARAOKE-010: Waiting lines do not respond to Increase Contrast
- Severity: Low. Category: accessibility. Element: the lines not being sung.
- Mode: Increase Contrast on.
- Now: white 40 % in both modes, 4.0:1 sampled ((120,116,121) on (21,18,28)). This passes 3:1 for large bold text, but does not change.
- Should be: a theme text value, and a brighter one (about white 60 %) under Increase Contrast.
- Rule: theme.md "Must hold with ... Increase Contrast" and "Text: white, `#8E8E93`".
- Screenshot: `13-increase-contrast.png`. Source: `:100`.
- Fix: read `colorSchemeContrast`.

## Bugs

### Pressing a control does not restart the 3 s hide timer
- Severity: Low.
- Steps: open Karaoke, pause, wait more than 3 s, press Next (or Play).
- Expected: the controls stay up for 3 s after the press.
- Actual: they vanish as soon as playback resumes; 1.2 s after Next the tree held no transport.
- Source: `:30-49`, `:130-137`.
- Likely cause: only the background tap and pointer hover set `lastMove`; the buttons consume their tap, and `showsControls` is already false while paused.

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
No glass surface was found on this screen that is layered on other glass.
