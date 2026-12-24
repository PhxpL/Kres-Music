# iPhone, Round 1: Full-screen player, Queue

**Result: FAIL.** Lowest score 2. 14 design findings, 4 bugs.

Build: `r1.app`. Small: `KresAudit small2`, 375 x 667 pt at 2x. Large: `KresAudit large2`, 440 x 956 pt at 3x.
Signed out, volume 2 %. Frames are in points from the accessibility tree. Contrast is sampled from screenshots:
the background is the 30th percentile and the text is the lightest 0.5 % of the pixels in the element's box, so
anti-aliased thin text can read slightly low.
Screenshots: `audit/round-1/screenshots/iphone/full-screen-player-queue/`.

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Colours follow the cover as intended, but up to five accent fills show at once (006) and the two cards have different corners (012) |
| 2 | Layout | 2 | On the small phone no upcoming song is visible when the Queue opens (001) |
| 3 | Hierarchy | 3 | The song playing is shown twice, one above the other, before the list starts (001) |
| 4 | Typography | 3 | Header title is cut to "GOOD BO…" at the default text size (003) |
| 5 | Consistency | 3 | "Audio Labs" names two different places (010); card corners 20 and 24 (012) |
| 6 | Feedback | 3 | Remove and Clear take effect at once with no way back (004) |
| 7 | States | 3 | "Up Next" with nothing under it has no text (009) |
| 8 | Usability | 3 | Reordering has no visible sign on touch (005) |
| 9 | Accessibility | 2 | Playing icon 1.50:1 and 1.88:1 (002), text stops growing at xLarge (007), Shuffle does not say it is on (008) |
| 10 | Responsive | 2 | Large phone shows 3 full rows, small phone 0 (001) |
| 11 | Copy | 3 | Button read as "Start Party" only opens the Party page (010) |
| 12 | Motion and performance | 4 | Pane change is one short cross-fade, spring 0.38/0.86, 0.16 s ease-out with Reduce Motion in code. Frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 3 | Glass capsule and glass circles inside a glass card (011) |

What works: every control on the Queue page has a finger area at least 44 pt high; Reduce Transparency gives solid `#161619` cards with
7.87:1 count text; Increase Contrast darkens the cards (count text 6.33:1); system light mode changes nothing, as
intended; pulling the list down at its top does not close the player.

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Queue icon (bottom row) | Opens the Queue, selected state correct |
| 2 | Cover icon | Shows the cover |
| 3 | Lyrics icon | Tapped; the lyrics page itself was not judged here |
| 4 | Close (chevron) | Closes the player |
| 5 | Drag down on the header card | Closes the player |
| 6 | AirPlay | No picker appeared in the simulator. Needs device check |
| 7 | Audio Labs (top right) | Opens "Audio & Playback" as a full-height sheet (013) |
| 8 | Streaming Quality | High to Medium and back |
| 9 | Crossfade slider | Gapless to 4s and back |
| 10 | Playback Speed slider | 1x to 1.5x; put back with Reset |
| 11 | Even Out Volume | Off and on again |
| 12 | Audio Labs button in that sheet | Opens the Audio Labs sheet; Reset and Done work |
| 13 | Like | Signed out: opens the sign-in sheet. Closed with Cancel, nothing typed |
| 14 | More Options | Menu with 9 actions and one disabled line, "AAC · 131 kbps". Opened and dismissed; its own items not run |
| 15 | Position slider | Drag seeks, 1:57 reached |
| 16 | Shuffle | On; reorders Up Next |
| 17 | Next, tap | Next song |
| 18 | Next, hold 2 s | Moves forward, 0:02 to 0:42 |
| 19 | Play / Pause | Pauses |
| 20 | Repeat | Off, All, One |
| 21 | Party | Opens the Party page only. Start Party was not pressed |
| 22 | AutoPlay | Turns off |
| 23 | Clear | Empties Up Next at once (004) |
| 24 | Now Playing row, tap | Restarts the song (BUG-3) |
| 25 | Up Next row, tap | Plays that song |
| 26 | Up Next row, swipe right | Moves the song to next |
| 27 | Up Next row, swipe left | Removes the song |
| 28 | Up Next row, hold and drag | Reorders the list |
| 29 | Row menu: Play Now | Plays that song |
| 30 | Row menu: Play Next | Adds a second copy (BUG-2) |
| 31 | Row menu: Add to Queue | Adds a second copy at the end, 20 to 21 songs |
| 32 | Row menu: Go to Album | Opens behind the player (BUG-1) |
| 33 | Row menu: Song Info… | Sheet opens, Done closes it |
| 34 | Row menu: Remove from Queue | Removes the song, 20 to 19 |
| 35 | Previously Played row, swipe right | Adds the song to Up Next |
| 36 | List scroll | Works slowly; a fast flick is ignored (BUG-4) |

Not executed, and why:
- Signed-in state (Like, Unlike): not tested: signed-in state.
- Party running and "Added by" rows: starting a Party is not allowed.
- "Queue is empty" page: not reachable, the full-screen button is disabled with no song and Clear keeps the current one.
- Previous (tap and hold), swipe left and tap on a Previously Played row: not run.
- Go to Artist and Copy Title in the row menu, and the items of the More Options menu: not run. Go to Artist is read from code only.
- Loading and playback error: not caught or forced.
- VoiceOver itself was not run; labels and frames come from the accessibility tree.
- Reduce Motion was switched on through the simulator's preferences. Frames show a short cross-fade, but they do not prove the app read the setting.
- Frame rate, haptics and AirPlay: needs device check.
- App in Thai: not run. Thai song names were on screen throughout and their marks are not clipped.

Settings: text size, contrast, appearance, Reduce Motion and Reduce Transparency were put back. Left changed inside
the audit app on the small simulator: Shuffle on, Repeat One, AutoPlay off. On both simulators: volume 2 %.

## Findings

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-001: No upcoming song is visible on the small phone
- Severity: high. Category: layout, responsive. Element: header card and Queue card.
- Where: small, default text size. Steps: play a song, open the full-screen player, tap Queue.
- Now: the header card is 241 pt high (y 88 to 329) and the Queue card 247 pt. Inside it the title, "Now Playing",
  a second copy of the song from the header, "Up Next" and a second line of buttons use all the room. The first
  upcoming row starts at y 580, below the visible list (about y 571). At the largest text size the buttons are gone too.
- Should be: at least two full upcoming rows (58 pt each) at 375 x 667. The large phone shows three.
- Rule: `theme.md:46` and the ios-design-guidelines skill, rule 1.4; Apple, Layout.
- Screenshots: `small-01-default.png`, `small-12-largest-text.png`, compare `large-01-default.png`.
- Source: `ImmersiveNowPlayingView.swift:58-67`, `:881-909`; `FloatingGlassPlayerBar.swift:819-847`.
- Fix: in the stacked layout leave out the "Now Playing" section, since the header card shows that song. That frees
  about 107 pt. Put the Party, AutoPlay and Clear buttons on the "Queue" title line or keep them on one line.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-002: Text and icons under the contrast minimum
- Severity: high. Category: accessibility, colour. Default contrast setting.

| Element | Now | Needed | Screenshot |
|---|---|---|---|
| Playing icon in the current row, red cover | `#B94836` on `#75463E`, 1.50:1 | 3:1 | `small-11-long-title.png` |
| Playing icon, orange cover | `#C37249` on `#785247`, 1.88:1 | 3:1 | `small-01-default.png` |
| Playing icon, gold cover (large) | `#AD792B` on `#655130`, 2.00:1 | 3:1 | `large-01-default.png` |
| Artist in a Previously Played row | `#A1958D` on `#574335`, 3.19:1 | 4.5:1 | `small-07-cleared-previous.png` |
| Artist in the current row | `#CDC1BB` on `#745242`, 3.94:1 | 4.5:1 | `small-01-default.png` |
| "AutoPlay" when on | white on `#B56C47`, 4.04:1 | 4.5:1 | `small-01-default.png` |
| Song count | `#C8C2BA` on `#665441`, 4.08:1 | 4.5:1 | `small-07-cleared-previous.png` |
| Menu icons, red cover | `#B94836` on `#76534E`, 1.30:1 | 3:1 | `small-06-more-menu.png` |

- Rule: `theme.md:47`; Apple, Accessibility, Vision.
- Source: `FloatingGlassPlayerBar.swift:1130` (artist 0.64), `:1146` (icon in accent), `:961` (row at 0.68);
  `ImmersiveNowPlayingView.swift:891` (count 0.64); `ArtworkPalette.swift:18` (white is kept down to 2.6:1).
- Fix: playing icon in white; artist and count at white 0.78 or more; do not dim a whole Previously Played row, dim
  only its cover; in `onAccent` choose white only at 4.5:1 or darken the accent behind small text; menu icons in white.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-003: The song title in the header is cut very early
- Severity: medium. Category: typography. Element: header title.
- Where: both sizes, default text size. Steps: play "GOOD BOY (feat. SOUR SAUCE)" and open Queue.
- Now: "GOOD BO…" in 94 pt of width on the small phone. "นาฬิกาทราย (sign)" is cut too. The player bar already
  moves a long title past, this header does not.
- Should be: the whole title can be read, with `ScrollingTitle` as in the player bar.
- Rule: `theme.md:27`; Apple, Typography, Supporting Dynamic Type.
- Screenshot: `small-11-long-title.png`. Source: `ImmersiveNowPlayingView.swift:438-441`.
- Fix: use `ScrollingTitle(text:reduceMotion:)` here.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-004: Clear and Remove cannot be undone
- Severity: medium. Category: feedback, usability. Element: Clear, swipe left on a row.
- Steps: tap Clear with 19 songs waiting. Or swipe a row left past 66 pt.
- Now: all upcoming songs go at once, with no question and no Undo. Clear sits 8 pt from AutoPlay and looks like a
  plain text button. One swipe of 66 pt removes a row when the finger lifts.
- Should be: a short "Queue cleared" message with Undo.
- Rule: Apple, Undo and redo, Best practices.
- Screenshots: `small-01-default.png` (before), `small-07-cleared-previous.png` (after).
- Source: `FloatingGlassPlayerBar.swift:998-1008`; `GesturePrimitives.swift:127-134`; `DualDeckAudioEngine.swift:474-485`.
- Fix: keep the removed songs and offer Undo for a few seconds.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-005: Nothing shows that songs can be reordered or swiped
- Severity: medium. Category: usability. Element: Up Next rows.
- Now: the three-line handle is drawn only while a pointer is over the row, so it never appears for a finger.
  Reordering works by holding and dragging, but the same hold also opens the row menu. No action for moving a row
  up or down is defined for VoiceOver in the code.
- Should be: a visible handle on touch, and Move Up / Move Down as accessibility actions.
- Rule: ios-design-guidelines skill, rules 5.7 and 6.3; Apple, Accessibility, Mobility.
- Screenshot: `small-02-scrolled.png`. Source: `FloatingGlassPlayerBar.swift:1147-1150`, `:901-916`.
- Fix: show `line.3.horizontal` when `isDraggable && SystemDevice.isTouch`; add `.accessibilityAction(named:)`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-006: Too many accent fills at once
- Severity: low. Category: colour, hierarchy. State: Shuffle, Repeat and AutoPlay on.
- Now: Play, Shuffle, Repeat, AutoPlay and the Queue icon can all have the same solid accent fill, and Play no
  longer stands out. `small-08-modes-on.png` shows four of them, with AutoPlay off.
- Should be: accent fill on Play and the selected bottom icon; "on" as a white 12 % fill with a white icon.
- Rule: `theme.md:21`, `theme.md:43`.
- Screenshots: `small-08-modes-on.png`, `small-01-default.png`.
- Source: `ImmersiveNowPlayingView.swift:781`, `:841`; `FloatingGlassPlayerBar.swift:977`.
- Fix: a quieter "on" style for `.choice` on touch, the same everywhere it is used.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-007: Text in the list stops growing at xLarge
- Severity: medium. Category: accessibility. Element: the whole Queue list.
- Steps: set the largest accessibility text size.
- Now: `chromeTextSize()` on the whole player stops all its text at xLarge. The song list is content, not chrome.
- Should be: list text grows like a page, to at least accessibility2 (`pageTextSize()`).
- Rule: Apple, Typography, Supporting Dynamic Type; ios-design-guidelines skill, rule 3.2.
- Screenshots: `small-12-largest-text.png`, `large-02-largest-text.png`.
- Source: `ImmersiveNowPlayingView.swift:93`; `TouchDesign.swift:63`.
- Fix: limit only the header and the bottom row; use `pageTextSize()` on `QueuePanelView`. Needs 001 first for room.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-008: Accessibility states and frames
- Severity: medium. Category: accessibility.
- Now: (a) Shuffle has the same label and no value or selected trait when on. Repeat has a value.
  (b) After changing from Cover to Queue the frame of Close is 339 x 44 pt on the small phone instead of 44 x 44, and
  lies over AirPlay and Audio Labs. It is 44 wide again when the player opens directly on Queue.
  (c) "Queue", "Now Playing", "Up Next" and "Previously Played" have no heading trait.
- Should be: value "On" / "Off"; a 44 x 44 frame at all times; headings marked.
- Rule: Apple, Accessibility, Vision; ios-design-guidelines skill, rule 5.1.
- Source: `ImmersiveNowPlayingView.swift:780-792`, `:152-175`, `:884`; `FloatingGlassPlayerBar.swift:1026-1032`.
- Fix: `.accessibilityValue` on Shuffle; `.accessibilityAddTraits(.isHeader)`; find why the frame keeps the row's
  width after the change (cause not known).

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-009: "Up Next" with nothing in it says nothing
- Severity: low. Category: states, copy. Steps: tap Clear.
- Now: the "Up Next" title and buttons, then "Previously Played" directly below.
- Should be: one line, for example "Nothing up next. AutoPlay adds similar songs." or, with AutoPlay off,
  "Nothing up next. Turn on AutoPlay to keep the music going."
- Rule: ux-copy skill, Empty States.
- Screenshot: `small-07-cleared-previous.png`. Source: `FloatingGlassPlayerBar.swift:851`, which has no `else`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-010: Names that do not match what happens
- Severity: low. Category: copy.
- Now: (a) the "Party" button is read as "Start Party" but only opens the Party page, where the real "Start Party" is.
  (b) The top-right button is named "Audio Labs" but opens "Audio & Playback", which holds another button "Audio Labs".
  The More Options menu has "Audio Labs" with the same icon as the top button and opens the other place.
- Should be: (a) "Party". (b) "Audio & Playback" for the top-right button.
- Rule: ux-copy skill, principle 3, Consistent.
- Source: `FloatingGlassPlayerBar.swift:1044`; `ImmersiveNowPlayingView.swift:270`, `:745`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-011: Glass on glass, and a song list on glass
- Severity: medium. Category: Liquid Glass. Element: header card, Queue card.
- Now: the header card is glass. The transport capsule, Like and More Options are glass again on top of it, each with
  its own rim. The Queue card, which is content, is glass as well.
- Should be: inside the header card, fills (`RustGlassInnerButton`) and no second glass capsule. Queue card solid
  `elevatedSurface` `#161619`, as it already is with Reduce Transparency.
- Rule: `theme.md:24`, `:25`, `:41`; Apple, Materials.
- Screenshots: `small-01-default.png`, `small-15-reduce-transparency.png`.
- Source: `ImmersiveNowPlayingView.swift:519`, `:725`, `:763`, `:858`, `:910`.
- Fix: a flag for the stacked header that draws these three without `rustGlassMaterial`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-012: The two cards have different corners
- Severity: low. Category: consistency.
- Now: header card 20, Queue card 24, both `.continuous`, same width, 14 pt apart.
- Should be: 20 for both (`RushRadius` panel). With 20 pt padding in the Queue card nothing inside needs 24.
- Rule: `theme.md:61`. Screenshot: `small-01-default.png`.
- Source: `ImmersiveNowPlayingView.swift:521`, `:912`.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-013: Audio & Playback is a small glass card in an empty full-height sheet
- Severity: medium. Category: layout, Liquid Glass. Steps: tap the top-right button.
- Now: a 296 pt wide glass card in the middle of a plain grey sheet. No grabber, no Done button; a tap on the empty
  area does nothing, only a swipe down closes it.
- Should be: a sheet that fits its content, with a grabber and a Done button, and the controls directly on it.
- Rule: Apple, Popovers, Mobile ("Avoid displaying popovers in compact views"); Apple, Sheets, Mobile.
- Screenshot: `small-05-audio-popover-as-sheet.png`.
- Source: `ImmersiveNowPlayingView.swift:292-297`; `FloatingGlassPlayerBar.swift:769-777`. The volume popover in
  `PlayerPill.swift:128` already sets `.presentationCompactAdaptation(.popover)`.
- Fix: on a phone, `.presentationDetents` with the content's height and `.presentationDragIndicator(.visible)`, and
  no fixed width or glass inside.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-014: The bin icon of "Remove from Queue" is not red
- Severity: low. Category: colour. Steps: hold an Up Next row.
- Now: the text is red, the bin icon has the song's accent `#C37249`, like the harmless items above it.
- Should be: icon and text both in the destructive colour, `#FF453A`.
- Rule: `theme.md:16`; Apple, Context menus, Best practices.
- Screenshot: `small-03-row-menu.png`. Source: `FloatingGlassPlayerBar.swift:1195`. Likely the accent `tint` of the
  app reaches the menu's icons.

## Bugs

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-BUG-1: Go to Album opens behind the player
- Severity: high. Steps: open Queue, hold an Up Next row, tap Go to Album.
- Expected: the player closes and the album shows. Actual: nothing seems to happen. The album page is there once the
  player is closed by hand.
- Screenshots: `small-09-go-to-album-nothing.png`, `small-10-album-was-behind.png`.
- Source: `TrackRowView.swift:470-488`; `AppState.swift:870`, `:920`, `:930`.
- Likely cause: the menu calls `openPlaylist` / `openArtist`, and neither sets `isNowPlayingExpanded = false`. The
  artist name in `ImmersiveNowPlayingView.swift:613` does. By the same code Go to Artist should fail too, not run.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-BUG-2: Play Next in the row menu adds a second copy
- Severity: medium. Steps: hold a song that is already in Up Next, tap Play Next.
- Expected: the song moves to the front, as the swipe named "Play Next" does. Actual: a copy is added and the
  original stays, 20 to 21 songs.
- Screenshot: `small-04-play-next-duplicate.png`.
- Source: `TrackRowView.swift:464-466`; `DualDeckAudioEngine.swift:414`, `:1147`; swipe: `FloatingGlassPlayerBar.swift:862-867`.
- Likely cause: the shared song menu always inserts and does not know that the row is a queue row.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-BUG-3: Tapping the Now Playing row restarts the song
- Severity: low. Steps: seek to 1:57, tap the row under "Now Playing".
- Expected: nothing, or play / pause. Actual: back to the start, 0:02 two seconds later.
- Source: `FloatingGlassPlayerBar.swift:828-830`; `DualDeckAudioEngine.swift:308`.
- Likely cause: the row calls `playQueueItem(at: currentIndex)`, which loads the song again.

### IPHONE-FULL-SCREEN-PLAYER-QUEUE-BUG-4: A fast flick does not scroll the queue
- Severity: high, if a finger does the same. Needs device check. Large phone.
- Steps: flick up on the rows, about 330 pt in 0.2 s.
- Expected: the list scrolls fast. Actual: it does not move. Every such flick in the full-screen Queue failed, up and
  down. 330 pt in 0.4 s, 244 pt in 0.2 s and slower drags scroll normally.
- Compared: the same flick scrolls the Home page a long way. It fails in the small Queue box too, which has the same
  rows, so the player's own drag to close is not needed for it.
- Screenshot: `large-06-fast-flick-no-scroll-frames.png`, frames of one flick.
- Source: `GesturePrimitives.swift:63-80`; `FloatingGlassPlayerBar.swift:901`.
- Likely cause, not proven: the row's `DragGesture(minimumDistance: 22)` or its `onDrag` takes a touch that moves far
  between two events before the scroll view does. The touches were synthetic, so check it with a finger.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`apple-liquid-glass`.
