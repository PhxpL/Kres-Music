# iPhone — Full-screen player: Cover — Round 1

Build: `r1.app`. Small: KresAudit small2, 375 x 667 pt (750 x 1334 px). Large: KresAudit large2, 440 x 956 pt (1320 x 2868 px).
Signed out. Coordinates below are points. Colours were sampled from the screenshots, contrast is the WCAG ratio.
`V` = `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift`. `HIG` = `.claude/skills/apple-design/references/hig`.
Screenshots: `audit/round-1/screenshots/iphone/full-screen-player-cover/`.

**Result: FAIL.** Lowest score 2.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Dark, cover accent on fills, `.continuous` 20 pt cover corner. The play symbol ignores the theme's text-on-accent rule (004). |
| Layout | 2 | On the small phone a two-line title makes the screen too tall: Close enters the status bar and the bottom bar touches the screen edge (001). |
| Hierarchy | 4 | Cover, then title, then play. The accent marks play and the chosen view. |
| Typography | 3 | The title stops at two lines with no way to read the rest here (009). Text hardly follows the text size setting (006). |
| Consistency | 3 | On one pale accent the Cover icon is black and the pause symbol is white (004). |
| Feedback | 3 | Play Next and Add to Queue change the queue with no visible answer (010). |
| States | 2 | The loading spinner has 1.07:1 contrast, so loading looks like an empty button (003). |
| Usability | 3 | AirPlay is missing from this view (008). |
| Accessibility | 2 | Shuffle has no spoken state, the cover has no label, text growth is capped, the artist button is 24.5 pt high (002, 005, 006, 007). |
| Responsive | 2 | Large phone holds. Small phone overflows, and at the largest text size the bottom bar is cut off (001). |
| Copy | 4 | Short and clear labels. "Previous (Hold to Rewind)" is long for a spoken label but correct. |
| Motion and performance | 4 | Springs from `RustGlassTuning`; Reduce Motion keeps the cover at full size. Frame rate: needs device check. |
| Liquid Glass and Apple design | 4 | Glass only on controls, fills inside the capsules, solid fallback with Reduce Transparency, darker glass with Increase Contrast. |

## Controls used

| Control | Result |
|---|---|
| Close | Closes to the page below. 44 x 44 pt. |
| Like | Signed out: opens the sign-in sheet. Closed with Cancel, nothing typed. |
| More Options | Opens the menu with all items. |
| Artist name | Closes the player and opens the artist page. |
| Playback Position | Dragged from 0:39 to 2:26. Correct. |
| Shuffle | Turns on, accent circle appears. No spoken state (002). |
| Previous | Tap: previous song. Held 2 s: went back from 1:39 to 0:56. |
| Play / Pause | Pauses; symbol and label change, cover shrinks. |
| Next | Tap: next song. Held 2 s: went forward from 0:54 to 1:39. |
| Repeat | Off, All, One. Value is spoken. |
| Cover | Returns to this view. |
| Lyrics | Opens Lyrics. |
| Queue | Opens Queue. |
| Drag down | 60 pt slow drag springs back, 300 pt drag closes the player. |
| Menu: Play Now | Starts the current song again. |
| Menu: Play Next | Adds the song, no visible answer (010). |
| Menu: Add to Queue | Adds the song, no visible answer (010). Queue went from 20 to 22 songs after both. |
| Menu: Go to Artist | Player stays open, page changes behind it (bug 1). Both sizes. |
| Menu: Go to Album | Same (bug 1). Small size. |
| Menu: Song Info… | Opens the sheet. Closed with Done. |
| Menu: Audio Labs | Opens the sheet. Closed with Done. |
| Menu: Start Karaoke | Opens karaoke. Left with Leave Karaoke. |

Not executed:

| What | Why |
|---|---|
| Menu: Copy Title | It would write to the clipboard, which the simulator can share with the Mac. |
| Double tap on the cover | Two separate tool touches did not pause the song; they may have been too far apart. Neither passed nor failed. |
| Liked state, liking a song | not tested: signed-in state |
| "Not Playing" state | Unreachable: the full-screen button is disabled with no song. |
| Playback error text | No error could be caused safely. |
| Moving cover video | None appeared for the songs played. |
| Reduce Motion and Reduce Transparency on the large phone | Tested on the small phone only. |
| VoiceOver by ear, haptics, frame rate | needs device check |

System light mode was on during the whole test, except for one dark screenshot. The screen stays dark in both.
All settings were put back and both simulators were shut down.

## Findings

### IPHONE-FULL-SCREEN-PLAYER-COVER-001 — Screen too tall on the small phone
- Severity: high. Category: layout, responsive. Element: whole column, Close, bottom bar.
- Size/mode: small, any two-line title; worse at the largest text size.
- Steps: play "All I Want for Christmas Is You", open the full-screen player.
- Now: Close starts at y 19.5, inside the 20 pt status bar. The last button of the bottom bar ends at y 664.5 and its glass at about 667.5 on a 667 pt screen. With a one-line title Close is at y 28 and the bar buttons end at 656, so everything jumps 8.5 pt between songs. At AX5 Close starts at about y 14 and the bar's lower edge is cut off.
- Should be: Close at y 28 (safe area + 8) and the bar glass ending 8 pt above the bottom, for every title and text size.
- Rule: HIG `layout.md`, "Guides and safe areas"; `theme.md`, Metrics.
- Screenshots: `small-default-playing.png`, `small-two-line-title.png`, `small-ax5.png`.
- Source: V:98 and V:380 (`paneBarRoom` 24), `NowPlayingLayout.swift:39` and `:44` (200 pt minimum cover, 394 pt budget).
- Fix: give the bottom bar its real height (44 + 6 + 8 = 58 pt) in the budget, or let the cover take only what is left after the measured controls. Keep the top bar and bottom bar outside the part that can overflow.

### IPHONE-FULL-SCREEN-PLAYER-COVER-002 — Shuffle does not say whether it is on
- Severity: high. Category: accessibility. Element: Shuffle. Size: both.
- Steps: tap Shuffle, read the accessibility tree.
- Now: "Shuffle" with no value or selected trait, on and off alike. Repeat next to it says Off, All or One.
- Should be: value "On" / "Off", or the selected trait when on.
- Rule: HIG `accessibility.md`, "Vision"; WCAG 4.1.2.
- Source: V:780-792 (compare V:853).
- Fix: add `.accessibilityValue(engine.isShuffleEnabled ? "On" : "Off")`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-003 — Loading spinner cannot be seen
- Severity: high. Category: visual state. Element: play button while loading. Size: small.
- Steps: tap Next quickly until a song is not loaded yet.
- Now: spinner `#AB3E49` on button `#A23D47`, 1.07:1. The button looks empty.
- Should be: spinner in the text-on-accent colour, at least 3:1.
- Rule: HIG `progress-indicators.md`, "Best practices"; `accessibility.md`, "Vision"; `theme.md`, Text on accent.
- Screenshots: `small-loading.png`, `small-loading-spinner-crop.png`.
- Source: V:814-816; the colour comes from `.tint(appState.accent)`, `RootSplitView.swift:225`.
- Fix: `.tint(appState.onAccent)` on this `ProgressView`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-004 — White symbol on pale accents
- Severity: medium. Category: colour. Elements: play/pause, and the chosen icon in the bottom bar.
- Steps: play a song with an orange cover, then one with a pink cover.
- Now: white pause on orange `#DB8963` is 2.70:1, while the Cover icon on the same accent is black. On pink, white on `#EB6E7C` in the bottom bar is 2.98:1.
- Should be: the same text-on-accent colour on both, at least 3:1.
- Rule: `theme.md`, Text on accent ("whichever reads better"); HIG `accessibility.md`, "Vision".
- Screenshots: `small-orange-accent.png`, `small-default-playing.png`.
- Source: V:820 (fixed `.white`); `ArtworkPalette.swift:16-20` (white is kept from 2.6:1).
- Fix: use `appState.onAccent` at V:820 and raise the threshold from 2.6 to 3.

### IPHONE-FULL-SCREEN-PLAYER-COVER-005 — Cover has no spoken label
- Severity: low. Category: accessibility. Element: cover. Size: both.
- Now: the tree shows an image with no label.
- Should be: hidden from VoiceOver, because the title and artist follow, or labelled "Cover of <title>".
- Rule: HIG `accessibility.md`, "Vision"; WCAG 1.1.1.
- Source: V:542-586.
- Fix: `.accessibilityHidden(true)`, as play/pause already has its own button.

### IPHONE-FULL-SCREEN-PLAYER-COVER-006 — Text stops growing at xLarge
- Severity: medium. Category: accessibility, typography. Elements: title, artist, times. Size: both, AX5.
- Now: from the default size to AX5 the title grows by about one step (small phone: "Christmas Is You" 341 to 372 px wide, 9 %).
- Should be: larger growth where there is room. The large phone has a 384 pt cover that could give way.
- Rule: HIG `accessibility.md`, "Vision" (support larger text); `typography.md`, "Supporting Dynamic Type".
- Screenshots: `small-ax5.png`, `large-ax5.png`.
- Source: V:93, `TouchDesign.swift:63-64`.
- Fix: after 001, raise the limit for the title and artist here to `accessibility2`, as `pageTextSize()` does, and shrink the cover at those sizes. The cap is deliberate in the code, so this may need the user's decision.

### IPHONE-FULL-SCREEN-PLAYER-COVER-007 — Artist button is too low
- Severity: medium. Category: target size. Element: artist name. Size: both.
- Now: 24.5 pt high (small: 122.5 x 24.5 pt for "DTK BOY BAND"). `.plain` style without `fingerSized()`, and no press state of the app's own.
- Should be: 44 pt touch area, same drawing.
- Rule: `theme.md`, Finger area; HIG `accessibility.md`, "Mobility".
- Source: V:612-622.
- Fix: use `RushPressStyle()`, which already adds `fingerSized()`.

### IPHONE-FULL-SCREEN-PLAYER-COVER-008 — No AirPlay in the Cover view
- Severity: medium. Category: usability. Element: top bar. Size: both.
- Now: AirPlay shows in Lyrics and Queue, but in Cover neither the top bar nor the menu has it.
- Should be: the audio output can be changed from the main player view.
- Rule: HIG `playing-audio.md`, "Best practices" (permit rerouting of audio).
- Screenshot: `large-default.png`.
- Source: V:229 (`if !showsOnlyCover`), V:256.
- Fix: show the AirPlay button at the top right in Cover too. It changes the layout, so it needs the user's approval.

### IPHONE-FULL-SCREEN-PLAYER-COVER-009 — Long titles are cut
- Severity: low. Category: typography. Element: title. Size: small.
- Steps: play "อย่ามากกว่าฉันก็พอ (Jealous) (feat. Violette Wautier)".
- Now: "อย่ามากกว่าฉันก็พอ (Jealous) (feat.…" in two lines. The text has about 216 pt because Like and More share its row.
- Should be: the whole title can be read on this screen.
- Rule: HIG `typography.md`, "Supporting Dynamic Type" (keep truncation low).
- Screenshot: `small-long-title.png`.
- Source: V:592-596.
- Fix: `.minimumScaleFactor(0.8)` on the title, or a slow marquee that is off with Reduce Motion.

### IPHONE-FULL-SCREEN-PLAYER-COVER-010 — Queue actions give no answer
- Severity: low. Category: feedback. Elements: Play Next, Add to Queue in the menu. Size: small.
- Now: the menu closes and nothing on the screen changes, although the queue grew from 20 to 22 songs.
- Should be: a short confirmation, or at least a haptic as Copy Title has.
- Rule: HIG `feedback.md`, "Best practices".
- Source: `TrackRowView.swift:464-469`.
- Fix: call `RushHaptics.alignment()` and show a short "Added to queue" message.

### IPHONE-FULL-SCREEN-PLAYER-COVER-011 — Menu icons are too dark on dark covers
- Severity: low. Category: colour. Element: icons in More Options. Size: small.
- Now: `#AD425F` on `#473638`, 2.0:1.
- Should be: at least 3:1, for example white like the labels.
- Rule: `theme.md`, Apple rule 3 (colour the background, not symbols); HIG `accessibility.md`, "Vision".
- Screenshot: `small-more-menu.png`.
- Source: V:737-751; the colour comes from `RootSplitView.swift:225`.
- Fix: `.tint(.white)` on the menu.

## Bugs

### 1. Go to Artist and Go to Album do nothing visible
- Severity: high. Sizes: both (artist), small (album).
- Steps: open the full-screen player, More Options, Go to Artist or Go to Album.
- Expected: the player closes and the page shows, as the artist name under the title does.
- Actual: the player stays. The page has changed behind it, which only shows after closing the player.
- Source: `TrackRowView.swift:472-487`, `AppState.swift:870` and `:920-938`.
- Likely cause: `navigate(to:)` never sets `isNowPlayingExpanded = false`. V:613 and `TrackInfoSheet.swift:86` do it themselves.
- Screenshot: `large-after-go-to-artist.png`.

### 2. Swiping the cover does not change the song
- Severity: medium. Sizes: both.
- Steps: swipe left across the cover.
- Expected: next song. The spec promises "Finger swipe on the player": `docs/superpowers/specs/2026-12-23-mobile-apps-design.md:174`.
- Actual: nothing happens.
- Source: V:580-585, `Sources/KresUI/Mobile/MobileGestures.swift`.
- Likely cause: `trackpadSwipeSkip` returns the view unchanged on iOS. Next and Previous still work.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
