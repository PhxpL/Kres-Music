# iPhone, Album, Round 1

**Result: FAIL.** Lowest score 2 (accessibility, responsive).

Build: `r1.app`. Small: KresAudit small2, 375 x 667 pt, 2x. Large: KresAudit large2, 440 x 956 pt, 3x.
Signed out. Albums: My Beautiful Dark Twisted Fantasy (13 songs), my beautiful dark twisted fantasy (EP, 6 songs),
Tidal (10 songs). Screenshots: `audit/round-1/screenshots/iphone/album/`.
Source, unless named otherwise: `L` = `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift`,
`R` = `Sources/KresUI/Shared/Components/TrackRowView.swift`,
`G` = `Sources/KresUI/Shared/Components/GesturePrimitives.swift`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 4 | Page `#0B0B0D`, grey text `#8E8E93`, gutter 24 pt, cover corner 12, row corner 10 as in the theme |
| Layout | 3 | Playing row moves its title 30 pt to the right; last rows end under the player pill |
| Hierarchy | 4 | Cover, title and one filled Play button read first on both sizes |
| Typography | 3 | Good at the default size; album title and year are cut at the largest |
| Consistency | 3 | Sort circle is 32 pt beside 36 pt circles; sort menu indents only the ticked item |
| Feedback | 3 | Refresh shows two indicators at once; swipe label is covered by the row |
| States | 3 | Refresh empties the page; playing row is not told to VoiceOver |
| Usability | 3 | On the small phone the keyboard hides the filter results |
| Accessibility | 2 | Playing row text 2.34:1; numbers broken over two lines; Increase Contrast leaves the text as it is |
| Responsive | 2 | At the largest text size the page is wider than the small screen |
| Copy | 3 | "Album" stands over "EP"; "Default" does not name an order |
| Motion and performance | 4 | Springs come from `RushMotion`, but the row snap-back is hand-written. Frame rate: needs device check |
| Liquid Glass and Apple design | 3 | The playing row is glass in the content layer |

## Controls used

| Control | Result |
|---|---|
| Back button | Works; the list returns to the top (see bug 5) |
| Swipe from the left edge | Works, goes back |
| Play | Works. One tap, right after the volume was changed, did nothing; not reproduced |
| Shuffle | Works, started another song |
| Filter button, and the same button as Close | Works, opens and closes the field |
| Filter field: match, no match, very long, special characters, Thai | Works; text is cut with an ellipsis, no crash |
| Clear Search | Works |
| Sort Tracks: Title, Duration, Default | Work |
| Sort Tracks: Artist | No visible change, every song has the same artist |
| Add all to Queue | Turns into a tick. The queue itself was not opened to count the songs |
| Tap on a row | Plays that song |
| More Options on a row | Opens the menu |
| Long press on a row | Opens the same menu with a preview (see IPHONE-ALBUM-010) |
| Menu: Go to Album | Opens the same album again (see bug 3) |
| Menu: Go to Artist | Opens the artist |
| Menu: Song Info…, then Done | Opens and closes the sheet |
| Swipe right, Play Next | Ran; the result in the queue was not checked |
| Swipe left, Like | Opens the sign-in sheet when signed out; closed with Cancel, nothing typed |
| Pull to refresh | Works, but empties the page (see IPHONE-ALBUM-006) |
| Pause in the player bar | Works |

Not executed: Play Now, Play Next, Add to Queue and Copy Title in the row menu (their entries were only read);
the menu, Explore and Search round buttons from this page and the rest of the player bar (they belong to other screens).

## Findings

### IPHONE-ALBUM-001, High, accessibility: grey text on the playing row
- Element: artist, length and "E" on the row of the current song. Both sizes, default text, a song playing.
- Steps: open an album, tap a song.
- Now: `#8E8E93` on `#75483E` = **2.34:1** (large, Tidal); on `#68202B` = **3.52:1** (small). The "E" is 2.70:1.
- Should be: at least 4.5:1. White at 80 % on the current row.
- Rule: theme.md:47; Apple Accessibility, Vision.
- Screenshot: `large-03-playing.png`, `small-07-playing-row.png`. Source: R:107, R:128, R:135.
- Fix: use a lighter text colour when `isCurrent`, for artist, length and badge.

### IPHONE-ALBUM-002, High, accessibility: track numbers break over two lines
- Element: number column. Small phone, largest text size, songs 10 and up.
- Steps: set the largest text size, open the 13-song album, scroll to the end.
- Now: column fixed at 26 pt, so "10" is drawn as "1" above "0".
- Should be: one line at every text size.
- Rule: Apple Typography, Supporting Dynamic Type.
- Screenshot: `small-25-largest-text-two-digits.png`. Source: R:66-70.
- Fix: `lineLimit(1)` and a width from `@ScaledMetric`, or the number above the title at accessibility sizes.

### IPHONE-ALBUM-003, High, responsive: album header at the largest text size
- Element: header and page width. Small phone, largest text size.
- Now: the title is cut to "My Beautiful…" and the year is lost. "13 songs" and "1 hr 8 min" each wrap beside a lone
  dot. Rows are 356.5 pt wide and end at 368.5 pt, against 351 pt and 363 pt by default: the page is 5.5 pt too wide.
  The word "Play" is gone from the button.
- Should be: full title, no overflow, right margin 12 pt for rows and 24 pt for the header.
- Rule: Apple Typography, Supporting Dynamic Type ("consider using a stacked layout"); theme.md:17.
- Screenshot: `small-24-largest-text-kanye.png`, `small-22-largest-text.png`. Source: L:299-310, L:478, L:484, L:523-524.
- Fix: at accessibility sizes put the cover above the text, drop the title's line limit, and let the buttons wrap.

### IPHONE-ALBUM-004, Medium, consistency: the sort button has its own size
- Element: Sort Tracks. Both sizes.
- Now: 32 pt circle beside 36 pt circles. At the largest text size it is still 32 pt beside 65 pt, with a 12.5 pt symbol.
  The accessibility frame is 32 x 32 pt; its neighbours are 44 x 44 pt.
- Should be: 36 pt, growing like the others, 44 pt finger area.
- Rule: theme.md:21-22; Apple Typography, Supporting Dynamic Type.
- Screenshot: `small-02-loaded.png`, `small-22-largest-text.png`. Source: L:578-588.
- Fix: give the menu label the metrics of `.rushIcon` in place of the fixed 32 pt frame.

### IPHONE-ALBUM-005, Medium, usability: the keyboard hides the filter results
- Element: filter field. Small phone, default text.
- Steps: tap the filter button, type "light".
- Now: the field sits 317 pt from the top and the keyboard begins at 407 pt. Only the first title is visible.
- Should be: the field moves up under the round buttons, so that at least two rows show.
- Rule: Apple Search fields, Search as an inline field ("consider pinning it to the top toolbar").
- Screenshot: `small-04-filter-no-results-keyboard.png` (same position, no results). Source: L:332-361.
- Fix: scroll the field to the top when it gets the focus.

### IPHONE-ALBUM-006, Medium, states: refresh empties the page
- Element: pull to refresh. Small phone, a loaded album.
- Now: cover, title and songs vanish. A spinner with "Loading…" stands in the middle while the pill above still fades
  out "Pull to refresh": two indicators at once.
- Should be: the songs stay and only the pill shows progress.
- Rule: Apple Loading, Best practices ("Show something as soon as possible").
- Screenshot: `small-13-pull-release.png`, `small-14-refresh-blank.png`.
  Source: `Sources/KresUI/State/AppState.swift:943`, :1146; L:285, L:288.
- Fix: keep `activePlaylistDetail` when the same album is loaded again.

### IPHONE-ALBUM-007, Medium, feedback: the swipe label lies under the row
- Element: Play Next while swiping right. Small phone, finger moved 115 pt.
- Now: the pill is about 104 pt wide but the row has moved about 37 pt, so number and title are drawn over "Play Next".
- Should be: label and row never overlap.
- Rule: Apple Gestures, Best practices ("Handle gestures as responsively as possible").
- Screenshot: `small-15-swipe-play-next.png`. Source: G:40, G:92-111, G:122.
- Fix: show only the icon, or let the row move at least the pill's width plus 8 pt.

### IPHONE-ALBUM-008, Medium, accessibility: the playing row is not announced
- Element: row of the current song. Checked in the accessibility tree; VoiceOver itself was not run.
- Now: "11, Blame Game (feat. John Legend), Explicit, Kanye West, · 7:50", the same as when it is not playing; no
  Selected trait and an empty value. The album title has no Header trait, and Sort Tracks does not give the chosen order.
- Should be: value "Now Playing" or the Selected trait; Header on the title; the order as the value of Sort Tracks.
- Rule: Apple VoiceOver, Descriptions and Navigation.
- Screenshot: `small-07-playing-row.png`. Source: R:217, L:475, L:589.
- Fix: `accessibilityAddTraits` and `accessibilityValue` in those three places.

### IPHONE-ALBUM-009, Medium, accessibility: accent symbols on glass and dark red
- Element: menu icons, sort tick, sort button when active, "Album" label. Small phone, red cover, a song playing.
- Now: accent `#EB1331`. Menu icons 1.77:1 to 2.70:1, tick 2.24:1, active sort symbol 2.96:1; the word "Album" 4.01:1.
- Should be: symbols at least 3:1, the word at least 4.5:1.
- Rule: theme.md:39 (rule 3, colour the background and not symbols), theme.md:47.
- Screenshot: `small-11-track-menu.png`, `small-08-sort-menu.png`, `small-09-sorted-title.png`.
  Source: R:454-504, L:571, L:580, L:473.
- Fix: white menu symbols, an accent fill for the active sort button, and a lightened accent for text.

### IPHONE-ALBUM-010, Medium, theme match: the long-press preview is see-through
- Element: lifted row. Small phone, song 10.
- Now: the preview has only the 3 % stripe, so "Kanye West · 9:08" of the row above shows through "Hell Of A Life".
- Should be: solid `#161619` with corner 10.
- Rule: theme.md:24 (content is solid), theme.md:10.
- Screenshot: `small-18-long-press.png`. Source: R:204-225.
- Fix: a `contextMenu` preview, or a `contextMenuPreview` shape, with a solid background.

### IPHONE-ALBUM-011, Medium, accessibility: Increase Contrast changes nothing in the page
- Element: page text and action buttons. Small phone, Increase Contrast, Reduce Transparency and Reduce Motion on together.
- Now: grey text stays `#8E8E93`; page buttons and row lines look the same. The round buttons and the player bar do
  get a stronger edge. The playing row's artist line is 4.54:1, its "E" 3.48:1.
- Should be: lighter grey text and stronger edges on the page buttons.
- Rule: theme.md:49; Apple Accessibility, Vision.
- Screenshot: `small-26-contrast-transparency-motion.png`. Source: `Sources/KresUI/Shared/Theme/RushTheme.swift:22`, :30.
- Fix: a higher-contrast value for `secondaryText` and `hairline`.

### IPHONE-ALBUM-012, Low, layout: the playing row moves its title
- Element: title of the current song. Both sizes.
- Now: a speaker of 18 pt plus 12 pt spacing is put between number and title, so the text jumps from 62 to 92 pt and
  loses room: "Blame Game (feat. John L…" becomes "Blame Game (feat. Jo…".
- Should be: the title stays at 62 pt.
- Rule: Apple Lists and tables, Content (avoid clipped text).
- Screenshot: `small-07-playing-row.png`, `large-03-playing.png`. Source: R:65-71, R:90-95.
- Fix: draw the speaker in the place of the number.

### IPHONE-ALBUM-013, Low, Liquid Glass: glass on a content row
- Element: background of the current row. Both sizes.
- Now: `rustGlassMaterial(.blob)` with a tint, two gradients and a shadow.
- Should be: a solid tinted fill with a hairline, as Reduce Transparency already draws it.
- Rule: theme.md:24, theme.md:37; Apple Materials, Liquid Glass ("Don't use Liquid Glass in the content layer").
- Screenshot: `large-03-playing.png`. Source: R:401-438.
- Fix: use the branch at R:385-399 always.

### IPHONE-ALBUM-014, Low, consistency and copy: sort menu
- Element: Sort Tracks menu. Small phone.
- Now: only the ticked item has an icon, so "Default" starts 36 pt further right than the others. "Default" does not
  say which order it is, and "Artist" changes nothing on an album by one artist.
- Should be: one text edge; "Album Order"; no "Artist" when all songs share one.
- Rule: Apple Menus, Icons ("Apply a uniform visual treatment") and Labels.
- Screenshot: `small-08-sort-menu.png`. Source: L:263-266, L:564-576.
- Fix: a `Picker` inside the menu, which draws the tick itself.

### IPHONE-ALBUM-015, Low, copy: "Album" above an EP
- Element: word above the title. Small phone, the EP by Twinzo.
- Now: "Album", then "Twinzo • EP • 2025".
- Should be: "EP", then "Twinzo • 2025".
- Rule: Apple Writing, Best practices ("Build language patterns").
- Screenshot: `small-21-ep.png`. Source: L:450-455, L:471.
- Fix: take the word from the subtitle when it names the type.

### IPHONE-ALBUM-016, Low, layout: the end of the list stops under the player pill
- Element: last rows, scrolled to the end. Small phone.
- Now: the pill covers 12 to 64 pt from the left. Number 13 is hidden and number 12 half hidden, with about 170 pt of
  empty page below the last row. The pill itself is the user's design and is not the finding.
- Should be: the last row can be scrolled clear of the pill, whose top is at 397 pt.
- Rule: Apple Layout, Guides and safe areas.
- Screenshot: `small-17-end.png`. Source: L:383, `Sources/KresUI/Shared/RootSplitView.swift:102`.
- Fix: more space at the bottom while the pill shows.

### IPHONE-ALBUM-017, Low, accessibility: small parts of the row do not grow
- Element: "E" badge, More Options dots, speaker. Both sizes, largest text size.
- Now: the badge stays 16 x 16 pt and its letter fills it to the edge; dots stay 15 pt and the speaker 12 pt.
- Should be: they grow with the text.
- Rule: Apple Typography, Supporting Dynamic Type ("Increase the size of meaningful interface icons").
- Screenshot: `small-23-largest-text-scrolled.png`, `large-04-largest-text.png`. Source: R:92, R:105-109, R:352.
- Fix: `@ScaledMetric` for the badge, text styles for the symbols.

## Bugs

1. **Medium: Play works on a filter with no results.** Steps: filter "zzqx", tap Play. Expected: Play is disabled.
   Actual: the whole album starts with Dark Fantasy. `L:510`. Cause: `activeTracks` falls back to all songs when the
   filtered list is empty. Shuffle reads the same list (code only, not tried). `small-19-play-with-no-results.png`.
2. **Medium: album numbers change with filter and sort.** Steps: filter "light", or sort by Title. Expected: All Of The
   Lights (Interlude) stays 4. Actual: it becomes 1 with the filter and 2 by title. `L:369-373`, `R:66`. Cause: the
   number is the position in the shown list, though R:39 calls it the song's place on the album.
   `small-03-filter-renumbered.png`, `small-09-sorted-title.png`.
3. **Low: Go to Album on an album page opens the same album.** Steps: More Options, Go to Album, then Back. Expected:
   the entry is not there. Actual: Back shows the same album once more. `R:476-488`, `AppState.swift:871`. Cause: the
   entry is always shown, and the opened summary differs from the one in the history.
4. **Medium: POWER is 4:53 in the list and 1:42 in the player.** Steps: play song 3. Seen twice. Expected: the same
   length. Actual: 1:42 in the player bar. `Sources/RushCore/Playback/DualDeckAudioEngine.swift:1332-1335`. Likely
   cause, not proven: the stream that was loaded is shorter than the song, and the player takes its length.
   `small-20-power.png`.
5. **Low: Back loses the place in the list.** Steps: scroll to the end, Go to Artist, Back. Expected: the end of the
   list. Actual: the top. Likely cause, not proven: the page is built anew and no scroll position is kept.
6. **Medium, from the code only, not reproduced: a failed album asks for a sign-in.** Signed out, an album that does
   not load would show "Sign In for Your Library" and not an error. `L:395-409`. Cause: the text depends on
   `isSignedIn` alone. The network of the simulator is the Mac's, so it was not cut.

## Not tested

- Signed-in state: Like and Unlike, the heart in a row.
- Error state and an album without songs.
- First loading with an empty page: too short to catch. Seen: the page without its cover (`large-02-cover-loading.png`)
  and the refresh.
- Pressed and disabled looks of the buttons: no screenshot caught them.
- Increase Contrast, Reduce Transparency and Reduce Motion one by one: they were on together, small phone only.
  With Reduce Motion only still pictures were taken, no movement was judged.
- VoiceOver itself: only the accessibility tree was read.
- Sort, menus, swipes and refresh on the large phone: done on the small one only.
- Frame rate: needs device check.

System light mode was on for all default screenshots; the app stays dark, as intended.
All settings were put back and both simulators are shut down.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines, apple-liquid-glass
