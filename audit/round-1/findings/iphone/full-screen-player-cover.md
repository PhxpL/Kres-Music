# iPhone, Round 1: Full-screen player, Cover

Device: iPhone 18 Pro simulator, iOS 27.3, `216BDFA8-020A-417F-9678-2951915166AF`, signed out. Points are 402 x 874 (measured pixels / 1.7935).
Verdict: **FAIL** (lowest score 2).
Screenshots are in `audit/round-1/screenshots/iphone/full-screen-player-cover/`. Short paths below are file names in that folder.
Source: `IV` = `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift`, `T` = `Sources/KresUI/Shared/Theme/`.

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Cover radius 20 and dark base follow the theme. Cover hairline is 0.75 pt, five accent fills at once |
| Layout | 2 | A two-line title moves every control; Close goes under the status bar, the bottom bar into the home indicator area |
| Hierarchy | 3 | Cover leads well. With Shuffle and Repeat on, Play looks like the toggles |
| Type | 3 | Thai and Latin render cleanly. Text stops growing at xLarge and the title truncates |
| Consistency | 3 | Left edges at 18, 27, 33 and 50 pt; one microphone glyph means two things |
| Feedback | 3 | Toggles and transport respond. Copy Title, Add to Queue and Play Next show nothing |
| Accessibility | 2 | Artist link 24 pt high; Shuffle state not exposed; large text gap |
| Motion | 4 | Reduce Motion is read in code (IV:44, :109-110). Smoothness and springs `needs device check` |
| Apple design | 3 | Familiar player layout. Glass sheet inside a glass sheet in Song Info; bar breaks the safe area |

## Controls used

| Control | Result |
|---|---|
| Close (chevron) | Returns to the page |
| Swipe down on cover | Dismisses |
| Swipe left on cover | Nothing (skip is a trackpad gesture, IV:580) |
| Artist name | Closes the player and opens the artist page |
| Like | Opens the sign-in sheet; closed with Cancel |
| More Options | Menu with 10 entries (`02-more-menu.png`) |
| Menu: Audio Labs | Opens the sheet; closed with Done |
| Menu: Start Karaoke | Opens Karaoke; left with Leave Karaoke |
| Menu: Copy Title | Title and artist, Thai included, on the pasteboard. No on-screen feedback |
| Menu: Song Info | Sheet opens; closed with Done (`03-song-info.png`) |
| Menu: Go to Album | Nothing visible (see Bugs) |
| Menu: Go to Artist | Player stays; artist page is behind it (see Bugs) |
| Menu: Add to Queue, Play Next | No on-screen feedback |
| Menu: Play Now | Restarts the playing song from 0:00 |
| Scrubber drag | Seeks |
| Shuffle | Turns on, filled circle |
| Previous, tap and hold | Tap restarted the song. Hold at 0:01 showed no further change |
| Play / Pause | Toggles; paused cover shrinks |
| Next, tap and hold | Tap changes song, hold seeks forward |
| Repeat | Off, All, One |
| Cover, Lyrics, Queue | Switched to Lyrics, Queue and back to Cover |

Sizes and modes: large and AX XXXL text, Increase Contrast, system light (stays dark, as intended), Reduce Motion with Reduce Transparency (surfaces turn solid, `09-reduce-motion-transparency.png`). Settings put back: text `large`, Increase Contrast off, appearance `light` (the value found), both Accessibility keys deleted (they did not exist before).

Not executed:
- Signed-in state (Like, Unlike): not tested: signed-in state.
- Double-tap on cover: the input tool could not send a reliable double tap.
- Disabled menu row `AAC · 132 kbps`: cannot be pressed.
- Song Info sheet's Copy Title and Go to Artist.
- Error, explicit-badge and moving-cover states: not reached. Very long title beyond two lines: no such song reached.
- VoiceOver running for real. Other iPhone sizes.
- AirPlay: not on this tab (BUG-012, known).

## Findings

### IPHONE-FULL-SCREEN-PLAYER-COVER-001, High, layout
- Element: whole column (Close, cover, controls, bottom bar).
- Size/mode/state: large text, title on two lines; worse at AX XXXL.
- Steps: play "เมื่อถูกค้นพบ (Finally She Found.)", open the full-screen player.
- Now: Close top moves from 68 pt to 51 pt, under the status bar. Bottom bar buttons move from y 787-831 to 804-848 pt, and the bar ends near 851 pt, past the 840 pt safe area. Transport moves 17 pt between songs. At AX XXXL Close is at 45 pt and the bar ends near 857 pt. Even with one line Close is 2 pt higher than its 8 pt top padding intends.
- Should be: Close and bottom bar fixed inside the safe area (62-840 pt) for any title; the cover gives up the height.
- Rule: `layout.md` safe areas; `theme.md` "Finger area" and Mac-reference layout.
- Screenshot: `05-two-line-title.png`, `06-ax-xxxl.png`, compare `01-playing.png`.
- Source: IV:98 and :380 (`paneBarRoom` is 24, the bar is 50 pt plus 8 pt padding); `NowPlayingLayout` height budget `size.height - 418`.
- Fix: subtract the real bar height (58), and size the cover from what remains after the measured title block, or reserve two title lines.

### IPHONE-FULL-SCREEN-PLAYER-COVER-002, Medium, accessibility (target size)
- Element: artist name button.
- State: any song with an artist page.
- Now: 24 pt high (69 x 24 pt for "PORZAX").
- Should be: 44 pt finger area (`theme.md` "Finger area 44 pt on touch"; `buttons.md`), drawing unchanged.
- Screenshot: `01-playing.png`. Source: IV:612-622.
- Fix: `.frame(minHeight: 44)` plus `.contentShape(Rectangle())` on the label.

### IPHONE-FULL-SCREEN-PLAYER-COVER-003, Medium, accessibility
- Element: Shuffle.
- Steps: turn Shuffle on, read the accessibility tree.
- Now: no value and no selected trait; on and off read the same. Repeat has a value, the Cover button has Selected.
- Should be: selected trait or value On/Off.
- Rule: `accessibility.md`, `voiceover.md` (describe state). Screenshot: `04-paused-toggles-on.png`.
- Source: IV:780-792. Fix: `.accessibilityAddTraits(engine.isShuffleEnabled ? .isSelected : [])`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-004, Medium, hierarchy / colour
- Element: accent fills.
- State: Shuffle and Repeat on.
- Now: five accent elements (Shuffle, Play, Repeat, bottom-bar selection, scrubber). Three near-equal filled circles in one capsule; the bottom selection (about 117 x 44 pt) is larger than Play (54 pt).
- Should be: solid accent only on Play. Toggles on: tinted glyph on a white 12-18 % fill. Bottom selection: neutral fill with accent glyph.
- Rule: `theme.md` "accent only for the main action"; `color.md` / `theme.md` Apple rule 3.
- Screenshot: `04-paused-toggles-on.png`. Source: IV:36, :398-400, :781, :841.

### IPHONE-FULL-SCREEN-PLAYER-COVER-005, Medium, layout / spacing
- Element: horizontal margins.
- Now: Close 18 pt, bottom bar about 27 pt, cover, title and scrubber 33 pt, transport capsule 50 pt.
- Should be: one gutter, `theme.md` 24 pt, shared by Close, cover, title, scrubber and bottom bar.
- Screenshot: `01-playing.png`. Source: IV:378 (18), IV:421 (24); `NowPlayingLayout` rounds `artSize` down to a multiple of 16 (336 pt, so 33 pt sides).
- Fix: on a phone use `size.width - 48` for the cover when height allows, and 24 pt for Close.

### IPHONE-FULL-SCREEN-PLAYER-COVER-006, Medium, type / accessibility
- Element: title, artist, times.
- Mode: AX XXXL.
- Now: text is capped at xLarge (title line about 32 pt to 36 pt high) and the title truncates to "(Finally She Fou…".
- Should be: title and artist follow Dynamic Type further and are not cut off; the cover shrinks.
- Rule: `typography.md` Dynamic Type; `accessibility.md` "Support larger text sizes" (200 %).
- Screenshot: `06-ax-xxxl.png`. Source: `T/TouchDesign.swift:63-64`, IV:93, IV:595.
- Fix: cap only the glyph controls; let the title block go to an accessibility size.

### IPHONE-FULL-SCREEN-PLAYER-COVER-007, Medium, colour (from code, pale cover not reached)
- Element: Play/Pause glyph and `onAccent`.
- Now: Play glyph is fixed `.white` (IV:820) while Shuffle, Repeat and the bottom bar use `onAccent`, so a pale cover gives black glyphs beside a white one. `onAccent` also keeps white down to 2.6:1. Measured on the covers reached: 3.6:1 to 6.3:1.
- Should be: Play uses `appState.onAccent`; pick whichever of white or black reads better (`theme.md` "Text on accent"), never below 3:1.
- Screenshot: `01-playing.png`. Source: IV:820, `T/ArtworkPalette.swift:15-19`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-008, Low, consistency (icons)
- Element: More menu and Song Info.
- Now: "Start Karaoke" and "Go to Artist" show the same microphone glyph in one menu. All menu glyphs are accent coloured.
- Should be: Go to Artist `person.crop.circle`; neutral menu glyphs.
- Rule: `menus.md` "Icons" (icon must clearly represent the item); `theme.md` Apple rule 3.
- Screenshot: `02-more-menu.png`, `03-song-info.png`. Source: IV:742, `Shared/Components/TrackRowView.swift:472`, `Shared/Player/TrackInfoSheet.swift:89`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-009, Low, wording / menu content
- Element: More menu.
- Now: the first row is a disabled "AAC · 132 kbps" at 2.32:1, information dressed as an unavailable command. "Play Now", "Play Next" and "Add to Queue" are offered for the song already playing; Play Now restarts it.
- Should be: drop the bitrate row (Song Info has it); hide the three play commands for the current song.
- Rule: `theme.md` Apple rule 7 contrast 4.5:1; dropping the irrelevant rows is my judgment (`menus.md` covers dimming unavailable items).
- Screenshot: `02-more-menu.png`. Source: IV:738, :748-750; `TrackRowView.swift:453-469`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-010, Low, feedback
- Element: Copy Title, Add to Queue, Play Next.
- Now: the menu closes and nothing on screen changes.
- Should be: a short confirmation ("Copied", "Added to Queue") plus haptic.
- Rule: `feedback.md` "Consider integrating status feedback" (my judgment: the same page reserves completion confirmations for significant actions, but here the result is not visible at all). Source: `TrackRowView.swift:464-469, :501`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-011, Medium, glass
- Element: Song Info sheet opened from the More menu.
- Now: a thick glass rounded panel sits inside the system's glass sheet: two rims, two bottom edges about 33 pt apart, about 59 pt of empty space above the artwork.
- Should be: one surface; content directly on the system sheet.
- Rule: `theme.md` Apple rule 1 "No glass on glass"; `materials.md`; `sheets.md`.
- Screenshot: `03-song-info.png`. Source: `Shared/Player/TrackInfoSheet.swift:105-112`.
- Fix: skip `rustGlassMaterial` on touch.

### IPHONE-FULL-SCREEN-PLAYER-COVER-012, Low, theme (hairline, shadow)
- Element: cover edge.
- Now: 0.75 pt white gradient border (32 / 8 / 18 %) and two hand-written shadows (black 28 % r8, 48 % r34).
- Should be: 0.5 pt `RushTheme` hairline and the proposed `RushShadow` tokens.
- Rule: `theme.md` "Hairline", "Proposed tokens". Screenshot: `01-playing.png`. Source: IV:549-566.

## Bugs

### 1. High: More menu "Go to Artist" leaves the player covering the page
- Steps: full-screen player, More Options, Go to Artist, then Close.
- Expected: the player closes and the artist page shows.
- Actual: nothing visibly happens. After Close the artist page is there.
- `Shared/Components/TrackRowView.swift:472-474`.
- Likely cause: does not set `isNowPlayingExpanded = false`, unlike IV:613 and `TrackInfoSheet.swift:86`.

### 2. High: More menu "Go to Album" does nothing visible
- Steps: full-screen player, More Options, Go to Album.
- Expected: the player closes and the album shows.
- Actual: the player stays. The album page behind it was not checked.
- `Shared/Components/TrackRowView.swift:477-488`. Likely cause: as bug 1.

## Skills called
`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.

Apple pages (`references/hig/`): only the passages matching search terms were read, in `buttons`, `menus`, `feedback`, `materials`, `layout`, `accessibility`, `typography` and `voiceover`, not the whole pages; `sheets.md`, `sliders.md` and `color.md` were not read.
