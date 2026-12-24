# iPhone, Round 1: Queue box (empty and filled)

Build r1.app, signed out. Measured on KresAudit small (375 x 667 pt, 2x). **KresAudit large was not tested**: the
simulator panel refused access to it because nobody was there to answer its question, so it was shut down again without
a screenshot. Every value below is from the small phone. Frames are in points (tap-space pixels divided by 2).

Verdict: **FAIL**. Lowest score 2.

Shorthand: `FG` = `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift`,
`RS` = `Sources/KresUI/Shared/RootSplitView.swift`, `SS` = `audit/round-1/screenshots/iphone/queue-box-empty-and-filled/`.
Contrast is the text pixel farthest from the background against the most common background colour in the same area.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Accent follows the cover, hairlines and dark surfaces match; text on the AutoPlay accent does not follow theme.md:15 |
| Layout | 2 | With the full player bar the box starts at y 36 and lies under the round buttons, which end at y 76 |
| Hierarchy | 4 | Now Playing, Up Next, Previously Played read in the right order; the current row is clear |
| Typography | 4 | Text styles throughout, nothing seen below 11 pt; growth is capped, scored under accessibility |
| Consistency | 3 | Remove is red by swipe but has an accent-coloured icon in the menu; Play Next moves by swipe and copies by menu |
| Feedback | 3 | Rows move and swipe pills fill well; Clear and Remove give no way back, the lifted row is unreadable |
| States | 4 | Empty, filled, playing, paused and cleared all exist; Up Next with no songs has no text |
| Usability | 2 | Close opens Search in one layout; reordering has no visible sign on touch |
| Accessibility | 3 | Three contrast failures, text stops at xLarge, no heading or selected traits |
| Responsive | 2 | The box does not fit the 667 pt high phone together with the full player bar; large phone not tested |
| Copy | 3 | "Previously Played" lists songs that never played; the Party button is read as "Start Party" but only opens a page |
| Motion and performance | 4 | Grows from its button in about 0.4 s, plain fade with Reduce Motion; frame rate: needs device check |
| Liquid Glass and Apple design | 3 | One glass panel with fills inside is right; the box overlaps the glass pill by 5 pt |

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Queue button in the player pill | Opens the box, a second tap closes it |
| 2 | Close | Works with the pill; opens Search with the full bar (Bug 1) |
| 3 | Lyrics tab | Switches to the lyrics box |
| 4 | Queue tab | Switches back |
| 5 | Party | Opens the Party page; closed by swiping down. "Start Party" there was not pressed |
| 6 | AutoPlay | Off and on again, label and fill change |
| 7 | Clear | Removes all upcoming songs at once, no undo |
| 8 | Tap on an upcoming row | Plays that song |
| 9 | Tap on the Now Playing row | Starts the song again from 0:00 |
| 10 | Swipe right on an upcoming row (Play Next) | Moves the song to the top |
| 11 | Swipe left on an upcoming row (Remove) | Removes it |
| 12 | Swipe left on a Previously Played row | Removes it |
| 13 | Hold and drag a row | Reorders, when the finger moves after about 0.4 s |
| 14 | Row menu: Play Now | Plays the wrong copy of a repeated song (Bug 2) |
| 15 | Row menu: Play Next | Adds a second copy (Bug 3) |
| 16 | Row menu: Add to Queue | Adds a copy at the end |
| 17 | Row menu: Go to Artist | Opens the artist behind the box, which stays open |
| 18 | Row menu: Song Info… | Opens the sheet, Done closes it |
| 19 | Row menu: Copy Title | Clipboard holds "title — artist" |
| 20 | Row menu: Remove from Queue | Removes the row |
| 21 | Scrolling the list | Works, except for very fast flicks on a row (Bug 4) |

Not executed: Go to Album in the row menu, swipe right on a Previously Played row, menus of the Now Playing and
Previously Played rows, pressed state (not captured), an active party with "Added by" (never start a Party), loading and
error states (not reached), VoiceOver speech (traits read from the tree only), 120 Hz motion.
Not tested: the large phone, signed-in state.
System light mode changes nothing, as intended (`SS`small-13). Settings were put back afterwards.

## Findings

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-001: the box lies under the round buttons
- Severity: High. Category: layout, responsive. Element: whole box, its tabs and Close.
- Small phone, normal text, filled, full player bar.
- Steps: open the queue from the pill, hold a row, Go to Artist. The new page brings the full player bar back.
- Now: box top y 36. Back (82-138, 20-76), Explore (235-291) and Search (307-363) cover the Lyrics tab, the end of the
  Queue tab and the Close cross, whose centre is at (331, 68).
- Should be: box top at least 8 pt below the round buttons, y 84 or more. The height gives way, not the position.
- Rule: Apple Layout, "Guides and safe areas".
- Screenshot: `SS`small-08-under-round-buttons.png, `SS`small-09-cleared-paused.png.
- Source: `Sources/KresUI/State/AppFeature.swift:74-89` limits the height to the page minus margins only;
  `RS`:279-282 places it.
- Fix: take the height of the top row (`FoldingMenu.room`) off the page rect handed to `PanelBox.frame`.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-002: the lifted row is see-through and unreadable
- Severity: Medium. Category: visual state. Element: row while its menu is open or while it is dragged.
- Small phone, filled. Steps: hold the second upcoming row for 1 s; or hold 0.4 s and drag.
- Now: the preview has no background. "ขึ้นใจ (3am call)" is drawn straight over "นาฬิกาทราย (sign)" and both artists mix.
- Should be: preview on solid `elevatedSurface` #161619 with the row's own 12 pt continuous corners.
- Rule: Apple Context menus, "Mobile (iOS, iPadOS)": the preview clarifies the target and matches its shape.
- Screenshot: `SS`small-03-row-menu.png, `SS`small-15-reorder-drag.png.
- Source: `FG`:1163-1185 fills only the current or hovered row; `FG`:1191 has no preview; `FG`:901 has no drag preview.
- Fix: give `.contextMenu` and `.onDrag` a preview of the row on `elevatedSurface`.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-003: the empty-state sentence is too faint
- Severity: Medium. Category: accessibility, contrast. Element: "Play a song or album to fill Up Next."
- Small phone, empty, normal and largest text.
- Now: #847879 on #342829 = 3.34:1; at the largest text size #7A6C6F on #291B1B = 3.32:1.
- Should be: at least 4.5:1, for example white 64 %, which the artist lines in the same box use (6.5:1 on a queue row).
- Rule: theme.md:47; Apple Accessibility, "Vision".
- Screenshot: `SS`small-01-empty.png, `SS`small-10-empty-largest-text.png.
- Source: `FG`:808-812, the description keeps the system secondary colour on glass.
- Fix: set the description's `foregroundStyle` to `.white.opacity(0.64)` or more.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-004: artists under Previously Played are too faint
- Severity: Low. Category: accessibility, contrast. Element: artist line of played rows.
- Small phone, filled, scrolled to the end.
- Now: 4.40, 3.78, 4.68 and 4.21:1 on four rows. White 64 % is multiplied by the row's 0.68 opacity, about 44 % in all.
- Should be: 4.5:1 on every row.
- Rule: theme.md:47; Apple Accessibility, "Vision".
- Screenshot: `SS`small-07-previously-played.png.
- Source: `FG`:961 with `FG`:1130.
- Fix: dim only the cover and the title, and keep the artist at white 64 %.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-005: AutoPlay words use the weaker of white and black
- Severity: Medium. Category: accessibility, contrast. Element: AutoPlay, on.
- Small phone, cover with accent #D45D48.
- Now: white semibold caption2 (11 pt at the default size) on #D45D48 = 3.85:1. Black at full strength would give 5.45:1 (calculated).
- Should be: 4.5:1, with the colour that reads better.
- Rule: theme.md:15 ("white or black, whichever reads better") and theme.md:47.
- Screenshot: `SS`small-02-filled.png.
- Source: `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:19`, white is kept down to 2.6:1. Used at `FG`:1023.
- Fix: compare both ratios and take the higher, or raise the limit to 4.5. This affects every accent button.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-006: the playing icon fades into its row on blue covers
- Severity: Low. Category: accessibility, contrast. Element: speaker icon of the Now Playing row.
- Small phone, two blue covers.
- Now: #1372D2 on #1D3651 = 2.57:1, and #0E85AD on #1B3F4B = 2.68:1. With a red cover it is 3.35:1.
- Should be: at least 3:1 for an icon that carries state, which white reaches on this row (the white title measures 11:1).
- Rule: WCAG 1.4.11, the level Apple Accessibility "Vision" refers to; theme.md:42, no colour on symbols.
- Screenshot: `SS`small-06-play-now-wrong-copy.png, `SS`small-11-filled-largest-text.png.
- Source: `FG`:1144-1146 on `FG`:1166.
- Fix: draw the icon white; the row's fill already carries the accent.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-007: text stops growing at xLarge
- Severity: Medium. Category: accessibility, text size. Element: all text in the box.
- Small phone, accessibility-extra-extra-extra-large, empty and filled.
- Now: rows grow from 58 to about 62 pt and the text by about one step, while the page behind goes on growing.
- Should be: the list follows the setting as pages do (`pageTextSize()`, accessibility2); it scrolls, so it has room.
- Rule: Apple Accessibility, "Vision": enlarge text by at least 200 percent; Apple Layout, "Adaptability".
- Screenshot: `SS`small-10-empty-largest-text.png, `SS`small-11-filled-largest-text.png.
- Source: `RS`:1022, `.chromeTextSize()`; limit in `Sources/KresUI/Shared/Theme/TouchDesign.swift`.
- Fix: keep the cap on the tab row, and use `pageTextSize()` on `QueuePanelView` with two-line titles.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-008: nothing shows that rows can be moved
- Severity: Medium. Category: usability. Element: upcoming rows.
- Small phone, filled. Steps: look at a row, then hold it.
- Now: the three-line handle appears only under a pointer, so never on touch. Holding still opens the menu, which has
  no move command. Only moving after about 0.4 s reorders.
- Should be: a visible handle at the end of each upcoming row on touch, white 65 %, 44 pt area.
- Rule: Apple Drag and drop, "Best practices": offer alternative ways; ios-design-guidelines rule 6.3.
- Screenshot: `SS`small-02-filled.png.
- Source: `FG`:1147, `isDraggable && isHovering`.
- Fix: show the handle when `SystemDevice.isTouch`, and add Move Up and Move Down accessibility actions.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-009: Clear cannot be undone
- Severity: Medium. Category: feedback. Element: Clear, Remove.
- Small phone, filled. Steps: tap Clear beside AutoPlay.
- Now: every upcoming song is gone at once, with no confirmation, message or undo. "Up Next" then stands above nothing.
- Should be: a short "Queue cleared" message with Undo, and one line of text under the empty Up Next.
- Rule: Apple Undo and redo, opening paragraph and "Best practices".
- Screenshot: `SS`small-09-cleared-paused.png.
- Source: `FG`:998-1018; `Sources/RushCore/Playback/DualDeckAudioEngine.swift:474-485` keeps no copy.
- Fix: keep the removed songs until the message has gone.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-010: "Previously Played" lists songs that never played
- Severity: Low. Category: copy. Element: section title.
- Small phone, filled. Steps: after a fresh launch, tap the third song of a Home section, open the queue, scroll down.
- Now: songs one and two of the section stand under "Previously Played" although neither was played.
- Should be: "Earlier in Queue", which is true in both cases.
- Rule: Apple Writing, "Best practices"; ux-copy, say exactly what you mean.
- Screenshot: `SS`small-14-previously-played-not-played.png.
- Source: `FG`:921-924, everything before `currentIndex`.
- Fix: rename the section in all languages.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-011: VoiceOver gets no headings and no selected tab
- Severity: Medium. Category: accessibility. Element: section titles, Lyrics and Queue tabs, AutoPlay, Party.
- Small phone, read from the accessibility tree.
- Now: "Now Playing", "Up Next" and "Previously Played" are plain text, while Home's titles are headings. The tabs have
  no selected trait, though the Search button has one. AutoPlay is read as "AutoPlay On — Plays similar songs when queue
  ends". The Party button is read as "Start Party" but only opens a page.
- Should be: header trait on the three titles, selected trait on the open tab, label "AutoPlay" with value On or Off,
  label "Party".
- Rule: Apple VoiceOver, "Navigation".
- Screenshot: `SS`small-02-filled.png.
- Source: `FG`:1026-1032, `FG`:979, `FG`:1044; `RS` tab buttons in `SidePanelColumn`.
- Fix: `.accessibilityAddTraits(.isHeader)` and `.isSelected`, and `.accessibilityValue` on AutoPlay.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-012: the box overlaps the player pill
- Severity: Low. Category: Liquid Glass, spacing. Element: left edge of the box.
- Small phone, both states, clearest with Reduce Transparency.
- Now: the pill spans x 12-64 and the box starts at x 59, so two glass shapes overlap by 5 pt.
- Should be: an 8 pt gap, box from x 72, 287 pt wide on this phone.
- Rule: theme.md:41, no glass on glass; Apple Materials, "Liquid Glass".
- Screenshot: `SS`small-12-contrast-transparency-motion.png.
- Source: `Sources/KresUI/State/AppFeature.swift:75`, fixed 300 pt width.
- Fix: limit the width to the page minus the pill, its margin and an 8 pt gap.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-013: Party is cut off from the empty message
- Severity: Low. Category: layout. Element: Party button, empty state.
- Small phone, empty.
- Now: the message ends at about y 461 and Party stands at y 586-630 on the bottom edge, with no visible shape at rest,
  so it reads as a loose caption.
- Should be: 16 pt below the message, with the `.filled` capsule (white 12 %).
- Rule: Apple Layout, "Visual hierarchy", related items together; theme.md:21, buttons are capsules.
- Screenshot: `SS`small-01-empty.png.
- Source: `FG`:807-815, the message view takes all free height; `FG`:1042.
- Fix: put Party in the `actions` of `ContentUnavailableView`, or fix the message's vertical size.

### IPHONE-QUEUE-BOX-EMPTY-AND-FILLED-014: the trash icon in the row menu is not red
- Severity: Low. Category: consistency, colour. Element: Remove from Queue.
- Small phone, row menu.
- Now: red words with an icon in the cover's accent: orange with one cover, blue with another.
- Should be: icon and words both in the destructive colour, as in the swipe action.
- Rule: theme.md:16; Apple Context menus, "Content".
- Screenshot: `SS`small-03-row-menu.png.
- Source: `FG`:1195, the inherited accent tint wins over the role.
- Fix: `.tint(RushTheme.destructive)` on that button.

## Bugs

### Bug 1: Close opens Search
- Severity: High.
- Steps: small phone, play a song, open the queue from the pill, hold a row, Go to Artist, tap the cross of the box.
- Expected: the box closes. Actual: Search opens and the box stays open over it. Only the strip below the round
  button, tapped at y 85, closed it.
- Source: `Sources/KresUI/State/AppFeature.swift:74-89`, `RS`:279-282.
- Likely cause: finding 001; the round buttons are drawn above the box and take the touch.

### Bug 2: Play Now plays another copy of the song
- Severity: Medium.
- Steps: have the same song twice in Up Next with a different song between, hold the second copy, Play Now.
- Expected: the second copy plays and the songs before it move to Previously Played. Actual: the first copy plays, and
  the song between and the second copy are still upcoming. `SS`small-06-play-now-wrong-copy.png.
- Source: `Sources/KresUI/Shared/Components/TrackRowView.swift:454-463`.
- Likely cause: the menu looks the song up with `firstIndex` by id; it does not know the row's index.

### Bug 3: Play Next in the menu copies, by swipe it moves
- Severity: Medium.
- Steps: hold the second upcoming row, Play Next. Compare with swiping the row to the right.
- Expected: the same result, the song moves to the top. Actual: the menu leaves the old row and adds a second copy.
  `SS`small-05-play-next-duplicate-autoplay-off.png.
- Source: `TrackRowView.swift:464-466` calls `playNext`; `FG`:861-868 calls `moveQueueItem`.
- Likely cause: the queue reuses the general song menu.

### Bug 4: a very fast flick on a row does not scroll
- Severity: Low, needs device check.
- Steps: flick 350 pt up or down in 0.15 s, starting on an upcoming or played row.
- Expected: the list scrolls, as Home did with the same flick. Actual: nothing moved in five of five tries at 0.15 s
  and one of one at 0.25 s. A flick that speeds up gradually, slower swipes, and a fast flick from the empty space
  beside Clear all scroll.
- Source: `Sources/KresUI/Shared/Components/GesturePrimitives.swift`, `RushSwipeActionRow`, `DragGesture(minimumDistance: 22)`.
- Likely cause, not proven: when the first movement is already longer than 22 pt, the row's drag wins over the scroll
  view. The simulator sends such a jump more readily than a finger does.

## Notes
- Open and close: `RustGlassTuning.smooth`, scale from the button with opacity, finished in about 0.4 s in a recording
  (`SS`small-17-open-close-frames.png). With Reduce Motion only a fade of about 0.15 s (`SS`small-16-reduce-motion-frames.png).
  Frame rate: `needs device check`.
- Reduce Transparency gives a solid #151518 panel, and text there measures 7.9:1 or more outside the current row.
- Corners: box 22, rows 12 with 10 pt padding, covers 8, all continuous; the rows are concentric with the box.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, apple-liquid-glass
