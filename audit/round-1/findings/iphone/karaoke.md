# iPhone, Round 1: Karaoke

Build: `r1.app`. Small: KresAudit small2, 375 x 667 pt. Large: KresAudit large2, 440 x 956 pt. Signed out.
Source: `Sources/KresUI/Shared/Player/KaraokeView.swift` (`KV` below).
Screenshots: `audit/round-1/screenshots/iphone/karaoke/`.
Songs used: Last Christmas (line timing), All I Want for Christmas Is You (long title), ซ่อนกลิ่น and เขียว เหลือง แดง
(Thai, word timing, instrumental break), Brown Noise for Sleep (no lyrics).

**Result: FAIL.** Lowest score 2 (accessibility).

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Cover colours as the backdrop, white text, accent only on the switch, capsule and circle buttons from `RushButtonStyle`. |
| Layout | 3 | The top row starts 44 pt below the safe area, a Mac allowance (005). At the largest text the 32 pt margin falls to 8.5 pt (003). |
| Hierarchy | 5 | The line being sung is 34 pt white, its neighbours 21 pt at 40 %. The eye goes to the right place. |
| Typography | 3 | Song name, artist and lyrics have fixed sizes and ignore the text size setting (002). |
| Consistency | 3 | The Leave button's text is about 15 pt or 12 pt depending on the song's name (004). |
| Feedback | 4 | Every button answers at once and Play/Pause changes icon. The early hiding is in Bugs. |
| States | 3 | Loading, empty, paused and playing all exist, but the empty state hides the Next button it tells people to use (001). |
| Usability | 3 | The way out is always visible. The other controls go away too soon (001 and Bugs 1). |
| Accessibility | 2 | Controls leave the accessibility tree on a 3 s timer (001), lyrics do not grow (002), the switch is 28 pt high (006). |
| Responsive | 4 | Both sizes hold at the default text size, with long lines and Thai wrapping cleanly. |
| Copy | 4 | Clear and short. The empty state says what is wrong and what to do. |
| Motion and performance | 3 | A leftover "..." button floats over the screen on entry (007). Frame rate: needs device check. |
| Liquid Glass and Apple design | 4 | No glass on glass; buttons are fills. Reduce Transparency holds. |

## Controls used

| Control | Result |
|---|---|
| More Options > Start Karaoke (the way in) | Opens Karaoke, switches Quieter Vocals on. Both sizes. |
| Tap on the background | Brings title and controls back. A tap where the hidden Pause button is only shows the controls; it does not pause. |
| Previous | Goes to the start of the song, or to the song before. |
| Play / Pause | Works. While paused, the controls stay. |
| Next | Works, also from the empty state. While paused it starts the next song and the controls vanish at once (Bugs 1). |
| Start Over | Works, playing position returns to the first lines. |
| Quieter Vocals | On and off change the value (1 / 0). A tap on its label, or 5 pt below the switch, does nothing. |
| Leave Karaoke | Returns to the full-screen player. Both sizes. |

Sizes and modes run: default and largest text (both sizes), Increase Contrast (both sizes), system light (default of
both simulators) and dark (small), Reduce Motion with Reduce Transparency (small; empty and loading states only).
All settings were put back.

Not executed, and why:
- Signed-in state: not tested, by the user's order.
- Whether the voice really gets quieter: cannot be heard or measured here.
- Frame rate of the word sweep and the backdrop: needs device check.
- VoiceOver speech and focus order: only the accessibility tree was read.
- Auto-lock during a song: a simulator does not lock itself; Bugs 2 is from the code.
- Pressed state of the buttons: not captured, read from the code only (`RushButtonStyle.swift:62`, scale 0.97).
- Lyrics with Reduce Motion: not looked at on screen, read from the code only (`KV:64`, `:93`).

## Findings

### IPHONE-KARAOKE-001: Controls leave on a timer, also when they are the only thing to do
- **Severity:** high. **Category:** accessibility, states.
- **Element:** title, artist, four buttons, Quieter Vocals.
- **Size, mode, state:** both sizes, all modes, playing. Worst in "No Timed Lyrics".
- **Steps:** play a song without timed lyrics, start Karaoke, wait 3 s.
- **Now:** after 3 s all of them go to opacity 0 and out of the accessibility tree. In the empty state only
  Leave Karaoke and the message remain. The message says "Try another one", but Next is gone and nothing says that a
  tap brings it back. There is no exception for VoiceOver or Switch Control.
- **Should be:** always shown while there are no timed lyrics or while lyrics load, and always shown while VoiceOver
  or Switch Control is on. The 3 s hiding stays for synced lyrics.
- **Rule:** Apple, Accessibility: "Minimize use of time-boxed interface elements"
  (`.claude/skills/apple-design/references/hig/accessibility.md:105`).
- **Screenshot:** `small-empty-reduce-1.png` (before), `small-empty-reduce-3.png` (after).
- **Source:** `KV:25`, `:47-50`.
- **Fix:** `isShown = showsControls || !engine.isPlaying || !hasSyncedLyrics || voiceOverOn || switchControlOn`, with
  `accessibilityVoiceOverEnabled` and `accessibilitySwitchControlEnabled` from the environment.

### IPHONE-KARAOKE-002: Lyrics, song name and artist ignore the text size setting
- **Severity:** high. **Category:** typography, accessibility.
- **Element:** all text except the button and switch labels.
- **Size, mode, state:** both sizes, largest text.
- **Steps:** set the text size to accessibility-extra-extra-extra-large in Karaoke.
- **Now:** song name stays 17 pt, artist 13 pt, neighbouring lines 21 pt, line being sung 34 pt. The frame of the line
  "I don't want a lot for Christmas" is 301 x 25.5 pt at both text sizes. "Quieter Vocals" grows instead, so it
  becomes bigger than the coming lines.
- **Should be:** `.kres(17, weight: .bold)` and `.kres(13, weight: .medium)` for the heading; the lyric size times a
  `@ScaledMetric`, with an upper limit so that four lines still fit.
- **Rule:** `theme.md` Type: "text style on touch". Apple, Accessibility: "Support larger text sizes".
- **Screenshot:** `small-ax5.png`, `large-ax5.png`, against `small-longtitle-paused.png`.
- **Source:** `KV:57`, `:99`, `:109`, `:111`.
- **Fix:** as above. Let long lyrics shrink or show one coming line fewer when the height runs out.

### IPHONE-KARAOKE-003: Largest text cuts "Leave Karaoke" and pushes the controls to the edges
- **Severity:** medium. **Category:** layout, accessibility.
- **Element:** Leave Karaoke, the row of four buttons, the heading.
- **Size, mode, state:** largest text. Cut label on both sizes; lost margin on 375 pt.
- **Steps:** set the largest text size in Karaoke.
- **Now:** the label reads "Leave Ka..." (small) and "Leave Kar..." (large). On 375 pt the four 79 pt circles with 14 pt
  gaps need 358 pt, so the whole column grows past its 32 pt margin and stands 8.5 pt from each edge.
- **Should be:** no cut label, and at least the 24 pt `pageGutter` on both sides.
- **Rule:** `theme.md` Metrics, gutter 24. Apple, Typography: "Prioritize important content when responding to
  text-size changes".
- **Screenshot:** `small-ax5.png`, `large-ax5.png`.
- **Source:** `KV:32`, `:118-121`, `:130-137`, `:152`.
- **Fix:** put `.chromeTextSize()` (`TouchDesign.swift:63`) on the button row and the switch, as fixed chrome. Use an
  icon-only circle for the way out at accessibility sizes, keeping its accessibility label.

### IPHONE-KARAOKE-004: The Leave button changes size and place with the song's name
- **Severity:** medium. **Category:** consistency.
- **Element:** Leave Karaoke.
- **Size, mode, state:** 375 pt, default text.
- **Steps:** compare "Snowman" or "ซ่อนกลิ่น" with "Last Christmas" and a two-line title.
- **Now:** 158 pt wide with a short name; 138.5 pt wide with "Last Christmas", where the label is squeezed to about
  80 % (103 pt to 83 pt wide, roughly 15 pt to 12 pt text) while the X keeps its size. With a two-line title its top
  moves from 61.5 to 71.5 pt.
- **Should be:** one size, 158 pt wide, one place, whatever the song. The name wraps or is cut instead.
- **Rule:** `theme.md` Buttons, one look; the button's own rule in `RushButtonStyle.swift:3-6`.
- **Screenshot:** `small-thai-start.png` against `small-start-1.png` and `small-longtitle-paused.png`.
- **Source:** `KV:106-125`; the squeeze comes from `minimumScaleFactor(0.6)` in `RushButtonStyle.swift:52`.
- **Fix:** `HStack(alignment: .top)`, and `.fixedSize()` with `.layoutPriority(1)` on the button at normal text sizes.

### IPHONE-KARAOKE-005: The top row hangs too low
- **Severity:** low. **Category:** layout.
- **Element:** heading and Leave Karaoke.
- **Size, mode, state:** both sizes, default text.
- **Steps:** open the full-screen player, then Karaoke, and compare the top buttons.
- **Now:** 44 pt of padding is added under the safe area. The Leave button's touch frame starts at 61.5 pt on the small
  phone and about 114 pt on the large one; the player's Close button starts at 28 pt and about 70 pt.
- **Should be:** the same top line as the full-screen player it opens from: 28 pt small, about 70 pt large.
- **Rule:** `theme.md`: iPhone parts share one look; Apple, Layout: consistent placement of controls.
- **Screenshot:** `small-start-1.png`, `large-paused.png`.
- **Source:** `KV:33`.
- **Fix:** `.padding(.top, SystemDevice.isTouch ? 8 : 44)`. The 44 is only needed for the Mac's window.

### IPHONE-KARAOKE-006: The Quieter Vocals switch is 28 pt high to a finger
- **Severity:** medium. **Category:** accessibility, target size.
- **Element:** Quieter Vocals.
- **Size, mode, state:** both sizes, default text.
- **Steps:** pause, tap the words "Quieter Vocals", then tap 5 pt below the switch.
- **Now:** frame 180 x 28 pt. Neither tap changes the value.
- **Should be:** at least 44 pt high.
- **Rule:** `theme.md` Finger area, 44 pt on touch. Apple, Accessibility: "Offer sufficiently sized controls", 44 x 44 pt.
- **Screenshot:** `small-longtitle-paused.png`.
- **Source:** `KV:138-144`.
- **Fix:** `.frame(minHeight: TouchDesign.fingerSize)` on the row, and let a tap anywhere on the row change the switch.
  `.fingerSized()` on the toggle alone may not widen the system switch, so check it by tapping.

### IPHONE-KARAOKE-007: The "..." button of the player floats over Karaoke on entry
- **Severity:** low. **Category:** motion.
- **Element:** More Options button of the full-screen player.
- **Size, mode, state:** both sizes, first moment after Start Karaoke.
- **Steps:** full-screen player, More Options, Start Karaoke, with screenshots in a quick row.
- **Now:** the closing menu shrinks back into a round "..." button drawn on top of Karaoke, under the Leave button. On
  the large phone it was there in one frame and gone in the next, less than 1 s later.
- **Should be:** nothing from the player above Karaoke once it is shown.
- **Rule:** `theme.md` Apple rule 8, motion is brief and has a purpose.
- **Screenshot:** `small-thai-start.png`, `large-menu-ghost.png`.
- **Source:** `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift:742-743`.
- **Fix:** start Karaoke after the menu has closed.

### IPHONE-KARAOKE-008: Increase Contrast does not change the coming lines
- **Severity:** low. **Category:** accessibility.
- **Element:** the lines before and after the one being sung.
- **Size, mode, state:** both sizes, Increase Contrast on.
- **Steps:** pause, switch Increase Contrast on.
- **Now:** white 40 %, 4.2:1 on the small phone and 4.0:1 on the large one, the same with the setting on and off. This
  passes the 3:1 for bold text, so it is only a missing improvement.
- **Should be:** white 70 % when the setting is on.
- **Rule:** `theme.md` Apple rules 7 and 9.
- **Screenshot:** `small-contrast.png`, `large-contrast.png`.
- **Source:** `KV:100`.
- **Fix:** read `colorSchemeContrast` and use 0.7 for `.increased`.

### IPHONE-KARAOKE-009: The spinner is hard to see on a dark cover
- **Severity:** low. **Category:** states, colour.
- **Element:** spinner above "Fetching lyrics…".
- **Size, mode, state:** 375 pt, loading, orange-brown accent.
- **Steps:** press Next in Karaoke and take screenshots in a quick row.
- **Now:** the spinner takes the cover's accent: brightest pixel `#8D3A0D` on `#1B0C07`, 2.5:1. The text below is 6.4:1.
- **Should be:** white, at least 3:1.
- **Rule:** `theme.md` Apple rule 3, colour is for one or two main actions; WCAG 1.4.11, 3:1 for graphics.
- **Screenshot:** `small-loading.png`.
- **Source:** `KV:67`.
- **Fix:** `.tint(.white)` on the `ProgressView`.

## Bugs

### 1. Using a control does not keep the controls on screen
- **Severity:** medium.
- **Steps:** while a song plays, tap the background, then tap Quieter Vocals. Or: pause for more than 3 s, tap Next.
- **Expected:** each use starts the 3 s again.
- **Actual:** the 3 s keep running from the last background tap. After the switch was tapped, everything was gone in the
  third screenshot, about 1.5 s after the first one. After Next from pause, the controls were gone in the first
  reading, 1.2 s after the tap.
- **Screenshot:** `small-toggle-1.png`, `small-toggle-2.png`, `small-toggle-3.png`.
- **Source:** `KV:39-50`, `:131-138`.
- **Likely cause:** only the background tap and the pointer set `lastMove`; buttons and the switch take the tap first.
  Set `lastMove = Date()` and `showsControls = true` in every control's action.

### 2. The phone can lock itself in the middle of a song
- **Severity:** medium. From the code, needs device check.
- **Steps:** start Karaoke, do not touch the phone for longer than the Auto-Lock time.
- **Expected:** the screen stays on, because people read from it without touching it.
- **Actual:** nothing in Karaoke turns the idle timer off. Only Party does.
- **Source:** `KV:51`; `Sources/KresUI/Mobile/MobileWindowViews.swift:69-77`; used only in
  `Sources/KresUI/Shared/Screens/PartyView.swift:59`.
- **Likely cause:** `fillsScreenWhileShown()` does nothing on iOS and `staysAwakeWhileShown()` was not added here.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`.
