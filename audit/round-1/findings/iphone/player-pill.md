# iPhone, Round 1: Player pill

Screen: the small player pill at bottom left, with its volume popover. Device: iPhone 18 Pro simulator, iOS 27.3,
signed out. System appearance was light for the whole run; the app stayed dark.
Source files are under `Sources/KresUI/Shared/`.

**Verdict: FAIL** (lowest score 2, accessibility).

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 4 | White glyphs, accent only on the "on" states; the 24 pt corner is not a shared token (004) |
| Layout | 3 | 44 pt finger areas overlap by 4 pt, the pitch is 40 pt (001) |
| Hierarchy | 4 | Cover first, then Play (19 pt), then five 16 pt symbols |
| Type | 4 | No text; symbols keep 16 and 19 pt at the largest text size (07) |
| Consistency | 4 | Same button component and selected fill for Repeat, Queue, Lyrics and Volume |
| Feedback | 4 | Press fill and rim seen (10); Repeat, Queue, Lyrics, Mute show their state |
| Accessibility | 2 | Idle glyphs down to 1.5:1 (002); no song or progress for VoiceOver (003) |
| Motion | 4 | From source: `.spring(0.48, 0.86)` for the shape, none with Reduce Motion; fade 0.22 s after 0.18 s. Frame rate: needs device check |
| Apple design | 3 | Clear glass over text-heavy content, no dimming layer (002, 005) |

## Measured

Points, from the accessibility tree (1 pt = 1.7935 tap units).

| Element | x, y, w, h |
|---|---|
| Pill | 12.3, 602, 52, 262 (bottom edge 10 pt above the screen edge) |
| Full-Screen Player (cover) | 16, 606, 44, 44 |
| Play / Pause | 16, 651, 44, 44 |
| Repeat | 16, 693, 44, 44 |
| Queue | 16, 733, 44, 44 |
| Lyrics | 16, 773, 44, 44 |
| Volume | 16, 813.5, 44, 44 |
| Popover: Mute | 79, 790, 44, 44 |
| Popover: slider | 130, 790, 150, 44 |

Glyph contrast, sampled around each symbol (median background / 95th percentile background). Play to Volume.

| State | Play | Repeat | Queue | Lyrics | Volume |
|---|---|---|---|---|---|
| No song, clear glass (01) | 12.6 / 2.6 | 11.3 / 4.3 | 2.8 / 2.6 | 3.0 / 2.2 | 2.9 / 1.5 |
| Song, regular glass (05) | 8.5 / 7.8 | 9.1 / 9.0 | 9.1 / 9.0 | 9.2 / 5.8 | 8.4 / 5.9 |
| Song, largest text, other content behind (07) | 6.5 / 4.5 | 7.9 / 6.5 | 8.0 / 5.8 | 7.4 / 4.2 | 4.3 / 3.2 |
| Increase Contrast (08) | 11.2 | 11.3 | 11.3 / 11.2 | 11.3 / 6.1 | 11.2 / 10.8 |
| Reduce Transparency (09, no song) | 14.2 | 14.1 | 14.1 / 13.9 | 14.2 / 7.9 | 14.2 / 14.1 |

## Controls used

| Control | Result |
|---|---|
| Cover, no song | Disabled in the tree; tap does nothing |
| Cover, song | Opens the full-screen player; the chevron returns to the pill |
| Play, no song | Enabled, nothing happens (bug) |
| Pause | Song pauses, symbol changes to Play |
| Repeat | Off, All, One, Off; filled circle and accent when on; works with no song |
| Queue | Opens the Queue panel, button shows selected |
| Lyrics | Switches the panel to Lyrics; a second tap closes it |
| Volume | Opens a popover beside the button |
| Popover: Mute / Unmute | Symbol and slider follow |
| Popover: volume slider | Drag sets the level |
| Tap outside the popover | Closes it |
| Bare glass beside the buttons | Brings back the full bar |

Not executed: scroll-wheel volume (no pointer); the loading spinner (not observed); pressed state of buttons other
than Repeat; VoiceOver running; the pill on pages other than Home; animation under Reduce Motion (the setting was
written and the app relaunched, but movement was not observed); other iPhone sizes; signed-in state.
Settings put back: text size `large`, Increase Contrast off, Reduce Motion off, Reduce Transparency off, Repeat
off, volume dragged back to about its starting level.

## Findings

### IPHONE-PLAYER-PILL-001 · Medium · Target spacing
- **Element:** the six stacked controls. **State:** all.
- **Steps:** scroll Home down, read the frames.
- **Now:** 38 pt buttons with 2 pt spacing give a 40 pt pitch, so neighbouring 44 pt finger areas overlap by 4 pt
  (Repeat ends 737, Queue starts 733). Play, Repeat, Queue, Lyrics and Volume all touch this way. The two
  `Spacer`s collapse to 0.
- **Should be:** a pitch of at least 44 pt, no overlap.
- **Rule:** `theme.md` "Finger area: 44 pt on touch"; `accessibility.md` › Mobility, spacing between controls.
- **Screenshot:** `01-idle-pill-home.png`
- **Source:** `Player/PlayerPill.swift:31`, `:69-70`, `:91`, `:16`
- **Fix:** for `.bottom`, `VStack(spacing: 6)` and pill height about 290.

### IPHONE-PLAYER-PILL-002 · High · Glass, contrast
- **Element:** pill surface and symbols. **State:** no song (every fresh launch).
- **Steps:** launch, play nothing, scroll Home down over bright artwork.
- **Now:** `.clear` glass. Headings and artwork read through the pill ("All Time Hits" crosses it). Symbols fall to
  1.5:1 (Volume), 2.2:1 (Lyrics), 2.6:1 (Play, Queue).
- **Should be:** `.regular`, as when a song is loaded (at least 3.2:1 in the samples above).
- **Rule:** `materials.md` › Liquid Glass (clear only over visually rich media, 35 % dimming when bright);
  `theme.md` Apple rule 2; 3:1 for symbols.
- **Screenshot:** `01-idle-pill-home.png`, `10-repeat-pressed.png`
- **Source:** `Player/FloatingGlassPlayerBar.swift:200-201`
- **Fix:** `hasTrack || appState.isPlayerBarSmall ? .regular : .clear`.

### IPHONE-PLAYER-PILL-003 · Medium · Accessibility presentation
- **Element:** cover button and progress ring. **State:** song loaded.
- **Steps:** play a song, scroll down, read the accessibility tree.
- **Now:** the button says only "Full-Screen Player". No element in the pill gives the song title, artist or
  progress; the cover appears as an image with no label. With no song it appears as an image labelled "Song".
- **Should be:** label "Full-Screen Player", value "<title>, <artist>, <percent> played"; artwork hidden.
- **Rule:** `accessibility.md` › Vision (describe the interface to VoiceOver).
- **Screenshot:** `05-playing-pill.png`
- **Source:** `Player/PlayerPill.swift:37-44`; `Player/FloatingGlassPlayerBar.swift:236-237`
- **Fix:** add `.accessibilityValue` to the cover button from `engine.currentTrack` and position.

### IPHONE-PLAYER-PILL-004 · Low · Corners
- **Element:** pill outline. **State:** all.
- **Now:** `RoundedRectangle(cornerRadius: 24)` on a 52 pt wide pill, round cover inset 8 pt, ring inset 4 pt.
- **Should be:** radius 26 (a capsule), concentric with the 36 pt cover (18 + 8) and the 44 pt ring (22 + 4).
- **Rule:** `theme.md` Apple rule 5; `toolbars.md`, custom corners concentric with the bar.
- **Screenshot:** `09-reduce-transparency-motion.png`
- **Source:** `Player/FloatingGlassPlayerBar.swift:171`
- **Fix:** radius `isSmall ? pill.size.width / 2 : 24`.

### IPHONE-PLAYER-PILL-005 · Medium · Popover legibility
- **Element:** volume popover. **State:** open over artwork.
- **Steps:** scroll down, tap Volume.
- **Now:** the popover is very translucent: artwork and lettering ("PAUSE") read through behind the slider. In
  `03-volume-popover.png` the accent track is 1.16:1 and the empty track 1.09:1 in luminance against the
  background just above them. The mute symbol is 4.4:1.
- **Should be:** an opaque or regular surface; slider track at least 3:1.
- **Rule:** `materials.md` › Liquid Glass (regular variant for popovers); 3:1 for controls.
- **Screenshot:** `11-volume-popover-over-art.png`, `03-volume-popover.png`
- **Source:** `Player/PlayerPill.swift:125-128`
- **Fix:** `.presentationBackground(RushTheme.elevatedSurface)` on `PlayerVolumePopover`.

## Bugs

### Play does nothing with no song
- **Severity:** Low.
- **Steps:** fresh launch, scroll Home down, tap Play in the pill.
- **Expected:** the button is disabled, like the cover button, or something plays.
- **Actual:** enabled and full white, no response.
- **Where:** `Player/PlayerPill.swift:48-58`
- **Likely cause:** no `.disabled(!hasTrack)`; `togglePlayPause()` has nothing to play. The full bar's Play looks
  enabled too.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines,
design:design-system, apple-design, apple-liquid-glass, liquid-glass
