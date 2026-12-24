# Queue box (empty, filled, Party) — iPhone, Round 1

Device: iPhone 18 Pro simulator (iOS 27.3), 402 × 874 pt, dark app, signed out. Build `r1.app`.
Screenshots are in `audit/round-1/screenshots/iphone/queue-box-empty-filled-party/`.

**Result: FAIL** (lowest score 2).

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme | 4 | Glass box over a 55 % black backing, rows fill only, accent from the cover. AutoPlay is a solid accent fill (013). |
| Layout | 4 | Box 299 × 538 pt at x 87. Radius 22, rows 10 pt inside with radius 12, so corners are concentric. Text edges align at 106 pt. |
| Hierarchy | 4 | Now Playing, Up Next and Previously Played read in order. The AutoPlay toggle is the loudest element (013). |
| Type | 3 | Text styles are used, but the box stops growing at xLarge (002). |
| Consistency | 3 | Three button treatments in one row (009). Box clips hard where the full-screen queue fades (010). |
| Feedback | 2 | Swipe actions commit without ever showing their name (001). Add to Queue shows nothing (011). |
| Accessibility | 2 | Text size capped (002), two contrast failures (003), Increase Contrast ignored (004), states and headers not spoken (005). |
| Motion | 4 | Code only: scale from the button, opacity with Reduce Motion (`RootSplitView.swift:322-327`). Frame rate and the animation itself: needs device check. |
| Apple design | 3 | No reorder affordance (006), destructive Clear with no role or undo (008). |

## Controls used

| Control | Result |
|---|---|
| Queue button in the small pill | Opens the box, button turns accent (02) |
| Close (X), 44 pt | Closes the box |
| Lyrics / Queue tabs, 80 × 44 and 84 × 44 pt | Switch panes |
| Party button, empty and filled | Opens the Party sheet (03). 69 × 44 pt |
| Party sheet, swipe down | Dismisses |
| Current row, tap | Tapped; no visible change in the box. Restart not verified |
| Up Next row, tap | Jumps to that song |
| Previously Played row, tap | Plays that song |
| Context menu: Play Now | Restarted the current song when the row was a second copy of it (bug) |
| Context menu: Play Next | Added a second copy of a queued song (bug) |
| Context menu: Add to Queue | No visible feedback |
| Context menu: Go to Artist, Go to Album | Page opens, box stays on top of it (bug, 14) |
| Context menu: Song Info… | Sheet opens; Done closes it |
| Context menu: Copy Title | Menu closes. Clipboard not checked |
| Context menu: Remove from Queue | Row removed |
| AutoPlay | Off and on again; label and fill change (06) |
| Swipe left on a Previously Played row | Removed the row |
| Swipe right on a row | Previously Played: icon-only pill (08). Up Next: row moved to the top |
| Long press and drag a row | Row moved |
| Scroll the list | Slow drag works, quick flick does not (bug) |

States seen: empty, filled with Previously Played, Party not started, context menu, Reduce Transparency (box opaque,
12), Increase Contrast (11), largest text (09, 10, 13), system light mode (the whole run; the app stayed dark).
Reduce Motion was set for one relaunch; its animation was not captured.

Not executed, and why:
- **Clear**: the brief says never clear. Read in code only.
- **Start Party** in the sheet: the brief says never start a Party. Running Party (code, guests, Copy Link, End
  Party, "Added by" rows, Show Party) not tested.
- Loading and error states: the box has none that could be reached.
- Forms: the box has no field.
- Queue tab of the full-screen player: another screen. Other screen sizes and iPad: not tested by order.
- VoiceOver running for real: not tested; the accessibility tree was read instead.
- Signed-in state: not tested.

## Findings

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-001 — High — feedback
- **Element:** swipe action pill on queue rows. **State:** filled, any row.
- **Steps:** swipe a row right about 106 pt and hold.
- **Now:** only an icon in a capsule; no "Play Next" or "Remove" (08). The action still commits on release.
  The row moves at most `rubberBand(raw, 92)`. The label needs an offset above 0.55 × 66 = 36.3 pt, which needs a
  finger travel of about 109 pt. The action commits at 66 pt. So from 66 to 109 pt it commits unnamed.
  At 106 pt the offset is 35.7 pt.
- **Should be:** name visible at or before the commit point.
- **Rule:** `feedback.md` › Best practices.
- **Source:** `Sources/KresUI/Shared/Components/GesturePrimitives.swift:47,52,96,122-123`
- **Fix:** compute `progress` from the finger travel (`raw / triggerThreshold`), not from the damped offset.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-002 — High — accessibility
- **Element:** all text in the box. **Mode:** `accessibility-extra-extra-extra-large`.
- **Now:** capped at `.xLarge`. Rows grow from 58 to 62 pt while the page behind roughly doubles (09). The empty
  state barely grows (13).
- **Should be:** text that can grow by at least 200 %, with rows that wrap.
- **Rule:** `accessibility.md` › Vision, "Support larger text sizes".
- **Source:** `Sources/KresUI/Shared/Theme/TouchDesign.swift:63`, `Sources/KresUI/Shared/RootSplitView.swift:1022`
- **Fix:** raise the limit for the queue list to at least `.accessibility2`, let the box grow, and allow two title
  lines at accessibility sizes.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-003 — Medium — accessibility
- **Element:** empty-state description; artist line of Previously Played rows. **State:** normal.
- **Now:** sampled from pixels: description 3.47:1 (`#8B7388` on `#391D3B`, over a purple cover, 02). Previously
  played artist 4.03:1, 4.17:1 and 4.20:1 (07).
- **Should be:** at least 4.5:1.
- **Rule:** `theme.md` line 47; `accessibility.md` › Vision, contrast.
- **Source:** `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:808-812,961`
- **Fix:** drop `.opacity(0.68)` on the whole row and dim only the artwork. Give the description white 0.70 instead
  of the system secondary style.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-004 — Low — accessibility
- **Element:** section headers, artist lines, hairline. **Mode:** Increase Contrast on.
- **Now:** the fixed white values do not change (headers about `#B9B4B3`, 11, against `#BFBCBB` without it).
- **Should be:** stronger text and hairline, for example white 0.85 and `RushTheme.strongHairline`.
- **Rule:** `theme.md` line 49; `accessibility.md` › Vision.
- **Source:** `FloatingGlassPlayerBar.swift:1029,1130,1155`
- **Fix:** read `colorSchemeContrast` in the queue views, as `RustGlassEngine.swift:202` does for glass.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-005 — Medium — accessibility
- **Element:** section headers, current row, AutoPlay.
- **Now:** accessibility tree: "Now Playing", "Up Next", "Previously Played" are plain `StaticText`, with no Header
  trait. The current row is a `Button` with the same label form as the others, with no Selected trait or value.
  AutoPlay is a `Button` with no toggle or selected trait; its state is only in the label.
- **Should be:** `.isHeader` on headers, `.isSelected` or value "Now playing" on the current row, `.isToggle` with
  label "AutoPlay" and a value of on or off.
- **Rule:** `voiceover.md` › Descriptions and Navigation.
- **Source:** `FloatingGlassPlayerBar.swift:976-996,1026-1032,1117-1162`
- **Fix:** add those traits and values.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-006 — Medium — affordance
- **Element:** Up Next rows.
- **Now:** reorder works by long press and drag, but no handle is ever drawn on touch: `line.3.horizontal` shows
  only on hover. The same long press opens a context menu. No Move Up or Move Down action exists for VoiceOver.
- **Should be:** a visible handle on draggable rows, and accessibility actions to move a row.
- **Rule:** `lists-and-tables.md` › Best practices (let people reorder); `accessibility.md` › Mobility.
- **Screenshot:** 04. **Source:** `FloatingGlassPlayerBar.swift:901-916,1147`
- **Fix:** on touch always show the handle for `isDraggable`; add `.accessibilityAction(named: "Move Up")` and
  "Move Down".

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-008 — Medium — destructive action
- **Element:** Clear. **State:** filled. Not pressed.
- **Now:** neutral white 0.72 text that removes every upcoming song at once: no destructive role, confirmation or
  undo (from code).
- **Should be:** destructive styling (`#FF453A`) with an Undo, or a confirmation.
- **Rule:** `theme.md` line 16; `buttons.md` › Role; `undo-and-redo.md` › Best practices.
- **Screenshot:** 04. **Source:** `FloatingGlassPlayerBar.swift:998-1017`
- **Fix:** keep the removed songs and offer Undo.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-009 — Low — consistency
- **Element:** Party, AutoPlay, Clear row.
- **Now:** Party and AutoPlay padding 10 × 7 pt, Clear 8 × 4 pt. AutoPlay is a filled capsule; Party and Clear are
  bare text with no button shape. All three hit areas are 44 pt high.
- **Should be:** one padding (10 × 7) and a visible capsule fill (white 6 %) for the two plain buttons.
- **Rule:** `theme.md` line 21.
- **Screenshot:** 04. **Source:** `FloatingGlassPlayerBar.swift:1014-1015,1061-1062`
- **Fix:** share one padding and a subtle fill.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-010 — Low — scroll edge
- **Element:** list under the tab bar and at the box's bottom.
- **Now:** rows are cut through the middle by a hard edge (07: a cover and a name sliced under the hairline; 04: the
  last row). The full-screen player's queue fades the same list.
- **Should be:** the same soft fade, about 3 % at the top and 6 % at the bottom.
- **Rule:** `theme.md` line 44; `scroll-views.md` › Scroll edge effects.
- **Source:** `RootSplitView.swift:1021`; compare `ImmersiveNowPlayingView.swift:896-907`
- **Fix:** move that mask into `QueuePanelView`.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-011 — Low — feedback
- **Element:** Add to Queue in a row's context menu.
- **Now:** the menu closes and nothing visible changes; the song lands far down the list. No haptic was checked.
- **Should be:** a brief confirmation, or the list shows the added row.
- **Rule:** `feedback.md` › Best practices.
- **Source:** `Sources/KresUI/Shared/Components/TrackRowView.swift:467-469`
- **Fix:** show a short "Added to Queue" notice in the box.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-012 — Low — wording
- **Element:** empty title.
- **Now:** "Queue is empty" (sentence case) beside title case "Now Playing", "Up Next", "Previously Played".
- **Should be:** "Queue Is Empty".
- **Rule:** `writing.md` › Best practices, consistent capitalization.
- **Screenshot:** 02. **Source:** `FloatingGlassPlayerBar.swift:809`
- **Fix:** change the string and its translations.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-013 — Low — colour
- **Element:** AutoPlay when on.
- **Now:** solid accent fill, stronger than the current-song row (accent 20 %). It is on by default.
- **Should be:** a tinted fill (accent 30 %, as the selected tab).
- **Rule:** `theme.md` line 21, accent only for the main action.
- **Screenshot:** 04. **Source:** `FloatingGlassPlayerBar.swift:976-992`
- **Fix:** use the tab's selected style for this toggle.

### IPHONE-QUEUE-BOX-EMPTY-FILLED-PARTY-014 — Low — modality
- **Element:** Party sheet.
- **Now:** a grabber and swipe down are the only way out; there is no Close button (03, 10).
- **Should be:** a close button, 44 pt, as other controls in the app have.
- **Rule:** `sheets.md` › Mobile (iOS, iPadOS), button placement; my judgment that a visible way out is needed.
- **Source:** `Sources/KresUI/Shared/Screens/PartyView.swift:8-22`
- **Fix:** add a Close button at the top.

(007 is not used: that item is listed under Bugs.)

## What works

- Reduce Transparency makes the box opaque (12).
- Box, row and artwork corners nest evenly; row and header edges align.
- Empty state says what to do, and keeps Party reachable.
- The Party sheet reflows cleanly at the largest text size (10).
- The page stays usable above the box: a song tapped there starts and fills the list.

## Bugs

| Severity | Steps | Expected | Actual | Where | Likely cause |
|---|---|---|---|---|---|
| High | Filled box, flick the list (swipe of 0.1 to 0.15 s) | List scrolls | Three 0.15 s downward flicks and several 0.1 to 0.3 s swipes left the list unchanged. A 0.5 s drag scrolls. The Home page scrolls with a 0.15 s flick. Needs device check | `GesturePrimitives.swift:63-80`, `FloatingGlassPlayerBar.swift:901` | Not proven: row drag gestures compete with the scroll view |
| Medium | Long press an Up Next row, Play Next | The row moves to the top | A second copy is inserted. Swipe Play Next moves the row | `TrackRowView.swift:464-466`, `DualDeckAudioEngine.swift:414` | Menu calls `playNext`, which inserts; the swipe calls `moveQueueItem` |
| Low | Queue holds the current song twice; long press the later copy, Play Now | Jumps to that copy | The current song restarts, queue position unchanged | `DualDeckAudioEngine.swift:293`, `TrackRowView.swift:461` | `play(track:inQueue:)` takes the first index with that id |
| Medium | Box open, context menu, Go to Artist or Go to Album | The page is visible | The box stays over the page just opened (14) | `RootSplitView.swift:312-334`, `AppState.swift` navigation | `sidePanel` is not cleared on navigation |
| Low | Start a song from Home "Song mixes", open the queue | Rows show song length | No row shows a length; the album page shows one for the same song | `FloatingGlassPlayerBar.swift:1152` | Not proven: these tracks carry no duration |

## Skills called

`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.

Apple pages were checked by their headings and searched lines, not read in full.

Simulator settings were put back (text size large, Increase Contrast off, Reduce Transparency off, Reduce Motion
key removed) and the simulator was shut down.
