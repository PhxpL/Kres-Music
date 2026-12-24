# iPhone, Round 1: Audio popover and quality popover

**Result: FAIL** (lowest score 2). Audited signed out on `KresAudit small` (375 x 667 pt, 2x), build `r1.app`.
The large iPhone was not audited: see "Not tested".
`Bar` = `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift`, `Now` = `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift`.
Screenshots are in `audit/round-1/screenshots/iphone/audio-popover-and-quality-popover/`. Frames are in points (tree pixels divided by 2).

**What the screen is on iPhone.** The audio popover opens from the sliders icon at the top right of the full-screen player, in Lyrics (and, by source, Queue).
The quality popover ("Stats for nerds", `Now:179-225`) is never shown on iPhone: it needs a player at least 680 pt wide (`NowPlayingLayout.swift:35`).
Its iPhone stand-in is one line, "AAC · 50 kbps", in the More menu (`Now:748-750`).

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | Accent, white text and hairline are right; the card is glass on a solid sheet, not over content |
| Layout | 2 | A 295 x 392 pt card floats in an empty 375 x 647 pt sheet, with about 127 pt of nothing above and below |
| Hierarchy | 4 | Bold title, grey section label, white row names, grey values; reads in the right order |
| Typography | 2 | Good at the default size; at the largest size 6 of 8 labels are cut (finding 002) |
| Consistency | 2 | The volume popover asks to stay a small popover on a phone (`PlayerPill.swift:127-128`); this one does not |
| Feedback | 3 | Every control answers at once, but nothing says a new quality waits for the next song (finding 005) |
| States | 3 | Selected, on and off are clear; the selected segment's text is 3.61:1 (finding 004) |
| Usability | 3 | All controls work; there is no visible way to close the sheet |
| Accessibility | 2 | Largest text cuts labels and pushes rows off the screen; two rows are under 44 pt |
| Responsive | 2 | Width is fixed at 296 pt and nothing scrolls (`Bar:770`); large iPhone not seen |
| Copy | 3 | "Audio Labs" names two different places (finding 006) |
| Motion and performance | 4 | System sheet motion and `RustGlassTuning` springs in source. Frame rate: needs device check |
| Liquid Glass and Apple design | 2 | Glass card with its own rim inside an opaque sheet, so it has nothing to show through it |

## Controls used

| Control | Result |
|---|---|
| Audio Labs icon, top right of the player | Opens "Audio & Playback" as a full-height sheet |
| Streaming Quality: Data Saver | Selected. Song already playing stayed at 132 kbps; the next song played at 50 kbps |
| Streaming Quality: Medium | Selected; Active Stream did not change |
| Streaming Quality: High | Selected (put back) |
| Crossfade slider, dragged both ways | Gapless to 7s, and back to Gapless |
| Playback Speed slider, dragged both ways | 1x to 2x, and back to 1x |
| Even Out Volume switch, off and on | Works. A tap on its words does nothing, only the switch answers |
| Audio Labs button in the card | Closes the sheet, opens the Audio Labs sheet with the same speed (2x) |
| Done in Audio Labs | Back to the player |
| Tap on the empty part of the sheet | Nothing |
| Swipe down on the sheet | Closes it |
| More menu in the player | Opens; last line reads "AAC · 50 kbps", disabled. Closed again by a tap outside |

The four settings were still there after the app was quit and opened again. All were then put back.

**Not executed, and why:** the quality popover itself (not reachable on iPhone, see above); the "Audio Labs" item in the More menu
(described from source only); the controls inside the Audio Labs sheet (another screen); AirPlay (another screen).

## Findings

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-001
- **Severity:** High. **Category:** layout, consistency. **Element:** the whole audio popover.
- **Where:** small, default settings. **Steps:** play a song, open the full-screen player on Lyrics, tap the sliders icon.
- **Now:** a full-height sheet, 375 x 647 pt, solid `#1C1C1E`, with a 295 x 392 pt card in the middle. The player is fully covered. There is no grabber or Close button, and a tap on the empty part does nothing; only a swipe down closes it.
- **Should be:** a sheet as tall as its content (about 392 pt, `.presentationDetents([.height(...)])`), controls directly on the sheet with a 24 pt gutter (`pageGutter`), and `.presentationDragIndicator(.visible)`.
- **Rule:** hig/popovers.md, "Mobile (iOS, iPadOS)": in compact views use a sheet and all the available space. hig/sheets.md:54, medium detent for progressive disclosure.
- **Screenshot:** small-02-audio-popover-default.png. **Source:** `Now:292-297`, `Bar:769-770`.
- **Fix:** on touch, present the controls as a content-height sheet, without the fixed width. If the user prefers it to match the volume popover, `.presentationCompactAdaptation(.popover)` is the smaller change.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-002
- **Severity:** High. **Category:** accessibility, typography. **Element:** all labels and the card's height.
- **Where:** small, text size accessibility-extra-extra-extra-large. **Steps:** set the size, open the popover.
- **Now:** cut: "Audio & P…", "Streaming…", "Playback…", "Even Ou…", "Activ…", "YouT…". The title starts at y = 2 pt, under the status bar, and Active Stream ends at y = 685.5 pt on a 667 pt screen. There is no scroll view to reach them.
- **Should be:** every label readable in full, with everything reachable by scrolling.
- **Rule:** hig/accessibility.md:24, "Support larger text sizes". theme.md:18, type follows the text style on touch.
- **Screenshot:** small-08-largest-text.png. **Source:** `Bar:671-770` (one `VStack`, fixed width 296, no `ScrollView`).
- **Fix:** put the content in a `ScrollView`, drop the fixed width on touch, let labels wrap, and use the existing `SideOrBelow` layout (`TouchDesign.swift`) for name and value rows.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-003
- **Severity:** Medium. **Category:** Liquid Glass. **Element:** the card's background.
- **Where:** small, default settings.
- **Now:** `rustGlassMaterial(.thick)` with a cover tint, a bright rim and a 16 pt corner sits on the opaque sheet (card `#473D3A` on `#1C1C1E`). It reads as a brown box in a grey box.
- **Should be:** one surface. On touch, no second glass panel: the system sheet is the container. Where a card stays, its corner is the proposed `panel` 20 pt, not 16.
- **Rule:** theme.md:24, glass is for controls that float above content. hig/materials.md:22, "Use Liquid Glass effects sparingly". Proposed tokens in theme.md.
- **Screenshot:** small-02-audio-popover-default.png. **Source:** `Bar:771-777`.
- **Fix:** apply this material only on the Mac. Do it together with 001; a system popover would also bring its own background.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-004
- **Severity:** Medium. **Category:** colour, accessibility. **Element:** the selected quality segment.
- **Where:** small, default settings, "High" selected, orange-brown cover.
- **Now:** white text on `#8C8586` is 3.61:1. The unselected segments are 6.78:1, so the chosen one is the hardest to read.
- **Should be:** at least 4.5:1 for this text size.
- **Rule:** hig/accessibility.md:39, 4.5:1 up to 17 pt. theme.md, Apple rule 7.
- **Screenshot:** small-02-audio-popover-default.png. **Source:** `Bar:680-686`.
- **Fix:** the system thumb is lightened by the tinted glass behind it. Remove that glass (003), then measure again.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-005
- **Severity:** Medium. **Category:** feedback, copy. **Element:** Streaming Quality and Active Stream.
- **Where:** small, a song playing at 132 kbps. **Steps:** choose Data Saver, look at Active Stream.
- **Now:** Active Stream stays at "132 kbps" with no explanation, so the choice looks ignored. The next song played at 50 kbps.
- **Should be:** a short line under the picker, for example "Applies from the next song."
- **Rule:** hig/feedback.md; ux-copy, clear and useful.
- **Screenshots:** small-03-all-controls-changed.png, small-06-reopened-next-song-data-saver.png. **Source:** `Bar:676-687`, `Bar:755-767`.
- **Fix:** show the line when the choice differs from the one the current song was loaded with. HLS songs change at once in source (`DualDeckAudioEngine.swift:112-114`), so leave it out for them.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-006
- **Severity:** Medium. **Category:** copy, consistency. **Element:** the name "Audio Labs".
- **Where:** small, default settings.
- **Now:** VoiceOver calls the top-right icon "Audio Labs", but it opens "Audio & Playback", which has its own "Audio Labs" button that opens another sheet. By source, "Audio Labs" in the More menu has the same icon and goes straight to that second sheet.
- **Should be:** one name for one place. Icon: "Audio & Playback". "Audio Labs" only for the Audio Labs sheet.
- **Rule:** ux-copy, consistent: same terms for the same things.
- **Screenshots:** small-02-audio-popover-default.png, small-04-after-audio-labs-tap.png, small-07-more-menu-quality-line.png. **Source:** `Now:270`, `Now:745-747`, `Bar:672`, `Bar:747`.
- **Fix:** change the `help:` text at `Now:270`, and use a different symbol for the menu item, such as the button's `waveform.badge.magnifyingglass`.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-007
- **Severity:** Low. **Category:** accessibility, states. **Element:** the quality line in the More menu.
- **Where:** small, default settings. **Steps:** open More in the full-screen player.
- **Now:** "AAC · 50 kbps" looks and is read out as a disabled button, at 2.79:1 (`#A07C79` on `#593736`).
- **Should be:** information that does not look like a broken action, at 4.5:1.
- **Rule:** hig/menus.md:28, a dimmed item means an unavailable one. hig/accessibility.md:39.
- **Screenshot:** small-07-more-menu-quality-line.png. **Source:** `Now:748-750`.
- **Fix:** remove the line on iPhone; "Active Stream" in Audio & Playback already shows the bitrate.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-008
- **Severity:** Low. **Category:** target size. **Element:** the quality picker and the Even Out Volume row.
- **Where:** small, default settings.
- **Now:** the accessibility frames are 32 pt high for the segments and 28 pt for the switch row. The sliders and the Audio Labs button are 44 pt.
- **Should be:** 44 pt rows.
- **Rule:** theme.md, "Finger area: 44 pt on touch". hig/accessibility.md:76 (default 44, minimum 28).
- **Screenshot:** small-02-audio-popover-default.png. **Source:** `Bar:680-686`, `Bar:735-741`.
- **Fix:** `.frame(minHeight: 44)` on the switch row and a 44 pt high picker on touch. Drop `.controlSize(.small)` on touch.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-009
- **Severity:** Low. **Category:** accessibility. **Element:** the Crossfade slider's spoken value.
- **Where:** crossfade off. From source; VoiceOver itself was not run.
- **Now:** the screen shows "Gapless", while the slider's accessibility value is "0s".
- **Should be:** "Gapless" in both.
- **Rule:** hig/voiceover.md; WCAG 4.1.2 name, role, value.
- **Source:** `Bar:694` (visible text), `Bar:707` (`valueText`).
- **Fix:** use the same text for both.

## Sizes and modes

| Mode | Result |
|---|---|
| Largest text | Fails, finding 002 |
| Increase Contrast | Card darkens to `#3F2E2C`, grey label rises to 7.50:1, rim is stronger. Good |
| Reduce Transparency | Card turns solid `#161619`, grey label 9.72:1. Good |
| System light mode | Stays dark, as intended |
| Reduce Motion | Opens and works; only the resting state was captured, so the motion itself was not judged |

Text contrast at default settings: title 10.51:1, grey labels and values 6.38:1.

## Bugs

None found.

## Not tested

- Large iPhone (`97B8F0C9-6370-465F-AC3F-2FB578179067`): the app was installed and launched, but the simulator control tool had no permission from the user for this device, and its request had gone unanswered. No screenshot was taken there.
- Quality popover ("Stats for nerds"): not reachable on iPhone.
- Signed-in state.
- VoiceOver running, and the pressed state of each control.
- Frame rate: needs device check.
- Popover while no song is loaded or while one is loading.
- Form tests: there are no text fields on this screen.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
