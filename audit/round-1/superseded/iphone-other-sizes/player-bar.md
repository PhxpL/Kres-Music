# iPhone: Player bar, round 1

Build `r1.app`, audited signed out on 2026-12-24. System appearance was light the whole time.
Small: KresAudit small (iPhone SE 3, 375 x 667 pt), fully used.
Large: KresAudit large (440 x 956 pt), **one idle screenshot only**. The access request for that simulator was not
answered, so it was not driven or inspected. Every finding is from the small phone unless it says otherwise.

**Result: FAIL.** Lowest score 2.

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Play symbol is fixed white; `theme.md:18` asks for white or black, whichever reads better (001) |
| 2 | Layout | 4 | Bar 351 x 120 pt, 12 pt side margins, 8 pt from the bottom edge on the small phone; nothing overlaps |
| 3 | Hierarchy | 4 | Play is the only filled control and is found first |
| 4 | Typography | 3 | The title has 98 pt, so "Bohemian Rhapsody" is cut (005) |
| 5 | Consistency | 3 | Same accent: page Play is black on it, bar Play is white. Round Play in full screen, square here (001, 008) |
| 6 | Feedback | 3 | Press and drag feedback are good; the loading spinner measures 1.17:1 (002) |
| 7 | States | 2 | Loading cannot be seen, the error is cut and looks like an artist, idle buttons look usable (002, 004, 006) |
| 8 | Usability | 3 | All transport works; see the seek bar bug, not scored |
| 9 | Accessibility | 2 | 1.70:1 symbol, 1.47:1 progress, text stops growing at xLarge, "Play, 1" while loading (001, 002, 003, 007) |
| 10 | Responsive | 3 | Small phone cuts title, idle hint and error. Large phone seen idle only |
| 11 | Copy | 2 | "The page needs to be reloaded." is shown for a song that failed (004) |
| 12 | Motion and performance | 4 | Bar to pill is one spring, 0.48/0.86; Reduce Motion replaces it with a cut and a fade. Frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 3 | Idle clear glass shows page text behind the bar's own title (009) |

## Controls used

Frames are touch areas in points on the small phone.

| Control | Frame | Result |
|---|---|---|
| Cover and title | 153 x 44 | Opens the full-screen player. Does nothing with no song |
| Previous, tap | 44 x 44 | After 3 s restarts the song; pressed again goes to the previous one |
| Previous, hold 1.5 s | same | Rewinds in steps |
| Play / Pause | 44 x 44 | Pauses. After an error it tries again. Does nothing with no song |
| Next, tap | 44 x 44 | Next song |
| Next, hold 1.5 s | same | Moves forward in steps |
| Full-Screen Player | 44 x 44 | Opens it. Disabled with no song |
| Playback Position | 323 x 44 | Drag works, clamps at the end, time follows the finger. Opens the menu or leaves the page when begun at the left, see Bugs |
| Swipe sideways on the title | - | Opens the full-screen player instead of skipping, see Bugs |
| Page scroll up and down | - | Bar becomes the pill and comes back |
| Keyboard open in Search | - | Covers the bar, as the spec asks |

Not executed: Like, More Options, Shuffle, Repeat, AirPlay, Audio Labs, Lyrics, Queue and Volume of this file. The
bar does not show them at iPhone width. The pill's own controls belong to the Player pill screen.

## Findings

### IPHONE-PLAYER-BAR-001: Play symbol cannot be read on a pale cover colour
- Severity: high. Category: accessibility, theme. Element: Play / Pause symbol.
- State: small phone, song with a yellow-green cover ("Baby Shark"). Steps: search for it, press Play.
- Now: white `#FFFFFF` on `#ACD617`, **1.70:1**. The album page's Play button on the same accent is black.
- Should be: `appState.onAccent`, which gives black at 86 % on this accent; at least 3:1.
- Rule: `theme.md:18` text on accent; accessibility.md, colour contrast.
- Screenshot: `small-yellow.png`. Source: `FloatingGlassPlayerBar.swift:415`.
- Fix: `.foregroundStyle(hasTrack ? appState.onAccent : .white)`.

### IPHONE-PLAYER-BAR-002: Loading is invisible, and VoiceOver reads it as "Play, 1"
- Severity: high. Category: states, feedback, accessibility. Element: spinner in the Play button.
- State: loading on a pale accent. Steps: as 001, press Play again and watch.
- Now: spinner `#BAE715` at most on `#ABD710`, **1.17:1**. Accessibility label "Play", value "1".
- Should be: spinner in `appState.onAccent`, at least 3:1; value "Loading".
- Rule: buttons.md:67 activity indicator in a button; accessibility.md, colour contrast.
- Screenshot: `small-loading.png`. Source: `FloatingGlassPlayerBar.swift:409-411`.
- Fix: `.tint(appState.onAccent)` on the `ProgressView`, hide it from accessibility, and set the button's value to
  "Loading" while `engine.isLoading`.

### IPHONE-PLAYER-BAR-003: Progress disappears with a dark blue cover
- Severity: medium. Category: accessibility, colour. Element: filled part of the seek bar.
- State: song "ไม่ได้ตั้งตัว (Without Goodbye)", normal and Increase Contrast.
- Now: fill `#0E1BAD` against empty track `#4D4F65`, **1.47:1**; against the glass `#272844`, 1.21:1. With Increase
  Contrast the fill does not change and the ratio to the track is 1.30:1. The fill is darker than the empty part.
- Should be: fill at least 3:1 against the empty track, and lighter than it.
- Rule: accessibility.md, colour contrast and Increase Contrast; `theme.md` Apple rule 9.
- Screenshot: `small-playing.png`, `small-contrast.png`. Source: `ArtworkPalette.swift:119-123` (brightness is limited,
  luminance is not) and `RustGlassEngine.swift`, `RustGlassDropletSlider`, filled track.
- Fix: raise the accent's lightness until its luminance is enough, or use white for the fill when it is not.

### IPHONE-PLAYER-BAR-004: A failed song shows a cut web message in the artist's place
- Severity: high. Category: copy, states. Element: second line.
- State: playback error, seen with "Baby Shark" and "Christmas Sharks". Steps: play either one signed out.
- Now: "The page needs t…", same size, weight and 72 % white as an artist. The full text is YouTube's own "The page
  needs to be reloaded.", which names a page the app does not have. Full screen cuts it too.
- Should be: "Couldn't play this song", which the app already uses, with an error symbol, readable in full.
- Rule: writing.md:46 clear error messages.
- Screenshot: `small-yellow.png`. Source: `FloatingGlassPlayerBar.swift:307-311`, `DualDeckAudioEngine.swift:830`,
  `StreamResolver.swift:337`.
- Fix: map `InnerTubeError.unplayable` to the app's own sentence, keep the reason for the log, and let the line scroll
  as the title does.

### IPHONE-PLAYER-BAR-005: The title has room for about ten letters
- Severity: medium. Category: typography, responsive. Element: title.
- State: small phone. Worst with Reduce Motion, where the title does not scroll.
- Now: 98 pt for the title. "Bohemian Rhapsody" reads "Bohemian…" and stays so with Reduce Motion.
- Should be: a common title of 17 letters readable, about 140 pt.
- Rule: ios-design-guidelines 3.2, do not cut essential text; `theme.md` Apple rule 9.
- Screenshot: `small-reduce-both.png`. Source: `FloatingGlassPlayerBar.swift:249-253, :316`.
- Fix: below 390 pt leave out the expand button, whose action the cover and title already have. That frees about 38 pt.

### IPHONE-PLAYER-BAR-006: With no song, dead buttons look alive and the hint is cut
- Severity: medium. Category: states, copy. Element: Previous, Play, Next, seek bar, second line.
- State: idle, both sizes.
- Now: only the expand button is dimmed (35 % white) and disabled. Previous, Play and Next are full white, enabled for
  VoiceOver, and do nothing. The hint reads "Select a track to…" on the small phone and "Select a track to start
  KresMu…" on the large one.
- Should be: all four disabled at the same 35 %, and a hint that fits 98 pt, such as "Choose a song".
- Rule: gestures.md:24 show when an action is not available; `theme.md` consistency with the expand button.
- Screenshot: `small-idle.png`, `large-idle.png`. Source: `FloatingGlassPlayerBar.swift:307, :389-432, :270-278`.
- Fix: `.disabled(!hasTrack)` and the dimmed colour on the transport and the seek bar; shorten the string.

### IPHONE-PLAYER-BAR-007: Text stops growing at xLarge, with no other way to enlarge it
- Severity: medium. Category: accessibility. Element: title, artist, times.
- State: accessibility-extra-extra-extra-large.
- Now: the bar grows from about 120 to 125 pt and its text by one or two points, while the page title behind it about
  doubles. No large content viewer exists in `Sources/KresUI`.
- Should be: larger text in the bar, or the system's large content viewer on its controls.
- Rule: accessibility.md:24 text up to 200 %.
- Screenshot: `small-text-ax5.png`. Source: `TouchDesign.swift:61-65`, `RootSplitView.swift:119`.
- Fix: keep the limit if the fixed height matters, and add `.accessibilityShowsLargeContentViewer` to the title and
  each button.

### IPHONE-PLAYER-BAR-008: Corners inside the bar do not follow the bar
- Severity: low. Category: consistency, Liquid Glass. Element: cover, Play button.
- Now (from code): bar radius 24 `.continuous`; cover radius 10 `.circular`, 10 pt from the top and 14 pt from the side.
  Play is a 40 x 36 rounded rectangle of radius 12, while the full-screen player's Play is a circle.
- Should be: cover 14 `.continuous` (24 minus 10); Play a circle or capsule.
- Rule: `theme.md` Apple rule 5, proposed tokens "nested = outer minus padding", and Buttons "circle for icons".
- Screenshot: `small-playing.png`. Source: `FloatingGlassPlayerBar.swift:223, :403, :418-419`.
- Fix: change the two shapes.

### IPHONE-PLAYER-BAR-009: Page text shows through the idle bar
- Severity: medium. Category: Liquid Glass, legibility. Element: glass surface.
- State: idle, both sizes. Not seen with a song, when the glass is regular.
- Now: `.clear` glass. On the large phone a song title behind the bar crosses "Not Playing" and is readable. On the small
  phone the ghost text is up to `#4B4B4C` on `#222224`, 1.82:1.
- Should be: `.regular`, as when a song plays; no readable text behind the bar's own.
- Rule: `theme.md` Apple rule 2, clear only over rich media; spec line 154, pages fade out behind the bar.
- Screenshot: `large-idle.png`, `small-idle.png`. Source: `FloatingGlassPlayerBar.swift:201`.
- Fix: always use `.regular`.

## Bugs

### B1, high: dragging the seek bar from near the start opens the menu or leaves the page
- Steps: play a song; within its first seconds drag the knob to the right. (a) On Home. (b) On an album page.
- Expected: only the position changes.
- Actual: the position changes and also (a) the icon menu opens, (b) the app goes back from the album to Search.
  Seen three times: starts at x = 37, 38 and 45 pt.
- Source: `RootSplitView.swift:138` (`simultaneousGesture`), `AppFeature.swift:108`.
- Likely cause: the edge swipe takes any drag that starts left of `collapsedSidebarWidth` (60 pt). The seek bar starts
  at 26 pt, and the swipe runs together with the slider's own drag.
- Screenshots: `small-scrub-opens-menu.png` (idle bar), `small-album-before-scrub.png`, `small-album-after-scrub.png`.

### B2, medium: a finger swipe on the player does not skip
- Steps: with a song playing, swipe left across the title.
- Expected: next song. The spec promises "Finger swipe on the player" (2026-12-23-mobile-apps-design.md:174).
- Actual: the full-screen player opens; the song stays.
- Source: `MobileGestures.swift:6-13`, used at `FloatingGlassPlayerBar.swift:209`.
- Likely cause: on iOS `trackpadSwipeSkip` returns `self`, so no gesture is there and the title button takes the touch.

### B3, low: the seek bar moves with no song
- Steps: fresh start, drag the seek bar. Expected: nothing. Actual: the knob stays in the middle and the time reads 0:01.
- Source: `FloatingGlassPlayerBar.swift:624-646`, `DualDeckAudioEngine.swift:608-620`.
- Likely cause: the range is 0 to 1 s with no song, and `seek` does not ask for a current song.
- Screenshot: `small-scrub-opens-menu.png`.

### B4, low: a scrolling title goes blank after the text size changes
- Steps: play a song with a long title, wait until it scrolls, change the system text size.
- Expected: the title starts again from its beginning. Actual: the title is empty for about 2 to 4 seconds.
- Source: `TouchDesign.swift:216-230`. Likely cause: the restart does not cancel the running linear animation (not proven).
- Screenshot: `small-title-blank-frames.png`, one frame each half second, left to right.

## Not tested
- Large phone: everything but one idle screenshot, because access to the simulator was not granted.
- Signed-in state.
- Frame rate of the bar to pill change, the glass and the title: needs device check.
- VoiceOver itself. Labels were read from the accessibility tree; the tool showed no value for the seek bar, though the
  code sets one, so that needs a check with VoiceOver on a device.
- Private Session icon, haptics, Party, right-to-left languages.
- Reduce Motion and Reduce Transparency were tested together, not one by one.

Settings put back on the small phone: text size large, contrast off, Reduce Motion and Reduce Transparency keys removed.
Three searches were added to that simulator's recent searches.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, apple-liquid-glass
