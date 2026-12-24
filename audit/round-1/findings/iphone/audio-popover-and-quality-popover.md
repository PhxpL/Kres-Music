# Audio popover and quality popover: iPhone, Round 1

Device: iPhone 18 Pro simulator, iOS 27.3, 402 x 874 pt, signed out. Screenshot pixels / 3 = points.
Paths: `IV` = `Sources/KresUI/Shared/Player/ImmersiveNowPlayingView.swift`, `BAR` = `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift`.
Screenshots are in `audit/round-1/screenshots/iphone/audio-popover-and-quality-popover/`.

On iPhone the **audio popover** opens from the sliders button in the full-screen player (Lyrics and Queue tabs).
The **quality popover** ("Stats for nerds") does not exist on iPhone: `IV:178` hides its button when `compactChrome`
(width under 680 pt). The only quality information there is the "Streaming Quality" picker, the "Active Stream" row,
and a disabled "AAC · 131 kbps" row in the Cover tab's More Options menu.

## Verdict: FAIL

| Item | Score | Evidence |
|---|---|---|
| theme | 3 | Card is 16 pt radius glass floating inside a second, empty dark surface |
| layout | 2 | 295 x 392 pt card in the middle of a near-full-height sheet; 53.5 pt side margins |
| hierarchy | 4 | Title, quality, sliders, switch, button, stream read in order |
| type | 2 | At the largest text size six labels are truncated |
| consistency | 3 | The volume popover stays a popover on iPhone; this one becomes a sheet |
| feedback | 3 | Controls update at once, but a quality change does not say when it applies |
| accessibility | 2 | Truncation, 32 and 28 pt controls, no close control |
| motion | 4 | System sheet animation; nothing custom. Frame rate: needs device check |
| Apple design | 2 | A popover adapted into an empty sheet with a card inside it |

## Findings

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-001
- Severity: High
- Category: Layout / presentation
- Element: audio popover container
- State: any, default text size
- Steps: play a song, open the full-screen player, Lyrics tab, tap the sliders button.
- Now: the popover adapts to a sheet from y = 62 pt to the bottom. Its content is a separate 295 x 392 pt card at y = 255 to 647 pt. The rest is empty `#1C1C1E`. No grabber, no Done. A tap on the empty area does nothing; only a swipe down closes it.
- Should be: one surface. Either a real popover (`.presentationCompactAdaptation(.popover)`, as `PlayerPill.swift:128` does) or a sheet whose content fills the width, gutter 24 (`theme.md` line 17), with detents and a drag indicator, and no card of its own.
- Rule: `popovers.md` › Mobile (iOS, iPadOS), "Avoid displaying popovers in compact views"; `theme.md` line 22-25 and Apple rule 1 (no glass on glass).
- Screenshot: `01-audio-popover-default.png`
- Source: `IV:292-297`, `BAR:770-776`
- Fix: on touch and compact width, present the content as a sheet with `.presentationDetents([.medium, .large])` and `.presentationDragIndicator(.visible)`, and drop `.frame(width: 296)` and `.rustGlassMaterial` there.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-002
- Severity: High
- Category: Type / Dynamic Type
- Element: every label in the audio popover
- Size: `accessibility-extra-extra-extra-large`
- Steps: set the text size, open the popover.
- Now: "Audio & P…", "Streaming…", "Playback…", "Even Ou…", "Active Strea…", "YouTube…". The title is 72 pt tall (130 px at the 721 px tap scale) in a fixed 296 pt card. The segmented labels stay small. The accessibility tree shows 17 elements and no scroll.
- Should be: all labels readable: full width, wrapping, scrolling, or the player's own cap `.chromeTextSize()` (`Theme/TouchDesign.swift:61-65`), which the presented content does not get.
- Rule: `typography.md` › Supporting Dynamic Type; `theme.md` line 18.
- Screenshot: `04-audio-popover-ax5.png`
- Source: `IV:292-297`, `BAR:671-777`
- Fix: put the content in a `ScrollView`, let labels wrap, stack label and value at accessibility sizes. At least apply `.chromeTextSize()` to the presented view.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-003
- Severity: Medium
- Category: Accessibility / target size
- Element: "Streaming Quality" segmented control and "Even Out Volume" switch
- Now: segmented control 31.8 pt high; switch row 27.9 pt high (`.controlSize(.small)`).
- Should be: 44 pt finger area.
- Rule: `theme.md` line 22; `accessibility.md` › Mobility.
- Screenshot: `01-audio-popover-default.png`
- Source: `BAR:680-686`, `BAR:735-741`
- Fix: remove `.controlSize(.small)` on touch and give the picker a 44 pt row.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-004
- Severity: Medium
- Category: Contrast
- Element: "AAC · 131 kbps" row in More Options (the iPhone stand-in for the quality popover)
- State: Cover tab, menu open
- Now: a disabled menu button used to show information; text `#90787F` on `#5E4448`, 2.2:1.
- Should be: at least 4.5:1, as a caption or section header and not a disabled command.
- Rule: `theme.md` Apple rule 7.
- Screenshot: `03-cover-more-menu.png`
- Source: `IV:748-750`
- Fix: make it the header of a `Section`, or move it to a readable row in the audio popover, which already has "Active Stream".

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-005
- Severity: Low
- Category: Contrast
- Element: selected segment label and unfilled slider track
- Now: white on the selected segment `#8F8386` = 3.6:1. Unfilled track `#6C5E5E` on card `#4B3A3A` = 1.7:1 (with Reduce Transparency `#404042` on `#161619` = 1.7:1).
- Should be: 4.5:1 for the label, 3:1 for the track.
- Rule: `theme.md` Apple rule 7; `accessibility.md` › Vision.
- Screenshot: `01-audio-popover-default.png`, `07-audio-popover-reduce-transparency-motion.png`
- Source: `BAR:685`, `BAR:699-712`
- Fix: a darker surface behind the controls (solid `elevatedSurface #161619` lifts the label contrast) and a stronger track fill.

### IPHONE-AUDIO-POPOVER-AND-QUALITY-POPOVER-006
- Severity: Low
- Category: Wording
- Element: names around the popover
- Now: the button that opens it is "Audio Labs", its title is "Audio & Playback", and inside is a second button "Audio Labs" that opens a different screen.
- Should be: one name per destination. Name the opener "Audio & Playback"; keep "Audio Labs" for the full screen.
- Rule: `writing.md` › Best practices (consistent terms).
- Screenshot: `01-audio-popover-default.png`
- Source: `IV:270`, `BAR:496`, `BAR:672`
- Fix: change the `help:` label of both opener buttons.

## Passed
- Reduce Transparency: card turns solid `#161619` (`07-…png`).
- Increase Contrast: card and track colours change, text stays readable (`05-…png`).
- System light mode: the app stays dark (`06-…png`).
- Sliders, switch and segments show their value or selection at once. Sliders are 44 pt high.
- Reduce Motion: on for the last run; the popover opened normally.

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Sliders button ("Audio Labs") in full-screen player | Opens the popover as a sheet (Lyrics and Queue) |
| 2 | High | Selected |
| 3 | Medium | Selected |
| 4 | Data Saver | Selected; the current stream stayed at 131 kbps, a later one showed 50 kbps |
| 5 | Crossfade slider | Gapless to 7s and back |
| 6 | Playback Speed slider | 1x to 1.75x; reset to 1x in Audio Labs |
| 7 | Even Out Volume switch | Off and on |
| 8 | Audio Labs button | Opens the Audio Labs sheet; Done returns to the player |
| 9 | Tap outside the card | Nothing |
| 10 | Swipe down | Closes |
| 11 | More Options on Cover | Shows the disabled "AAC · 131 kbps" row and "Audio Labs" |

Settings were put back: High, Gapless, 1x, Even Out Volume on, text size large, Increase Contrast off, dark, Reduce
Motion and Reduce Transparency off. The simulator is shut down.

## Not tested
- Stats for nerds popover: not reachable on iPhone (`IV:178`).
- Signed-in state.
- Other iPhone sizes.
- Frame rate: needs device check.
- VoiceOver running (only the accessibility tree was read).
- AirPlay picker beside the button: not part of these popovers.
- Empty state with no stream ("Active Stream" row hidden): the popover is only reached with a song on iPhone.
- Pressed state of the controls.
- Largest text size with Reduce Transparency together.

## Bugs

| Severity | Steps | Expected | Actual | Where | Likely cause |
|---|---|---|---|---|---|
| Low | Play a song, open the popover, choose Data Saver, reopen | The stream changes, or the popover says it applies from the next song | "Active Stream" still 131 kbps, no note | `Sources/RushCore/Playback/DualDeckAudioEngine.swift:108-118`; `BAR:680-686` | Read from code: only an HLS item gets the new peak bit rate; the current file stream is kept |

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
