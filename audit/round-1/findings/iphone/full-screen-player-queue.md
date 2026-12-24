# Full-screen player: Queue (iPhone, Round 1)

Device: iPhone 18 Pro simulator, iOS 27.3, signed out. 402 pt wide. Sizes are points (accessibility tree units / 1.79, or screenshot pixels / 3).
Screenshots are in `audit/round-1/screenshots/iphone/full-screen-player-queue/`.

## Verdict: FAIL

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Dark and cover accent hold. The queue list and the song card are glass, though content should be solid |
| Layout | 2 | Tab bar and Close move about 19 pt between Cover and Queue. Only 2 Up Next rows show at the top of the list |
| Hierarchy | 3 | The current song is shown twice, and the upper card takes 241 pt before the queue starts |
| Type | 3 | Queue rows use 15/12 pt, not the theme's row styles (17/15 pt). Text stops growing at xLarge |
| Consistency | 3 | Panels of 20 and 24 pt radius sit together. One icon stands for two actions. Swipe actions are custom pills |
| Feedback | 2 | Swipe commits before it shows its name. Removing and clearing have no undo. Adding and copying say nothing |
| Accessibility | 2 | Contrast 3.4 to 4.0:1, no AX sizes, Close frame 365 pt wide, no Shuffle state |
| Motion | 4 | Springs and Reduce Motion branches in code. Feel and frame rate need a device check |
| Apple design | 3 | Glass content layer, glass inside a glass sheet, hidden reorder, square drag preview |

## Findings

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-001
- Severity: High. Category: layout.
- Element: Close button and Cover/Lyrics/Queue bar.
- Size/mode/state: default text, switching Cover to Queue.
- Steps: open the player, tap Cover, note the positions, tap Queue.
- Now: the Close top is at 51 pt on Cover and 70 pt on Queue. The tab bar top is at 804 pt on Cover and 785 pt on Queue. Both jump 19 pt.
- Should be: Close and the tab bar stay at the same place on all three tabs.
- Rule: `layout.md › Visual hierarchy`; theme.md "iPhone upright; iPad is the iPhone layout".
- Screenshots: `20-cover-for-bar-position.png`, `21-queue-for-bar-position.png`.
- Source: `Shared/Player/ImmersiveNowPlayingView.swift:45-95` (body), `:382` (paneBar).
- Fix: give the content area a flexible height that never exceeds the safe area (let the cover shrink), so the outer VStack does not overflow and re-centre.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-002
- Severity: High. Category: hierarchy.
- Element: song card above the queue.
- Size/mode/state: default text, any queue.
- Steps: open the Queue tab.
- Now: the card with cover, title, slider and transport is about 241 pt high (y 130 to 371). The "Now Playing" row below repeats the same song. At the top of the list only 2 Up Next rows are fully visible; 1.5 at AX5.
- Should be: a compact header (cover, title, play/pause), or no separate Now Playing row, so at least 5 upcoming rows fit.
- Rule: `layout.md › Visual hierarchy`.
- Screenshots: `01-queue.png`, `14-ax5-top.png`.
- Source: `ImmersiveNowPlayingView.swift:428-530`; `Shared/Player/FloatingGlassPlayerBar.swift:818-832`.
- Fix: on the Queue tab drop either the header transport or the Now Playing section.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-003
- Severity: Medium. Category: theme / material.
- Element: queue panel (radius 24) and song card (radius 20).
- Size/mode/state: normal. With Reduce Transparency they turn solid, which works.
- Now: a scrolling list of songs sits on `.regular` glass.
- Should be: solid `elevatedSurface #161619`; glass only for the floating controls.
- Rule: theme.md "Content is solid. Glass is for controls that float above it"; `materials.md › Liquid Glass`.
- Screenshots: `01-queue.png`, `17-reduce-transparency-motion.png`.
- Source: `ImmersiveNowPlayingView.swift:519, :910`.
- Fix: replace `rustGlassMaterial` on both panels with a solid fill, tinted from the cover if wanted.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-004
- Severity: High. Category: accessibility (contrast).
- Element: secondary text and the AutoPlay capsule.
- Size/mode/state: default text, brown and orange cover accents.
- Now (sampled): Previously Played artist 3.38:1 and 3.46:1; Now Playing artist 3.86:1; white "AutoPlay" 11 pt on accent (183,108,71) 4.0:1.
- Should be: 4.5:1 or more. Black on that accent would be about 5.2:1.
- Rule: theme.md Apple rule 7; `accessibility.md › Vision`; theme.md "Text on accent: white or black, whichever reads better".
- Screenshots: `01-queue.png`, `12-previously-played-rows.png`.
- Source: `FloatingGlassPlayerBar.swift:961` (`.opacity(0.68)` on the whole row), `:1129-1140`; `Shared/Theme/ArtworkPalette.swift:16`.
- Fix: drop the row opacity and dim the title to secondary instead; choose on-accent from the colour actually drawn.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-005
- Severity: High. Category: accessibility (Dynamic Type).
- Element: whole queue list.
- Size/mode/state: accessibility-extra-extra-extra-large.
- Now: text grows only to xLarge (row 58 to 62 pt). Long titles truncate on one line.
- Should be: the list follows the accessibility sizes (at least to AX2, as pages do), titles on two lines.
- Rule: `typography.md › Supporting Dynamic Type`.
- Screenshots: `13-ax5-scrolled.png`, `14-ax5-top.png`.
- Source: `ImmersiveNowPlayingView.swift:93` (`.chromeTextSize()` on the whole view); `FloatingGlassPlayerBar.swift:1127`.
- Fix: apply `chromeTextSize()` to the header and tab bar only, `pageTextSize()` to the list.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-006
- Severity: Medium. Category: type.
- Element: row title, row artist, Party / AutoPlay / Clear.
- Size/mode/state: default text.
- Now: title `.kres(13)` = subheadline 15 pt; artist `.kres(11)` = caption 12 pt; buttons `.kres(10.5)` = caption2 11 pt.
- Should be: `RushTheme.rowTitle` (body 17) and `rowSubtitle` (subheadline 15); buttons footnote 13 or larger.
- Rule: `Shared/Theme/RushTheme.swift` rowTitle comment (song names get the full reading size); theme.md Apple rule 6.
- Screenshot: `01-queue.png`.
- Source: `FloatingGlassPlayerBar.swift:1125, :1137, :990, :1012, :1054`.
- Fix: use the row tokens.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-007
- Severity: High. Category: feedback (swipe actions).
- Element: swipe right (Play Next) and swipe left (Remove) on a row.
- Size/mode/state: mid-swipe.
- Steps: drag a row sideways about 60 pt and hold.
- Now: the action fires from 66 pt of finger travel. At that point the row has moved only about 26 pt (rubber band), and the pill is icon-only and faded. Its name needs `progress > 0.55`, about 110 pt of travel. The pill, about 37 x 31 pt, overlaps the cover, and the cover is clipped on the other side.
- Should be: full-height action that follows the finger 1:1, with icon and name readable before the commit point.
- Rule: `lists-and-tables.md › Best practices`; `feedback.md › Best practices`.
- Screenshots: `03-swipe-remove.png`, `04-swipe-playnext.png`.
- Source: `Shared/Components/GesturePrimitives.swift:40-41, :92-112, :118-134`.
- Fix: use a 1:1 offset up to the action width, show the label at once, keep the row clear of the pill.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-008
- Severity: Medium. Category: feedback (undo).
- Element: swipe Remove, "Remove from Queue", "Clear".
- Size/mode/state: normal.
- Steps: swipe a row left past the threshold.
- Now: the song goes at once (20 to 19 songs) with no undo. "Clear" is 11 pt grey text, not marked destructive, and its code empties Up Next with no confirmation (read from code, not pressed).
- Should be: an Undo for a few seconds; Clear with `RushTheme.destructive #FF453A` or a confirmation.
- Rule: `undo-and-redo.md › Best practices`; theme.md "Destructive `#FF453A`".
- Screenshots: `03-swipe-remove.png`, `01-queue.png`.
- Source: `FloatingGlassPlayerBar.swift:999-1022, :866-879`.
- Fix: keep the removed items and offer Undo.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-009
- Severity: Medium. Category: visual state (drag to reorder).
- Element: Up Next row.
- Size/mode/state: resting and lifted.
- Steps: long press a row and drag to another place.
- Now: no reorder handle at rest (it appears on pointer hover only). The lifted preview is a square-cornered box drawn over an unfaded copy of the row, so text doubles.
- Should be: a visible handle on touch; preview clipped to the 12 pt continuous row shape; the source row hidden or dimmed.
- Rule: `drag-and-drop.md › Providing feedback`.
- Screenshot: `10-drag-reorder.png`.
- Source: `FloatingGlassPlayerBar.swift:896-917, :1147`.
- Fix: add `.contentShape(.dragPreview, rowShape)` and show `line.3.horizontal` on touch.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-010
- Severity: High. Category: accessibility presentation.
- Element: Close button; Shuffle; AutoPlay; Now Playing row.
- Size/mode/state: Queue tab reached from Cover.
- Steps: open on Cover, tap Queue, read the tree.
- Now: "Close" has a frame of 365 x 44 pt at y 70, lying under AirPlay and Audio Labs; reading the empty middle of the bar returns "Close". Shuffle has no on/selected state. AutoPlay's state is only inside its name ("AutoPlay On — Plays similar songs when queue ends"). The Now Playing row does not say it is playing.
- Should be: Close 44 x 44 pt; `.isSelected` or a value on Shuffle and AutoPlay; short label "AutoPlay" plus value; value "Playing" on the current row.
- Rule: `accessibility.md › Vision`.
- Screenshot: `01-queue.png`.
- Source: `ImmersiveNowPlayingView.swift:149-171, :780`; `FloatingGlassPlayerBar.swift:976`.
- Fix: put the accessibility frame on the 44 pt label, add traits and values.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-011
- Severity: Low. Category: visual state.
- Element: Now Playing row while paused.
- Now: the speaker icon goes away and nothing takes its place.
- Should be: a paused mark (for example a still `speaker.fill`).
- Rule: `feedback.md › Best practices`.
- Screenshot: `18-paused.png`.
- Source: `FloatingGlassPlayerBar.swift:1143`.
- Fix: show the icon for `isCurrent`, vary it by `isPlaying`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-012
- Severity: Low. Category: empty state.
- Element: Up Next with one song in the queue.
- Now: "Up Next" heading over about 175 pt of blank panel.
- Should be: one line, for example "Nothing up next. Add songs or turn on AutoPlay."
- Rule: `writing.md` (empty states).
- Screenshot: `19-one-song.png`.
- Source: `FloatingGlassPlayerBar.swift:850`.
- Fix: add the line when `upcomingStart >= queue.count`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-013
- Severity: Low. Category: consistency.
- Element: context menu icons; panel radii; spring.
- Now: "Go to Artist" and "Start Karaoke" use the same microphone icon. "Remove from Queue" has red text but an accent-coloured trash icon. The two stacked panels use radius 20 and 24. Swipe snap-back uses its own spring 0.32/0.82.
- Should be: one icon per meaning; trash in `#FF453A`; one panel radius (20, theme proposal); `RushMotion.ui`.
- Rule: `icons.md › Best practices`; theme.md "Proposed tokens" and "Drift measured".
- Screenshots: `05-context-menu.png`, `01-queue.png`.
- Source: `Shared/Components/TrackRowView.swift:472`; `ImmersiveNowPlayingView.swift:521, :912`; `GesturePrimitives.swift:143`.
- Fix: as above.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-014
- Severity: Medium. Category: material / layout / wording.
- Element: Song Info sheet (from a queue row).
- Size/mode/state: medium and large detents.
- Now: a second glass panel is drawn inside the system sheet (double bottom edge). Content sits in the middle with about 100 pt (medium) and 275 pt (large) empty above. No sheet title. "Track ID fRyhqobl0sk" is internal data.
- Should be: no inner glass; content pinned to the top; title "Song Info"; no Track ID.
- Rule: theme.md Apple rule 1 "No glass on glass"; `sheets.md › Best practices`.
- Screenshots: `06-song-info.png`, `07-song-info-large.png`.
- Source: `Shared/Player/TrackInfoSheet.swift:62, :105-113`.
- Fix: remove `rustGlassMaterial` on touch, add `Spacer` below the content.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-015
- Severity: Low. Category: feedback / wording.
- Element: "Copy Title" (menu and sheet), "Add to Queue", "Play Next".
- Now: nothing visible confirms them (only the song count changes for Add to Queue). "Copy Title" copies "Title — Artist".
- Should be: a short confirmation; label "Copy Title and Artist", or copy the title only.
- Rule: `feedback.md › Best practices`.
- Screenshot: `06-song-info.png`.
- Source: `TrackRowView.swift:464-501`; `TrackInfoSheet.swift:71-76`.
- Fix: brief toast or checkmark.

## Controls used

| Control | Result |
|---|---|
| Close | Player closes |
| AirPlay | Nothing appears on the simulator; needs device check |
| Audio Labs | Sheet opens; Done closes it (inside not audited here) |
| Like | Signed out: sign-in sheet; Cancel closes it |
| More Options | Menu opens |
| Playback slider (drag) | Seeks |
| Shuffle | Upcoming order changes; toggled back off |
| Previous, Next | Tapped, then Play/Pause; the song showed 0:00, paused |
| Play/Pause | Pauses |
| Repeat | Off, All, One, Off |
| Now Playing row | Restarts the current song |
| Up Next row | Plays it; earlier songs move to Previously Played |
| Swipe left | Removes |
| Swipe right | Moves the song to the top of Up Next |
| Drag down on a row | Reorders |
| Drag up on a row | One song left the queue (see Bugs) |
| List scroll | Works; Previously Played reached |
| AutoPlay | Off and on |
| Party | Party sheet opens; "Start Party" not pressed; swipe down closes |
| Row menu: Play Now, Play Next, Add to Queue, Song Info, Copy Title | Work |
| Menu: Go to Artist, Go to Album (player) | Nothing visible (see Bugs) |
| Song Info: Copy Title, grabber, Done | Work (grabber to large detent) |
| Cover, Lyrics, Queue tabs | Switch |

Not executed: "Clear" (last step of clearing, forbidden); "Start Party" (forbidden); Start Karaoke (another screen);
Song Info "Go to Artist"; swipes and menu on Previously Played rows; "Remove from Queue" menu item on purpose.
Note: the swipe tests did remove songs from the simulator's temporary queue.

Modes: AX5 text, Increase Contrast (panels darken, text holds), system light mode (stays dark), Reduce Transparency
(panels and bars turn solid), Reduce Motion (set by defaults; effect cannot be judged from stills: needs device check).
All settings were put back. Frame rate: needs device check.

Not tested: signed-in state (Like, Unlike); Party guest rows ("Added by"); empty queue state (the player cannot be
opened with nothing playing, and Clear keeps the current song); VoiceOver running; other screen sizes.

## Bugs

### B1. Go to Artist and Go to Album do nothing visible in the full-screen player
- Severity: High.
- Steps: play a song, open the player, More Options (or long press a queue row) > Go to Artist or Go to Album.
- Expected: the player closes and the artist or album page shows.
- Actual: the player stays. After Close, the page is there underneath. (Tried from More Options.)
- Where: `Shared/Components/TrackRowView.swift:472-491`.
- Likely cause: the menu calls `openArtist` / `openPlaylist` without `appState.isNowPlayingExpanded = false`, which `TrackInfoSheet.swift` does.
- Screenshot: `22-go-to-album-stays.png`.

### B2. A long press with a drag upwards removed a song
- Severity: Medium.
- Steps: long press the second Up Next row and drag up to the first row, then lift.
- Expected: the rows swap.
- Actual: the song left the queue (20 to 19).
- Where: `FloatingGlassPlayerBar.swift:901` (`onDrag`) with `:1185-1196` (`contextMenu`).
- Likely cause (not proven): the context menu opens on the same long press and the finger lifts on "Remove from Queue". Needs device check.

### B3. Queue rows show no song length
- Severity: Low.
- Steps: play a song from Home "Song mixes", open Queue.
- Expected: length at the right of each row.
- Actual: blank. The same song shows 4:22 on its album page.
- Where: `FloatingGlassPlayerBar.swift:1152`.
- Likely cause: `durationSeconds` is missing on tracks from the Home mix.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines,
design:design-system, apple-design, apple-liquid-glass, liquid-glass.
