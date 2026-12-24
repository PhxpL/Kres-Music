# Volume popover, iPhone 18 Pro, Round 1

Build `r1.app`, signed out, iOS 27.3 simulator `1ABAA0ED-EB30-4DB9-94FA-4A50571D74D0`. Reached from the small player pill (scroll Home down, then the speaker button). Screenshots are in `audit/round-1/screenshots/iphone/volume-popover/`.

**Result: FAIL** (lowest score 2).

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme | 4 | Accent fill, 26 x 17 white knob (x 0.88), capsule shapes. The empty track is a 18 % white outside the theme's named values. |
| Layout | 5 | Popover body about 219 x 68 pt, arrow on the speaker button, does not cover the pill. Mute 44 x 44 pt, slider 150 x 44 pt. |
| Hierarchy | 4 | One control and one toggle; the knob draws the eye first. |
| Type | 5 | No text in the popover, so nothing to truncate at the largest size. |
| Consistency | 4 | Same slider and glyph as the player bar. |
| Feedback | 5 | Mute fills on press, glyph changes in popover and pill, knob lifts into a lens while dragged. |
| Accessibility | 2 | Empty track 1.03 to 1.58:1 and filled track 1.04 to 1.30:1 over light covers. |
| Motion | 4 | System popover transition; knob lift and settle springs. Frame rate: needs device check. |
| Apple design | 3 | App-drawn volume slider on iPhone with no output picker. |

## Controls used

| Control | Result |
|---|---|
| Volume button on the pill | Opens the popover. A second tap on it closes the popover. |
| Mute / Unmute | Mutes (knob to zero, glyph slashed) and restores. After a drag to zero, Unmute comes back at a low level, as `DualDeckAudioEngine.swift:236` intends. |
| Volume slider | Drag to the middle, past the maximum and past the minimum, and tap on the track: value follows and stops at the ends. Held still, the knob shows the lens. |
| Tap outside | Closes the popover. |

States seen: nothing playing, a song playing (accent from the cover), muted, pressed, held. Modes seen: system light, system dark, Increase Contrast, largest text size, Reduce Transparency with Reduce Motion (set together). All settings were put back.

## Not executed

- Disabled, loading, error, empty and no-results states: the popover has none.
- Forms: no text input.
- Popover from the full player bar (`FloatingGlassPlayerBar.swift:533`): that button is not shown at this width.
- VoiceOver running for real. The simulator tree shows the slider with its label but no value, and also none for "Playback Position", so the value is not verified either way.
- Haptics and frame rate: needs device check.
- Other iPhone sizes, by the user's order. Signed-in state.

## Findings

### IPHONE-VOLUME-POPOVER-001: the slider track disappears into the page behind the glass

- **Severity:** High. **Category:** accessibility, contrast.
- **Element:** volume slider, empty and filled track, inside the popover.
- **Size / mode / state:** iPhone 18 Pro, default glass, any volume, over light or colourful covers.
- **Steps:** scroll Home down until covers sit above the pill, tap the speaker button.
- **Now:** the popover takes its brightness from the page (sampled background from `#494949` to `#879AA5`). Empty track against its surround: 1.03, 1.44, 1.56, 1.58:1. Filled accent `#FB4A62` against its surround: 1.04 and 1.30:1. With the volume at zero only the knob can be made out. On the opaque Reduce Transparency popover the empty track is still only 1.7:1.
- **Should be:** at least 3:1 for both parts of the track, on any content: popover background `RushTheme.elevatedSurface` `#161619` (or a dark dimming layer under the glass), and empty track white 36 % instead of 18 % (about 3.3:1 on `#161619`, computed).
- **Rule:** `theme.md` Apple rule 2 (regular for text-heavy surfaces, clear only over rich media, consider dimming) and rule 9 (must hold with Reduce Transparency). WCAG 1.4.11 non-text contrast 3:1.
- **Screenshots:** `02-muted.png`, `05-light-system-open.png`, `09-reduce-transparency-motion.png`.
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:111-133` (no presentation background), `Sources/KresUI/Shared/Theme/RustGlassEngine.swift:634` (`Color.white.opacity(0.18)`).
- **Fix:** add `.presentationBackground(RushTheme.elevatedSurface)` to `PlayerVolumePopover`, or a dimmed backing that keeps the glass; raise the empty-track opacity. The second change affects every `RustGlassDropletSlider`.

### IPHONE-VOLUME-POPOVER-002: iPhone volume uses an app-drawn slider with no output choice

- **Severity:** Medium. **Category:** Apple design, component.
- **Element:** the popover's slider.
- **Size / mode / state:** iPhone, always.
- **Steps:** open the popover.
- **Now:** a custom slider that sets the app's own player level (`engine.volume`), separate from the system volume. No control to change the audio output. Full slider does not make the phone louder when the system volume is low, and nothing says so.
- **Should be:** on iOS, the system volume view (`MPVolumeView`, volume slider plus route control), tinted with the accent. The Mac keeps the current slider.
- **Rule:** `sliders.md` "Mobile (iOS, iPadOS)": don't use a slider to adjust audio volume, use a volume view. `playing-audio.md` "Best practices": use the system-provided volume view.
- **Screenshot:** `01-pill-open.png`.
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:114-124`.
- **Fix:** `#if os(iOS)` wrap `MPVolumeView` in `PlayerVolumePopover`. This changes what the control does (system level, not app level), so it is a product decision to confirm.

## Bugs

None found on this screen.

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`
