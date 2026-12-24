# Player pill, iPhone, Round 1

Build `r1.app`, signed out, Home page. Small: 375 x 667 pt. Large: 440 x 956 pt. Screenshots are in
`audit/round-1/screenshots/iphone/player-pill/`.

**Result: FAIL.** Lowest score 2.

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Surface, ring and hairlines use the theme. Accent is put on symbols, not behind them (003). |
| 2 | Layout | 3 | 52 x 262 pt, 12 pt from the left edge on both sizes. The queue and lyrics panel lies 5 pt under it on the small phone (004). |
| 3 | Hierarchy | 4 | Cover first, then a larger play symbol (19 pt against 16 pt). |
| 4 | Typography | 4 | No text in the pill. Symbols are all semibold. |
| 5 | Consistency | 3 | Repeat on is an accent fill in the full-screen player and an accent symbol here (003). |
| 6 | Feedback | 3 | Loading spinner peaks at 2.69:1 (006). |
| 7 | States | 3 | Off, all, one, muted, playing, paused and loading all have a drawing. With no song, page text shows through (002). |
| 8 | Usability | 4 | Every control works with one tap. Button centres are 40 to 42 pt apart in the lower four (007). |
| 9 | Accessibility | 2 | White symbols fall to 2.17:1 over a white cover (001). The song is never named (005). |
| 10 | Responsive | 3 | Same size on both phones. Panel collision on the small one only (004). |
| 11 | Copy | 4 | Short, clear labels: "Full-Screen Player", "Pause", "Repeat", "Queue", "Lyrics", "Volume", "Mute". |
| 12 | Motion and performance | 4 | One piece of glass changes shape in about 0.5 s, controls fade over. Frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 2 | Clear glass over page text (002), and legibility lost over bright covers (001). No glass on glass inside the pill. |

## Controls used

| Control | Result |
|---|---|
| Cover, no song | Disabled, does nothing. Correct. |
| Cover, song loaded | Opens the full-screen player. |
| Play, no song | Looks enabled, does nothing. See Bugs. |
| Play / Pause, song loaded | Paused the song; symbol and label changed. Starting again from the pill was not executed. |
| Repeat | Off, All, One: symbol changed, and Off and One were read as the value. One back to Off was not executed. |
| Queue | Opens the queue panel; a second tap closes it (large phone). |
| Lyrics | Switches the open panel to lyrics; a second tap closes it. |
| Volume | Opens a small popover beside the pill. |
| Mute / Unmute in the popover | Mutes, then restores the earlier level. Both speaker symbols change. |
| Volume slider in the popover | Dragged from about 80 % to about 15 % on the small phone; dragged down on the large phone. |
| Touch outside the popover | Closes it and does nothing to the page. |
| Pill edge beside the buttons | Brings the full bar back. |
| Scrolling the page down | Turns the full bar into the pill. |

**Not executed**
- Signed-in state: not tested, by order.
- VoiceOver itself: only the accessibility tree was read. The tree shows no value for the volume slider, though the
  code sets one (RustGlassEngine.swift:715), so this needs a check with VoiceOver.
- Pressed state: not captured. The code gives scale 1.06 and a lighter fill (RustGlassEngine.swift:484, :509).
- Error state of a song that cannot load: not reached.
- Forms: there are none.
- iPhone with Bold Text, and right-to-left languages: not tested.
- Largest text, Increase Contrast, system dark, Reduce Transparency and Reduce Motion: small phone only.
- Frame rate: needs device check.

**Modes that hold up**
- Largest text: pill unchanged, nothing clipped (`small-09-largest-text.png`).
- Increase Contrast: white symbols 9.64:1 or more over the same white cover (`small-10-increase-contrast.png`).
- Reduce Transparency: solid `#161619`, symbols 14:1 (`small-12-reduce-transparency-motion.png`).
- Reduce Motion: the change to the full bar finished in about 0.13 s of recorded frames.
- System light and dark: the app stays dark.

## Findings

### IPHONE-PLAYER-PILL-001: White symbols disappear over a bright cover
- **Severity:** high. **Category:** accessibility, Liquid Glass. **Element:** all pill symbols; volume popover track.
- **Where:** small phone, song loaded, default settings.
- **Steps:** play a song, scroll Home until a white cover is behind the pill. Open Volume over a white cover.
- **Now:** play 2.19:1 (`#F6F5F4` on `#AFA6A1`), lyrics 2.19:1, volume 2.17:1. In the popover the empty track is
  1.16:1 and the accent fill 1.33:1 where the white cover is behind them.
- **Should be:** at least 3:1 for symbols and slider parts over any page content.
- **Rule:** theme.md "Apple rules applied" 7 and 9; materials.md, regular variant "to maintain legibility".
- **Screenshots:** `small-08-white-behind.png`, `small-06-over-white-repeat-one.png`, `small-02-volume-over-white.png`
- **Source:** `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:200-207`, `Shared/Theme/ArtworkPalette.swift:21`,
  `Shared/Player/PlayerPill.swift:78`, `Shared/Theme/RustGlassEngine.swift:625`
- **Fix:** put a dark layer under the pill's symbols, for example `baseBackground` at 35 % or more, and measure again
  over white. Do the same behind the popover's content.

### IPHONE-PLAYER-PILL-002: With no song, page text reads through the buttons
- **Severity:** high. **Category:** Liquid Glass, states. **Element:** pill surface.
- **Where:** both phones, nothing playing.
- **Steps:** open the app fresh, scroll Home down.
- **Now:** the glass is `.clear`. Titles stay sharp enough to read and run through the cover, list and volume symbols.
- **Should be:** `.regular` glass in both states.
- **Rule:** theme.md "Apple rules applied" 2; materials.md, clear only over visually rich backgrounds.
- **Screenshots:** `small-01-no-song.png`, `large-01-no-song-text-behind.png`
- **Source:** `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:201`
- **Fix:** use `.regular` always. This line also draws the full bar, so check that too.

### IPHONE-PLAYER-PILL-003: Switched-on buttons colour the symbol, not the background
- **Severity:** high. **Category:** colour, consistency. **Element:** Repeat, Queue and Lyrics when on.
- **Where:** both phones, song loaded.
- **Steps:** turn Repeat on, or open Queue.
- **Now:** accent symbol on a 12 % white circle. Repeat 1.73:1 over the page and 1.72:1 over a white cover, Queue
  1.46:1 over white, Queue 1.85:1 on the large phone. Repeat is still 2.26:1 with Increase Contrast.
- **Should be:** accent circle with a white or black symbol, whichever reads better, as Repeat in the full-screen player.
- **Rule:** theme.md "Apple rules applied" 3, and "Text on accent" in Brand identity. The code says the same at
  RustGlassEngine.swift:408.
- **Screenshots:** `small-05-playing.png`, `small-07-queue-open.png`, `large-03-queue-open.png`, `small-10-increase-contrast.png`
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:62-65, :90`, `Shared/Player/SidePanelButton.swift:15, :22`
- **Fix:** use `RustGlassInnerKind.choice(isOn:accent:)` and the on-accent text colour, as
  `ImmersiveNowPlayingView.swift:841, :849` does.

### IPHONE-PLAYER-PILL-004: The queue and lyrics panel runs under the pill
- **Severity:** medium. **Category:** layout, responsive. **Element:** pill and side panel.
- **Where:** 375 pt wide phone. On the 440 pt phone there is a gap of about 60 pt.
- **Steps:** tap Queue or Lyrics in the pill.
- **Now:** the panel starts at x = 59 pt and the pill ends at x = 64 pt: 5 pt of overlap, two pieces of glass on each other.
- **Should be:** a gap of at least 8 pt, so the panel starts at x = 72 pt or later.
- **Rule:** theme.md "Apple rules applied" 1, no glass on glass.
- **Screenshot:** `small-07-queue-open.png`
- **Source:** `Sources/KresUI/State/AppFeature.swift:75, :83`
- **Fix:** on a phone, limit the panel's width to the page minus its 16 pt margin and the 72 pt on the pill's side
  (287 pt here).

### IPHONE-PLAYER-PILL-005: The pill never says which song it holds, or that a panel is open
- **Severity:** medium. **Category:** accessibility. **Element:** cover, Queue, Lyrics, Volume buttons.
- **Where:** both phones, song loaded.
- **Steps:** read the accessibility tree with a song playing, then with Queue open, then muted.
- **Now:** the cover reads only "Full-Screen Player". The full bar reads "ยิ้มอันตราย, PORZAX". Queue has no Selected trait
  while its panel is open. The code gives Volume no value.
- **Should be:** the cover has the song and artist as its value; Queue and Lyrics are Selected while open; Volume has the
  level or "Muted" as its value.
- **Rule:** voiceover.md, Descriptions; WCAG 4.1.2.
- **Screenshot:** `small-07-queue-open.png` (state; the labels come from the tree)
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:44, :72-76`, `Shared/Player/SidePanelButton.swift:15-25`
- **Fix:** add `.accessibilityValue` to the cover and Volume, and `.accessibilityAddTraits(isOpen ? .isSelected : [])`.

### IPHONE-PLAYER-PILL-006: The loading spinner is hard to see
- **Severity:** medium. **Category:** feedback. **Element:** play button while loading.
- **Where:** large phone, song starting, for about 1 second.
- **Steps:** tap a song while the pill is showing.
- **Now:** a small spinner in the accent colour. Its brightest spoke is 2.69:1 (`#5581A4` on `#2F3962`), the others less.
- **Should be:** white at 88 %, like the symbol it replaces.
- **Rule:** theme.md "Apple rules applied" 7; progress-indicators.md, Best practices.
- **Screenshots:** `large-04-loading-crop.png`, `large-02-loading-frames.png`
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:52-54`
- **Fix:** add `.tint(.white.opacity(0.88))`.

### IPHONE-PLAYER-PILL-007: Finger areas overlap in the lower four buttons
- **Severity:** low. **Category:** target size. **Element:** Repeat, Queue, Lyrics, Volume.
- **Where:** both phones, all states.
- **Steps:** read the button frames.
- **Now:** each area is 44 x 44 pt, but centres are 40 pt apart (Repeat 488 to 532 pt, Queue 528 to 572, Lyrics 568
  to 612, Volume 608 to 652). Each pair shares 4 pt, so a full 44 pt is not free for any of them.
- **Should be:** centres 44 pt apart.
- **Rule:** theme.md "Finger area" 44 pt; buttons.md, enough space around a button.
- **Screenshot:** `small-05-playing.png`
- **Source:** `Sources/KresUI/Shared/Player/PlayerPill.swift:16, :31`
- **Fix:** spacing 6 instead of 2 on touch, and a pill about 16 to 20 pt taller than 262.

### IPHONE-PLAYER-PILL-008: The pill's corner is not a full round end
- **Severity:** low. **Category:** corners. **Element:** pill surface.
- **Where:** both phones, pill shown.
- **Steps:** look at the top end around the round cover.
- **Now:** radius 24, continuous, on a shape 52 pt wide.
- **Should be:** 26 pt, half the width, concentric with the cover (radius 18 pt, inset 8 pt).
- **Rule:** theme.md "Apple rules applied" 5.
- **Screenshot:** `small-05-playing.png`
- **Source:** `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:171`
- **Fix:** radius `isSmall ? pill.size.width / 2 : 24`, animated with the shape.

## Bugs

### Play does nothing when no song is loaded
- **Severity:** low.
- **Steps:** open the app fresh, scroll Home down, tap Play in the pill.
- **Expected:** the button is disabled, like the cover above it, or it starts something.
- **Actual:** it looks and reads as enabled ("Play", no disabled trait). A tap changes nothing.
- **File:** `Sources/KresUI/Shared/Player/PlayerPill.swift:48`
- **Likely cause:** the cover has `.disabled(!hasTrack)` (:43) and Play does not. `resume()` returns at once with no
  song (`Sources/RushCore/Playback/DualDeckAudioEngine.swift:580`).

## Skills

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`

Contrast was measured from screenshot pixels: the symbol's strongest pixel against the median just above and below it.
Test settings were put back and both simulators were shut down. The volume inside the test app was left low.
