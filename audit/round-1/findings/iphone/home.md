# iPhone, Home, Round 1

Device: iPhone 18 Pro simulator (iOS 27.3), 402 x 874 pt, signed out. Build `r1.app`.
Screenshots: `audit/round-1/screenshots/iphone/home/`. Source paths are under `Sources/KresUI/`.

**Result: FAIL** (lowest score 2).

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 3 | Base, card and text colours match; playing row is glass on content (004); banner radius 14 (015). |
| 2 | Layout | 3 | 24 pt gutter for titles and cards, song art at 32 pt (013); banner text column 164 pt (008). |
| 3 | Hierarchy | 4 | Page title, section titles, cards and rows read in order. |
| 4 | Typography | 3 | Text styles scale, but titles cut to one line (001, 007). |
| 5 | Consistency | 3 | Row and card left edges differ (013); card radius 14 against 10 elsewhere (015). |
| 6 | Feedback | 3 | Refresh and pull show a pill; Copy Title and Play Next show nothing (010). |
| 7 | States | 4 | Loading skeleton, refreshing, selected and playing seen. Error and empty not reachable. |
| 8 | Usability | 3 | Layout switch hit areas overlap (005); song columns do not snap (014). |
| 9 | Accessibility | 2 | Largest text loses titles (001); contrast 4.03:1 and 2.83:1 (002, 003). |
| 10 | Responsive | 3 | Banner and Refresh reflow at the largest text size; cards and rows only truncate (001). |
| 11 | Copy | 3 | Repeated "Sign in", "Copy Title" copies more, "Refreshing…" on first load (009, 011, 012). |
| 12 | Motion and performance | 4 | Pull pill and Explore tuck behave. Frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 3 | Glass on a content row (004); headings run under the status bar with a weak fade (006). |

## Controls used

| Control | Result |
|---|---|
| Refresh button | Reloads; "Refreshing…" pill (04, frames). |
| Pull to refresh | "Release to refresh", then "Refreshing…". |
| Banner Sign In | Sheet opens. Nothing typed. |
| Sign-in sheet Cancel | Closes. |
| Vertical scroll, more sections loading | Works; Explore tucks away. |
| Card shelf swipe | Scrolls freely. |
| Song shelf swipe | Scrolls freely, does not snap (014). |
| Playlist card tap | Opens playlist. |
| Card long press | Menu with "Open". |
| Card menu: Open | Opens playlist. |
| Song row tap | Plays. |
| Song row long press | Full song menu with preview. |
| Row More Options (⋯) | Full song menu. |
| Play Now | Plays. |
| Play Next | No visible change (010). |
| Add to Queue (empty player) | Starts playing (see Bugs). |
| Go to Artist | Artist page opens. |
| Go to Album | Album page opens. |
| Song Info… | Sheet opens. |
| Song Info: Done | Closes. |
| Copy Title | Pasteboard holds "title — artist"; no confirmation. |
| Back | Returns to Home. |
| List | Selected; rows of songs. |
| Grid View | Selected; one row of cards. |
| Menu button (open) | Capsule of icons opens. |
| Menu button (close) | Closes. |
| Explore | Explore opens. |
| Search | Search opens. |
| Pause (player bar, to stop sound) | Pauses. |

Modes: largest text size, Increase Contrast, Reduce Transparency and Reduce Motion (set together with `defaults write`, then removed), system light (app stays dark). Settings were put back.

Not executed:
- not tested: signed-in state (Like/Unlike, signed-in Home).
- "Try Again" for more music, the "No Content Loaded" state: no way to cut the network on this simulator.
- Mac hover controls (paging arrows, hover play): not on iPhone.
- Other player bar and pill controls, menu destinations, sign-in sheet contents: other screens.
- Other screen sizes: not tested, by the user's order.
- VoiceOver: not run. Frame rate: needs device check.

## Findings

### IPHONE-HOME-001: Titles are unreadable at the largest text size
- Severity: high. Category: accessibility, typography.
- Element: card titles and subtitles, song row titles. Mode: accessibility-extra-extra-extra-large.
- Steps: set the largest text size, open Home, scroll.
- Now: one line each in a 160 pt card. Two different cards both read "Christmas…". Rows read "All I Want for…".
- Should be: at accessibility sizes, at least 2 lines (3 for cards), or a wider card.
- Rule: typography.md, Supporting Dynamic Type ("Minimize truncation of text as font size increases").
- Screenshot: `13-ax5-cards.png`, `14-ax5-rows.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:454`, `:459`; `Shared/Components/TrackRowView.swift:287`, `:292`.
- Fix: line limit 2 when `dynamicTypeSize.isAccessibilitySize`, and grow `HomeCardSize.textHeight` and the row height to match.

### IPHONE-HOME-002: "Sign In" label contrast is below 4.5:1
- Severity: medium. Category: accessibility, colour. Element: banner Sign In. Mode: default.
- Now: white on `#E2445A`, about 13 pt semibold, 4.03:1.
- Should be: 4.5:1 or more. Black text on this fill is about 5.2:1.
- Rule: theme.md "Text on accent: white or black, whichever reads better"; Apple rule 7.
- Screenshot: `01-launch.png`.
- Source: `State/AppState.swift:90` (fixed `.white`), `Shared/Theme/ArtworkPalette.swift:18` (white kept down to 2.6:1).
- Fix: pick the higher-contrast of black and white for both paths, or darken the fill.

### IPHONE-HOME-003: Artist name on the playing row is hard to read
- Severity: medium. Category: accessibility, colour. Element: playing song row, second line. State: playing.
- Now: `#89898E` on `#583D32`, 2.83:1 (this cover's colour).
- Should be: 4.5:1 or more.
- Rule: Apple rule 7.
- Screenshot: `08-after-add-to-queue.png`.
- Source: `Shared/Components/TrackRowView.swift:291`.
- Fix: on the current row use white at about 75 % for the subtitle.

### IPHONE-HOME-004: The playing row is a glass panel in the content layer
- Severity: medium. Category: Liquid Glass. Element: current song row background.
- Now: `.rustGlassMaterial(.blob)` with gradient fill, gradient rim and shadow.
- Should be: solid fill (accent at about 20 %, or `elevatedSurface`), no glass.
- Rule: theme.md "Content is solid. Glass is for controls that float above it"; materials.md, Liquid Glass.
- Screenshot: `08-after-add-to-queue.png`.
- Source: `Shared/Components/TrackRowView.swift:401-441` (glass call at `:417`).
- Fix: use the existing Reduce Transparency branch (`:385-399`) for touch.

### IPHONE-HOME-005: List and Grid hit areas overlap
- Severity: medium. Category: target size. Element: layout switch beside the first song section.
- Steps: with Grid selected, tap List. Then tap the right part of the List segment (about x 343 pt).
- Now: two 44 pt areas with centres 30 pt apart, so 14 pt overlap. The tap on the drawn List segment selects Grid. The Grid area also passes the 24 pt gutter.
- Should be: two areas of 44 x 44 pt that do not overlap, each matching its drawn segment.
- Rule: theme.md "Finger area: 44 pt on touch"; segmented-controls.md.
- Screenshot: `16-reduce-transparency-motion.png`, `17-quickpicks-grid.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:267-269`, `:295`.
- Fix: draw each segment 44 pt wide on touch (or a standard segmented `Picker`).

### IPHONE-HOME-006: Headings run under the status bar and top buttons
- Severity: medium. Category: Liquid Glass, layout. Element: top edge while scrolled.
- Now: a section heading shows behind the clock and between the round buttons, only slightly dimmed.
- Should be: a scroll edge effect that hides text under the status bar.
- Rule: theme.md Apple rule 4; scroll-views.md, scroll edge effect.
- Screenshot: `11-further-down.png`.
- Source: `Shared/Components/GesturePrimitives.swift:210` (the page's `ScrollView`).
- Fix: `.scrollEdgeEffectStyle(.soft or .hard, for: .top)` or a safe-area bar the system can blur.

### IPHONE-HOME-007: Long section headings are cut at the default text size
- Severity: medium. Category: typography. Element: section headings.
- Now: "More like เมื่อถูกค้นพบ (Finally She F…". The song name, which is the point of the heading, is lost.
- Should be: up to 2 lines.
- Rule: typography.md ("Minimize truncation of text").
- Screenshot: `11-further-down.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:210` (and the fixed height at `:217-218`).
- Fix: `lineLimit(2)` and a minimum height instead of a fixed one.

### IPHONE-HOME-008: Sign-in banner text is squeezed beside the button
- Severity: medium. Category: layout. Element: sign-in banner. Size: default.
- Now: text column about 164 pt. Title breaks into 2 lines and body into 2; card about 193 pt tall.
- Should be: button below the text on iPhone, text across the full card (about 270 pt or more).
- Rule: layout.md (give essential information enough space).
- Screenshot: `01-launch.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:93` (`minimumText: 220`).
- Fix: raise `minimumText` so this width stacks.

### IPHONE-HOME-009: Banner copy repeats itself and uses jargon
- Severity: low. Category: copy.
- Now: "Sign in to YouTube Music" / "Sign in to sync your library and brand channels."
- Should be: "Sign in to YouTube Music" / "See your library, likes and playlists here."
- Rule: writing.md (be concise, avoid repetition).
- Screenshot: `01-launch.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:122`, `:125`.
- Fix: change the body text.

### IPHONE-HOME-010: Copy Title and Play Next give no visible confirmation
- Severity: medium. Category: feedback. Element: song menu actions.
- Now: the menu closes and the screen does not change. Copy Title has only a haptic.
- Should be: a short "Copied" or "Playing next" pill, as the refresh pill does.
- Rule: feedback.md.
- Screenshot: `07-after-copy-title.png`.
- Source: `Shared/Components/TrackRowView.swift:501-504`, `:464`.
- Fix: a brief non-blocking status pill.

### IPHONE-HOME-011: "Copy Title" copies the title and the artist
- Severity: low. Category: copy.
- Now: pasteboard "ยิ้มอันตราย — PORZAX".
- Should be: label "Copy Title and Artist" (or copy the title only).
- Rule: menus.md (labels say what the item does).
- Screenshot: `06-row-more-menu.png`.
- Source: `Shared/Components/TrackRowView.swift:501-502`.
- Fix: rename the item.

### IPHONE-HOME-012: First load says "Refreshing…"
- Severity: low. Category: copy. State: loading at launch.
- Now: pill "Refreshing…" over an empty skeleton.
- Should be: "Loading…", or no pill while the skeleton shows.
- Rule: loading.md.
- Screenshot: `19-launch-loading.png`.
- Source: `Shared/Components/GesturePrimitives.swift:245`.
- Fix: hide the pill when the page has no content yet.

### IPHONE-HOME-013: Song rows are inset 8 pt from the headings and cards
- Severity: low. Category: layout.
- Now: headings and cards start at 24 pt, song art at 32 pt. The layout switch ends at the gutter, the ⋯ glyph well inside it.
- Should be: song art at 24 pt.
- Rule: theme.md "Metrics: gutter 24".
- Screenshot: `01-launch.png`.
- Source: `Shared/Components/TrackRowView.swift:314`; `Shared/Screens/HomeAndExploreViews.swift:260`.
- Fix: shelf padding `pageGutter - 8`.

### IPHONE-HOME-014: Song columns stop anywhere
- Severity: low. Category: usability, motion.
- Now: after a swipe, the previous column's ⋯ buttons stay alone at the left edge and the next column starts at about 49 pt.
- Should be: columns snap to the 24 pt gutter.
- Rule: scroll-views.md (paging).
- Screenshot: `09-shelves-swiped-playing.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:248-262`.
- Fix: `.scrollTargetBehavior(.viewAligned)` for the column shelf.

### IPHONE-HOME-015: Banner corner radius is off the scale
- Severity: low. Category: corners.
- Now: 14 pt.
- Should be: 12 pt (`RushRadius.card`).
- Rule: theme.md "Proposed tokens".
- Screenshot: `01-launch.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:106`.
- Fix: use 12.

### IPHONE-HOME-016: Every song menu icon is accent-coloured
- Severity: low. Category: colour. Element: song menu.
- Now: 7 accent symbols.
- Should be: white symbols.
- Rule: theme.md Apple rule 3 ("not symbols or many controls").
- Screenshot: `06-row-more-menu.png`.
- Source: `Shared/Components/TrackRowView.swift:454-501` (inherits the app tint).
- Fix: `.tint(.white)` on the menu content; check on device that the system menu honours it.

### IPHONE-HOME-017: Menu button is named "Expand Sidebar" on iPhone
- Severity: low. Category: copy, accessibility. Element: round three-line button (seen from Home).
- Now: "Expand Sidebar" / "Collapse Sidebar". There is no sidebar on iPhone.
- Should be: "Open Menu" / "Close Menu" on touch.
- Rule: accessibility.md (describe what the control does).
- Screenshot: `01-launch.png`.
- Source: `Shared/Components/FoldingMenu.swift:63`.
- Fix: touch-specific labels.

### IPHONE-HOME-018: Tucked-away Explore is still in the accessibility tree
- Severity: low. Category: accessibility. State: scrolled down.
- Now: Explore is invisible, but the tree lists a 22 x 23 pt "Explore" button under Search.
- Should be: not listed. VoiceOver effect: needs device check.
- Rule: accessibility.md (VoiceOver).
- Screenshot: `10-scrolled.png`.
- Source: `Shared/RootSplitView.swift:409`.
- Fix: remove the button from the hierarchy when tucked, or apply `accessibilityHidden` outermost.

### IPHONE-HOME-019: Layout switch names do not match the layout
- Severity: low. Category: copy. Element: layout switch.
- Now: default symbol names "List" and "Grid View"; "Grid View" shows one sideways row of cards.
- Should be: explicit labels "List" and "Cards".
- Rule: writing.md (consistent, accurate labels).
- Screenshot: `17-quickpicks-grid.png`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:276-298`.
- Fix: add `accessibilityLabel`.

## Bugs

### B1: "Add to Queue" starts playback when nothing is playing
- Severity: low (may be intended).
- Steps: launch, open a song's ⋯ on Home, tap Add to Queue.
- Expected: the song is queued, no sound.
- Actual: it starts playing at once.
- Source: `Sources/RushCore/Playback/DualDeckAudioEngine.swift:439-442`.
- Likely cause: an empty queue calls `play(track:)` (`playNext` does the same at `:415-417`).

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
