# Artist, iPhone 18 Pro, Round 1

Build `r1.app`, simulator iOS 27.3, signed out. Screen is 402 × 874 pt. Artists opened: JOEY PHUWASIT and PORZAX
(from a song's "Go to Artist"), Sabrina Carpenter and Ed Sheeran (from Search > Artists).
Screenshots are in `audit/round-1/screenshots/iphone/artist/`.

## Result: FAIL

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | White on the accent although black reads better (004); menu symbols tinted (012); radius 16 (002) |
| Layout | 3 | Small player covers album names at the end of the page (003); header card is 295 pt tall, half empty (002) |
| Hierarchy | 3 | A boxed header pushes Top Songs down; with About, only one song shows on first view (002) |
| Type | 3 | Titles and names cut to one line at the largest size (001) |
| Consistency | 3 | Artist header is a card, the Album header is not (002) |
| Feedback | 3 | Two loading indicators at once (006); nothing after Add to Queue or Play Next (007) |
| Accessibility | 2 | 2.85:1 on the playing row (005); cut text at AX XXXL (001); hidden button stays readable (011) |
| Motion | 3 | About expands with no animation (008); card press scale works |
| Apple design | 3 | No visible way to know About expands (008); album cards have no context menu (013) |

## Findings

### IPHONE-ARTIST-001 · High · Type, accessibility · Song rows and album cards at AX XXXL
- **Steps:** Text size `accessibility-extra-extra-extra-large`, open an artist, scroll.
- **Now:** Song title and artist are one line each ("Please Pleas…", "Sabrina Carpe…"). Album title and subtitle are
  one line in a 160 pt card ("Singular A…", "Album • Sa…"). Artwork stays 48 pt.
- **Should be:** At accessibility sizes, 2 lines or more for titles and names. Wider column and card, or a vertical list.
- **Rule:** `typography.md` › Supporting Dynamic Type; iOS guideline 3.2 (no truncation of essential text).
- **Screenshot:** `14-ax3xl-songs.png`, `15-ax3xl-albums.png`
- **Source:** `Shared/Components/TrackRowView.swift:283-293`, `Shared/Screens/LibraryAndPlaylistView.swift:797,804`
- **Fix:** `lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)`, and let the card side and column follow the size.

### IPHONE-ARTIST-002 · Medium · Consistency, layout · Header card
- **Now:** The header is an elevated card (x 24–378 pt, about 295 pt tall, radius 16, padding 22) with a 112 pt avatar
  stacked over the text. The right half is empty. The Album page opened from this screen has its header directly on
  the page, artwork beside text, no card.
- **Should be:** Same header pattern as Album: no card, on the page with the 24 pt gutter. If a card stays, radius 12
  (`RushRadius.card`), and the avatar centred or beside the name.
- **Rule:** `theme.md` "Card, row, panel" and "Proposed tokens"; `layout.md` › Best practices.
- **Screenshot:** `04-top-loaded.png`, `10-about-collapsed.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:665-727`
- **Fix:** Remove `.rushElevatedCard(cornerRadius: 16)` and the inner padding.

### IPHONE-ARTIST-003 · Medium · Layout · Small player over album titles
- **Steps:** Scroll to the end of an artist page.
- **Now:** The vertical player (52 × 262 pt, x 12–64, y about 602–864) lies over the first album card's title and
  subtitle (y about 652–697). The page is at its end, so the text cannot be scrolled clear. At AX XXXL it also covers
  the start of "Albums & Singles" and song artwork while scrolling.
- **Should be:** Bottom content inset that ends the last shelf above the pill (about 270 pt), or an inset on the side.
  The pill itself is the user's design and is not the finding.
- **Rule:** `layout.md` › Best practices (controls must not hide content).
- **Screenshot:** `08-bottom-pill-over-titles.png`, `14-ax3xl-songs.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:819` (`.padding(.bottom, 36)`), `Shared/Player/PlayerPill.swift:18`
- **Fix:** Reserve the pill's height at the end of pages while the player is small. Shared by other pages.

### IPHONE-ARTIST-004 · Low · Theme, accessibility · Play button label
- **Now:** White on the accent fill: 4.06:1 on `#E1445A` (default), 3.96:1 on `#D05C48` (cover accent). Label is
  semibold, under 17 pt.
- **Should be:** `black.opacity(0.86)` when it reads better; on the default accent it does. 4.5:1 or more.
- **Rule:** `theme.md` "Text on accent: white or black, whichever reads better"; rule 7.
- **Screenshot:** `04-top-loaded.png`, `05-playing.png`
- **Source:** `Shared/Theme/ArtworkPalette.swift:16-20` (keeps white whenever white reaches 2.6:1)
- **Fix:** Compare both ratios and take the higher one.

### IPHONE-ARTIST-005 · Medium · Accessibility · Playing row subtitle
- **Steps:** Play a song on the artist page.
- **Now:** `#8E8E93` on the tinted row `#663C35` is 2.85:1.
- **Should be:** White at about 75 % on a selected row, 4.5:1 or more.
- **Rule:** `theme.md` rule 7; `accessibility.md` › Vision.
- **Screenshot:** `05-playing.png`
- **Source:** `Shared/Components/TrackRowView.swift:289-291`
- **Fix:** Lighter `foregroundStyle` when `isCurrent`.

### IPHONE-ARTIST-006 · Medium · Feedback · First load
- **Steps:** Open an artist that is not loaded yet.
- **Now:** A "Refreshing…" glass pill with a spinner at the top and a "Loading…" spinner in the middle, together.
- **Should be:** One indicator. "Refreshing…" only when content is already there.
- **Rule:** `loading.md` › Best practices; `progress-indicators.md`.
- **Screenshot:** `19-loading-two-spinners.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:653-658`
- **Fix:** `isRefreshing: isLoading && data != nil`.

### IPHONE-ARTIST-007 · Medium · Feedback · Add to Queue, Play Next
- **Steps:** Row "⋯" > Add to Queue, or Play Next.
- **Now:** The menu closes and nothing visible changes.
- **Should be:** A short confirmation (banner or symbol effect) and a success haptic. Haptics: `needs device check`.
- **Rule:** `feedback.md` › Best practices.
- **Screenshot:** none; the screen after the action is the same as before it.
- **Source:** `Shared/Components/TrackRowView.swift` (`TrackContextMenu`, about lines 455-470)
- **Fix:** One shared confirmation for queue actions.

### IPHONE-ARTIST-008 · Medium · Apple design, motion · About
- **Now:** Cut at 4 lines. The only cue is "…", and there is no "More" control. A tap expands it in one frame with no
  animation.
- **Should be:** A visible "More" / "Less" button (44 pt), expansion with `RushMotion.ui`, none with Reduce Motion.
- **Rule:** `disclosure-controls.md` › Best practices; `theme.md` "Motion".
- **Screenshot:** `10-about-collapsed.png`, `11-about-expanded.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:729-744`
- **Fix:** Add the button and `withAnimation`.

### IPHONE-ARTIST-009 · Low · Wording · Subtitle
- **Now:** "Artist" eyebrow, then "Artist • 220M monthly audience".
- **Should be:** "220M monthly audience".
- **Rule:** `writing.md` › Best practices (no repeated words). The code comment at line 686 intends this.
- **Screenshot:** `10-about-collapsed.png`
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:684-691`
- **Fix:** Drop a leading "Artist • " from the subtitle.

### IPHONE-ARTIST-010 · Low · Visual state · Avatar placeholder
- **Now:** While the picture loads, or when there is none yet, the round avatar shows a music note.
- **Should be:** `music.mic` (as this page's empty state uses) or `person.fill`.
- **Rule:** `images.md`, `sf-symbols.md`; consistency with line 823.
- **Screenshot:** `01-top.png`, `20-avatar-placeholder.png`
- **Source:** `Shared/Components/ArtworkImage.swift:66`, `Shared/Screens/LibraryAndPlaylistView.swift:669`
- **Fix:** Let `ArtworkImage` take a placeholder symbol.

### IPHONE-ARTIST-011 · Low · Accessibility · Hidden and unlabeled elements
- **Now:** (a) After scrolling, the Explore button is not drawn but stays in the accessibility tree, 22 × 23 pt, on top
  of Search. (b) The avatar is an unlabeled "Image"; for a wide photo its frame is 200 × 112 pt (x 2–202), much wider
  than the 112 pt circle.
- **Should be:** (a) `accessibilityHidden(true)` while hidden. (b) Hidden as decoration, or labeled with the artist name
  and clipped to the circle.
- **Rule:** `accessibility.md` › Vision; `voiceover.md` › Descriptions. VoiceOver itself not run.
- **Screenshot:** `02-scrolled.png`
- **Source:** `Shared/RootSplitView.swift` (top buttons, about line 395), `Shared/Screens/LibraryAndPlaylistView.swift:669-672`
- **Fix:** As above.

### IPHONE-ARTIST-012 · Low · Theme · Song menu symbols
- **Now:** All seven menu symbols are tinted with the accent.
- **Should be:** White (primary), as the labels.
- **Rule:** `theme.md` rule 3 (colour one or two primary actions, not symbols).
- **Screenshot:** `06-row-menu.png`, `07-longpress.png`
- **Source:** `Shared/Components/TrackRowView.swift` (`TrackContextMenu`)
- **Fix:** `.tint(.white)` on the menu content.

### IPHONE-ARTIST-013 · Low · Apple design, consistency · Album cards, long press
- **Now:** A long press on an album card opens the album. There is no context menu; Home cards have one.
- **Should be:** A context menu with at least "Open".
- **Rule:** `context-menus.md` › Best practices (support them consistently).
- **Screenshot:** `21-albums-other-artist.png` (the card pressed: "Live at the Bedford")
- **Source:** `Shared/Screens/LibraryAndPlaylistView.swift:784-813`
- **Fix:** Reuse the Home card's `.contextMenu`.

### IPHONE-ARTIST-014 · Low · Visual state · Long-press preview
- **Now:** The lifted row has no platter: no fill or rounded edge around the preview.
- **Should be:** `elevatedSurface`, radius 10 continuous.
- **Rule:** `context-menus.md` › iOS, iPadOS.
- **Screenshot:** `07-longpress.png`
- **Source:** `Shared/Components/TrackRowView.swift:333`
- **Fix:** `.contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 10, style: .continuous))` and a fill.

### IPHONE-ARTIST-015 · Low · Layout · Top Songs, second page
- **Steps:** Swipe Top Songs to the next column.
- **Now:** Only the "⋯" glyphs of the previous column stay at the left edge, as four stray dots at x about 3 pt.
- **Should be:** Columns snap so nothing of the previous one shows, or enough shows to read as a row.
- **Rule:** `collections.md` / `scroll-views.md` › Best practices.
- **Screenshot:** `03-shelves-page2.png`
- **Source:** `Shared/Screens/HomeAndExploreViews.swift:400-404` (`songColumnWidth`)
- **Fix:** View-aligned paging with the gutter as content margin.

## Bugs

| Severity | Steps | Expected | Actual | Where | Likely cause |
|---|---|---|---|---|---|
| High | Ed Sheeran > Albums & Singles, swipe along | Only this artist's releases | Includes "Raise 'em up" by Alonestar & Herbert skillz and "Story so Far (EP)" by Alonestar (`21-albums-other-artist.png`) | `State/AppState.swift:989` | Shelf is a text search for the artist's name, not the artist's own releases |
| Medium | Scroll to Albums, open an album, tap Back (seen on JOEY PHUWASIT) | Same scroll position | Page is back at the top | `Shared/Screens/LibraryAndPlaylistView.swift:653` | Page is rebuilt and the offset is not kept (not proven) |
| Low | Scroll the Albums shelf, then drag right starting about 56 pt from the left edge | Shelf scrolls | Goes back to the previous page (seen once, Ed Sheeran to Search) | `State/AppFeature.swift:108`, `Shared/RootSplitView.swift:52` | The back swipe zone is 60 pt wide and overlaps the first card |
| Low | Artist page > row "⋯" > Go to Artist (same artist) | Item not offered | Offered, and does nothing visible | `Shared/Components/TrackRowView.swift:470-475` | Menu does not know which page it is on |

## Controls used

| Control | Result |
|---|---|
| Play | Plays the first top song, row highlights |
| Shuffle | Plays a random top song |
| Song row tap | Plays it |
| Row "⋯" menu | Opens, 7 items |
| Row long press | Opens the same menu with a preview |
| Play Now | Plays |
| Play Next, Add to Queue | Menu closes, no visible feedback (007); queue content not checked |
| Go to Artist (from Home) | Opens the artist |
| Go to Artist (same artist) | No change |
| Go to Album | Opens Album |
| Song Info… > Done | Sheet opens and closes (sheet itself not audited) |
| Copy Title | Menu closes; clipboard not checked |
| About tap | Expands (collapse not tried) |
| Top Songs swipe | Second column |
| Albums & Singles swipe | Scrolls |
| Album card tap | Opens Album |
| Album card long press | Opens Album, no menu (013) |
| Card press and hold | Card scales down |
| Back | Returns to the previous page |
| Back swipe on the shelf | See Bugs |
| Pull to refresh | "Release to refresh" shown, page settles back; new data not checked |
| Explore, Search | Open their pages |
| Sidebar button | Opens and closes the capsule; Home used from it |
| Small player Pause | Pauses |

## Settings and states

- Largest text size: run (001). Set back to `large`.
- Increase Contrast: run; `#8E8E93` on the page stays 6.03:1, no failure found. Set back to disabled.
- Reduce Transparency, Reduce Motion: set with `defaults write` and relaunch, then removed. The page content looked the
  same; whether the simulator applied them to the app is not confirmed, so **not verified**.
- System appearance was already light; the app stayed dark (not a finding).
- Contrast measured: About 5.58:1, header subtitle 5.54:1, "Artist" eyebrow 5.47:1 (pass).
- Frame rate: `needs device check`.

## Not tested

- Signed-in state.
- Other screen sizes and iPad.
- "Artist Unavailable" and offline: no way to cut the simulator's network alone.
- Artist with no songs or no albums; a very long artist name.
- VoiceOver running, haptics.
- Pressed state of song rows and buttons (only the album card was captured).
- Small player's Repeat, Queue, Lyrics, Volume, cover and the full player bar: belong to the player audit.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
