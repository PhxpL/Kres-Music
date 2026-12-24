# iPhone: Volume popover (Round 1)

Build `r1.app`, KresAudit small (375 x 667 pt), signed out. All frames below are points.
**Verdict: FAIL.** Lowest score 3.

**Large iPhone: not tested.** The app was installed and launched there, but the simulator tool then refused access
(the permission request had gone unanswered), so no picture or input was taken. Every result below is from the small one.

Where it is: scroll a page until the player becomes the pill, then tap Volume, the lowest button.
Source: `Sources/KresUI/Shared/Player/PlayerPill.swift:97-130`; slider: `Sources/KresUI/Shared/Theme/RustGlassEngine.swift:576-810`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Accent `#FB4A62`, or the cover's accent (`#E7654D` measured with a song); dark in both system appearances |
| Layout | 4 | About 222 x 68 pt, points at its button, inside the screen; the held knob reaches the panel's edge (004) |
| Hierarchy | 4 | Two controls, the slider clearly the main one |
| Typography | 4 | No text; one 13 pt semibold symbol |
| Consistency | 3 | Accent fill here, white fill on the code of the two other volume sliders (003) |
| Feedback | 4 | Live value, knob lifts, icon changes at zero; no haptic stops (005) |
| States | 4 | Normal, held, minimum, maximum, muted and song accent all drawn |
| Usability | 3 | Sets a level of the app's own, apart from the iPhone's volume (006) |
| Accessibility | 3 | Track down to 1.20:1 (002); the app's own Reduce Transparency is ignored (001). Targets are 44 pt or more |
| Responsive | 4 | Small iPhone only; largest text does not break it. Large iPhone not tested |
| Copy | 5 | "Volume", "Mute", "Unmute": short and correct |
| Motion and performance | 4 | Grows from its button and settles in about 0.4 s, closes in about 0.15 s; a fade with Reduce Motion. Frame rate: needs device check |
| Liquid Glass and Apple design | 3 | System glass, but bright content shows through under a thin track (002), and in-app glass settings do not reach it (001) |

## Controls used

| Control | Result |
|---|---|
| Volume button in the pill, closed | Opens the popover; the button gets its filled look |
| Volume button, popover open | Closes it |
| Another pill button (Repeat), popover open | Closes the popover only; Repeat stays Off, a second tap is needed. This is how the system popover behaves |
| Tap on the page outside | Closes it |
| Mute | Knob goes to 0, both speaker icons get a slash, label becomes "Unmute" |
| Unmute | Returns to the level before muting; wrong after a drag to zero, see Bugs |
| Slider: drag, hold, drag past the right end | Follows the finger, lifts into a lens, stops at maximum |
| Slider: drag past the left end | Stops at 0 and shows the muted icon |
| Slider: tap on the track | Jumps to that point |

Modes seen: largest text, Increase Contrast, system light and dark, system Reduce Motion with Reduce Transparency, and the
app's own Reduce Transparency. All were put back. The two system Reduce settings and the app's own were set through
simulator preferences and a relaunch, not by tapping the switches.

Frames: Mute 44 x 44 at (79, 603); slider 150 x 44 at (130, 603).

Not executed:
- Large iPhone: no access, see above.
- VoiceOver speech and its swipe up/down on the slider. The accessibility tree showed no value for the slider, although
  the code sets a percentage (`RustGlassEngine.swift:715`); the tool may leave it out, so this is not a finding. Check with VoiceOver.
- Hardware keyboard arrows on the slider; haptics; the hardware volume buttons; how loud the sound really is.
- App's own Reduce Motion switch and Glass Strength.
- Loading, empty, error and no-results states: this popover has none. Signed-in state: not tested.

## Findings

### IPHONE-VOLUME-POPOVER-001: the app's own Reduce Transparency does not reach the panel
- Severity: high. Category: accessibility, Liquid Glass. Element: popover background.
- State: small, app setting Reduce Transparency on, system setting off.
- Steps: turn on Settings > Reduce Transparency in the app, scroll until the pill shows, tap Volume over covers.
- Now: the pill and the round buttons turn solid, the popover stays see-through and the covers show inside it.
- Should be: solid `elevatedSurface` `#161619`, as the pill beside it. With the *system* setting on it already is solid (`small-08`).
- Rule: `theme.md:49` (rule 9); the app's own promise "Use solid backgrounds instead of glass", `SettingsPages.swift:363`.
- Screenshot: `small-09-in-app-reduce-transparency.png`; compare `small-08-reduce-motion-transparency.png`.
- Source: `PlayerPill.swift:78` and `:125-129`. The override is given to the slider only; no view sets a `presentationBackground`.
- Fix: when `appState.reduceTransparencyOverride` is on, set `.presentationBackground(...)` with `elevatedSurface` (`RushTheme.swift:13`).

### IPHONE-VOLUME-POPOVER-002: the slider track is lost over bright or red covers
- Severity: high. Category: colour, accessibility. Element: empty and filled track.
- State: small, default settings.
- Steps: scroll until a white or red cover is behind the popover, open it, set the volume to about 80 %.
- Now, track against the panel just above it:

| Part | Behind it | Colours | Ratio |
|---|---|---|---|
| Empty | white cover | `#B4B4B2` on `#A5A4A3` | 1.20 |
| Empty | mostly dark page | `#7C7C7D` on `#515152` | 1.90 |
| Empty | white cover, Increase Contrast | `#525250` on `#2C2C2B` | 1.79 |
| Filled | red cover, `#FB4A62` | on `#BB3231` | 1.73 |

- Should be: at least 3:1 for both parts, over any cover.
- Rule: WCAG 2.1, 1.4.11 Non-text Contrast; `theme.md:49` (rule 9). Apple's 4.5:1 and 3:1 in `theme.md:47` are for text.
- Screenshots: `small-07-over-white.png`, `small-10-red-on-red.png`, `small-05-increase-contrast.png`.
- Source: `RustGlassEngine.swift:625`, `Color.white.opacity(0.18)`; `PlayerPill.swift:114-121` for the fill; the panel has no dark tint of its own.
- Fix: a dark tint behind the content of this popover, near `#161619`, and an empty track of white 35 % or more
  (calculated 3:1 on solid `#161619`). Measure again over the same white and red covers. The track is shared with every
  other slider, so give it a parameter or check them all.

### IPHONE-VOLUME-POPOVER-003: the volume fill is accent here and white elsewhere
- Severity: low. Category: consistency. Element: filled track.
- State: all.
- Steps: open the popover, then compare with the volume sliders of the wide bar and the full-screen player (compared in code, not on screen).
- Now: `accent: appState.accent`. Should be: `accent: .white`, as at `FloatingGlassPlayerBar.swift:577` and `ImmersiveNowPlayingView.swift:687`.
- Rule: `theme.md:21` (accent only for the main action) and `theme.md:27` (the Mac is the reference).
- Screenshot: `small-03-song-accent-bright-content.png`.
- Source: `PlayerPill.swift:118`. Fix: pass `.white`. It also ends the red-on-red case of 002. The Mac pill uses the same view and changes too.

### IPHONE-VOLUME-POPOVER-004: the held knob touches the panel's edge at maximum
- Severity: low. Category: layout. Element: slider, right padding.
- State: small, knob held at maximum with the finger past the end.
- Steps: hold the knob and drag it right past the end of the track.
- Now: the lens reaches about 0 to 1 pt from the panel's right edge. At rest the track ends 12 pt from it, while the
  visible speaker icon starts 23.5 pt from the left edge, so the content also looks pushed to the right.
- Should be: at least 8 pt of clear panel beside the lifted knob, and about equal visible margins.
- Rule: `ios-design-guidelines` 1.5, 8 pt grid; no exact Apple value exists for this.
- Screenshot: `small-11-lens-at-maximum.png` (video frame).
- Source: `PlayerPill.swift:125` `.padding(.horizontal, 12)`. Fix: leading 12, trailing 20.

### IPHONE-VOLUME-POPOVER-005: no haptic stops on this slider
- Severity: low. Category: feedback. Element: slider.
- State: all. Found in code; a simulator cannot show haptics.
- Steps: drag through 0, 50 and 100 %.
- Now: the binding only sets the volume. Should be: `RushHaptics.fireIfCrossedDetent(from:to:detents: [0.0, 0.5, 1.0])`, as on the two other volume sliders.
- Rule: `theme.md:27`; the same control should answer the same way.
- Screenshot: none possible. Source: `PlayerPill.swift:115`; compare `FloatingGlassPlayerBar.swift:569-573`.
- Fix: copy that setter. Needs device check.

### IPHONE-VOLUME-POPOVER-006: an app-only volume beside the iPhone's volume (needs the user's decision)
- Severity: medium. Category: usability, Apple design. Element: the whole popover.
- State: all. From code; the hardware buttons were not tried.
- Steps: open the popover and compare it with the iPhone's own volume.
- Now: the slider sets the player's own gain, which multiplies with the iPhone's volume. With this at 14 %, full iPhone volume is still quiet, and nothing says why.
- Should be: the system volume view (`MPVolumeView`), so that there is one volume.
- Rule: Apple, Sliders > iOS, iPadOS: "Don't use a slider to adjust audio volume"; Playing audio > Best practices.
- Screenshot: `small-01-open-over-content.png`.
- Source: `PlayerPill.swift:114-123`; `DualDeckAudioEngine.swift:39`, `:1267`.
- Fix: use `MPVolumeView` on touch, or keep this as a deliberate feature. It changes behaviour, so the user should choose.

## Bugs

### Unmute can jump to loud after dragging to zero
- Severity: medium.
- Steps: 1. set about 80 %. 2. Tap Mute. 3. Tap the track at about 20 %. 4. Drag to 0. 5. Tap Unmute.
- Expected: a quiet return, 30 %, as the code's own comment says ("Dragged to zero rather than muted: come back quietly").
- Actual: the volume jumps back to about 80 % (`small-02-unmute-jumps-loud.png`).
- Source: `Sources/RushCore/Playback/DualDeckAudioEngine.swift:231-240`.
- Cause: `volumeBeforeMute` is cleared only by Unmute. Raising the slider while muted leaves the old level stored.
  Clear it when `volume` is set above 0.

## Works well
Opens from its own button, one tap to close, 44 pt targets, clean fade with Reduce Motion, solid panel with the system's
Reduce Transparency, and an unmute that restores the level in the plain case.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
