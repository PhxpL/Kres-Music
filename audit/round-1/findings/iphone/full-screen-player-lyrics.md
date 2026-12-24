# Full-screen player: Lyrics (iPhone, Round 1)

Device: iPhone 18 Pro simulator (1ABAA0ED), 402 x 874 pt, signed out, build r1. Points = screenshot px / 3.
Screenshots are in `../../screenshots/iphone/full-screen-player-lyrics/`. Shortened below to their number.
Paths below start at `Sources/KresUI/Shared/`.

Verdict: **FAIL** (lowest score 2).

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Glass capsule and glass circles sit inside the glass header card (02) |
| Layout | 2 | Header card 241 pt, about 111 pt empty below it at song start (01); footer targets overlap |
| Hierarchy | 2 | Transport card outweighs the lyrics, the screen's own content (02) |
| Type | 3 | Lyrics stop growing at xLarge; footer text 11 pt (12) |
| Consistency | 3 | Three side margins; one microphone icon for two menu actions; quick controls become a sheet |
| Feedback | 3 | Offset highlights and translate error shows; active line and offset value not spoken |
| Accessibility | 2 | Dim lines 1.6 to 2.1:1, unchanged by Increase Contrast; capped text; overlapping targets |
| Motion | 4 | Reduce Motion path exists in code and was on for 15; smoothness `needs device check` |
| Apple design | 3 | Popover shown as full sheet with a floating card (09) |

## Findings

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-001
- Severity: High. Category: layout, hierarchy. Element: stacked header card above the lyrics.
- State: Lyrics tab, default text. Steps: play a song, open the full-screen player, tap Lyrics.
- Now: card about y 128 to 364 pt (cover, like, more, scrubber, five transport buttons). Lyrics get about 340 of 874 pt, two to three Thai lines of two rows. At song start the first line begins about 111 pt below the card (01).
- Should be: a compact header (cover, title, like, more; about 90 pt) so lyrics get most of the height; top spacer about 24 pt instead of 72.
- Rule: `layout.md` > Best practices (give essential content enough space). Screenshot: 01, 02.
- Source: `Player/ImmersiveNowPlayingView.swift:427-527`, `Player/WordSyncedLyricsView.swift:96`.
- Fix: on the lyrics pane drop transport from the header or collapse it; reduce the top spacer on touch. Layout changes follow the user's drawings, so confirm with the user first.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-002
- Severity: High. Category: Apple design, popover. Element: top-right Audio Labs button.
- Steps: tap it. Now: a full-height sheet (grey `#1C1C1E`-like) with a 296 pt glass card floating in the middle, no title bar, no Done or Close; only swipe down closes it (09).
- Should be: a popover anchored to the button, or a fitted-height sheet whose background is the panel itself.
- Rule: `popovers.md` > iOS, iPadOS; `theme.md` "Glass is for controls that float above".
- Source: `Player/ImmersiveNowPlayingView.swift:292-297`, `Player/FloatingGlassPlayerBar.swift:662-770`.
- Fix: add `.presentationCompactAdaptation(.popover)`, as `Player/PlayerPill.swift:128` does.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-003
- Severity: High. Category: accessibility, contrast. Element: inactive lyric lines.
- State: paused or manually scrolled; also Increase Contrast on.
- Now: far past lines `#50433E` on `#2E221A` = 1.63:1 and `#645653` on `#34241D` = 2.12:1 (17). Near past line 3.52:1 (02), 3.54:1 with Increase Contrast (13). Next line 7.07:1. Values are sampled, so approximate.
- Should be: at least 3:1 for bold large text in every state (opacity floor about 0.45); 4.5:1 with Increase Contrast; full opacity steps restored while the user scrolls.
- Rule: `theme.md` Apple rule 7 and 9. Screenshot: 17, 13, 08.
- Source: `Player/WordSyncedLyricsView.swift:496-506` (0.22 to 0.38).
- Fix: raise the floor and read `colorSchemeContrast`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-004
- Severity: High. Category: accessibility, Dynamic Type. Element: lyrics and the whole player.
- State: `accessibility-extra-extra-extra-large`. Now: lyric line frame grows only from 128 to 137 px of 721 (about 71 to 76 pt); title and footer barely change (12).
- Should be: lyrics, which are reading content, scale at least to accessibility2; chrome may stay capped.
- Rule: `typography.md` > Supporting Dynamic Type. Screenshot: 12.
- Source: `Player/ImmersiveNowPlayingView.swift:93`, `Theme/TouchDesign.swift:63-64` (`...xLarge` on the whole view).
- Fix: apply `chromeTextSize()` to the top bar, header and footer only, `pageTextSize()` to the lyrics.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-005
- Severity: Medium. Category: target size. Element: lyrics footer buttons.
- Now: 44 pt frames overlap. Reload and Translate by about 10 pt; Translate and Share by 6 pt; minus and offset value by 6 pt; value and plus by 6 pt. About 34 to 38 pt of each is its own.
- Should be: 44 x 44 pt areas that do not overlap (centres at least 44 pt apart).
- Rule: `theme.md` "Finger area 44 pt on touch". Screenshot: 02.
- Source: `Player/WordSyncedLyricsView.swift:179-314` (spacing 2, 3, 6).
- Fix: on touch use 44 pt spacing; move the source name to its own line or into a menu to free width.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-006
- Severity: Medium. Category: theme, glass on glass. Element: transport capsule, Like and More inside the header card.
- Now: each is its own glass on top of the card's glass (02). Should be: fills inside a glass panel.
- Rule: `theme.md` "Inside a glass panel buttons are fills, not more glass"; `materials.md` > Liquid Glass.
- Source: `Player/ImmersiveNowPlayingView.swift:519` with `:725`, `:763`, `:858`.
- Fix: use a plain fill for these surfaces when the layout is stacked.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-007
- Severity: Medium. Category: accessibility presentation (VoiceOver). Element: active lyric line, offset value button.
- Now: in the accessibility tree the sung line has no Selected trait, like every other line. The middle stepper button reads "Reset Timing Offset" with no value, so "+0.4s" is not spoken.
- Should be: `.isSelected` on the active line; `.accessibilityValue` with the offset.
- Rule: `accessibility.md` > Vision (describe state). Screenshot: 04.
- Source: `Player/WordSyncedLyricsView.swift:117-131`, `:283-299`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-008
- Severity: Low. Category: consistency, spacing. Element: side margins of card, footer, tab capsule.
- Now: card 18 pt, footer about 22 pt, tab capsule 24 pt (02). Should be: one gutter, 24 pt (`theme.md` Metrics).
- Source: `Player/ImmersiveNowPlayingView.swift:64`, `:421`; `Player/WordSyncedLyricsView.swift:316`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-009
- Severity: Low. Category: icons. Element: More menu, "Go to Artist" and "Start Karaoke".
- Now: both show the same microphone glyph. Should be: `person` (or `person.crop.circle`) for Go to Artist.
- Rule: `icons.md` > Best practices (one icon, one meaning).
- Source: `Components/TrackRowView.swift:472` (`music.mic`), `Player/ImmersiveNowPlayingView.swift:742` (`music.microphone`).

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-010
- Severity: Low. Category: wording. Element: "Audio Labs".
- Now: the top-right button named Audio Labs opens "Audio & Playback", which holds another "Audio Labs" button; the menu item "Audio Labs" opens the full sheet directly.
- Should be: name the top-right button "Audio & Playback". Rule: `writing.md` > Best practices.
- Source: `Player/ImmersiveNowPlayingView.swift:270`, `:745`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-011
- Severity: Low. Category: target size. Element: line rows in the Share Lyrics sheet.
- Now: 67 px of 721 = about 37 pt high (07). Should be: 44 pt minimum.
- Source: `Sharing/LyricShareSheet.swift:130`.

### IPHONE-FULL-SCREEN-PLAYER-LYRICS-012
- Severity: Low. Category: empty state. **Read from code, not reached on screen.**
- Now: "No lyrics available" hides the footer, so there is no Reload or retry there. Should be: a "Try Again" button in the empty state.
- Rule: `writing.md` (empty states offer the next step). Screenshot: none.
- Source: `Player/WordSyncedLyricsView.swift:53-61`.

## Bugs

### B1. Reload Lyrics while paused leaves the list at the top
- Severity: Medium.
- Steps: play, seek to about 1:40, pause, open Lyrics (current line is centred), tap Reload Lyrics.
- Expected: the current line stays centred and bright. Actual: list shows the first lines, all dim; the current line is off screen (17).
- Where: `Player/WordSyncedLyricsView.swift:151-156`.
- Likely cause (not proven): `activeLineIndex` survives the reload, so `onChange` does not fire and nothing scrolls the new list.

### B2. Translate Lyrics fails
- Severity: Medium.
- Steps: Thai song with LRCLIB lyrics, device language English, tap Translate (1 attempt).
- Expected: translated lines. Actual: "Couldn't translate these lyrics. Try again." (05). The message stayed until Reload.
- Where: `Player/WordSyncedLyricsView.swift:408-422`, `rust/crates/kres-lyrics/src/lib.rs:528`.
- Likely cause: unknown; the request to the translate service returned an error. The log was not read.

## Controls used

| Control | Result |
|---|---|
| Lyrics, Cover, Queue tabs | Switch panes |
| Close chevron | Player closes |
| Swipe down on the header area | Player closes |
| Drag down inside lyrics | List scrolls, player stays |
| Tap a lyric line | Seeks |
| Long press a line | "Share This Line…" menu |
| Share This Line… | Share Lyrics sheet |
| Footer Share button | Share Lyrics sheet |
| Sheet: Square, Color, Dark, second line, Done | Preview and selection update, sheet closes |
| Reload Lyrics | Reloads; see B1 |
| Translate Lyrics | Error; see B2 |
| Earlier, Later, offset reset | +0.4s highlighted, -0.2s, back to 0.0s |
| Play, Pause, Next, Previous | Work |
| Shuffle, Repeat | On state and "All" shown |
| Scrubber drag | Seeks |
| Like | Sign-in sheet (signed out); closed with Cancel, nothing typed |
| AirPlay | Nothing appears on the simulator |
| Audio Labs button | Quick controls sheet; closed by swipe |
| More menu: Song Info…, Done | Sheet opens and closes |
| More menu: Audio Labs, Done | Sheet opens and closes |
| More menu: Start Karaoke, Leave Karaoke | Karaoke opens and closes |

Modes: default, AX5 text (12), Increase Contrast (13), system light (14, app stays dark), Reduce Transparency with Reduce Motion (15, solid surfaces; set by `defaults write`, then removed). Thai text wraps without clipped marks.

## Not executed, and why
- Copy, Share…, Copy Title: the brief forbids sharing or saving.
- Play Now, Play Next, Add to Queue, Go to Artist, Go to Album: they change the queue or leave the screen.
- Controls inside quick controls, Audio Labs and Karaoke: other screens.
- Double tap on cover, volume slider: not on this pane.
- Signed-in state: not tested: signed-in state.
- Empty, loading ("Fetching lyrics…"), plain unsynced, instrumental dots, backing and right-aligned lines: not reached.
- Manual scroll against auto-scroll while playing: not tested.
- VoiceOver running: not tested.
- Frame rate and animation smoothness: `needs device check`.
- Other iPhone sizes: not tested, by the user's order.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, design:design-system, apple-design, apple-liquid-glass, liquid-glass.
