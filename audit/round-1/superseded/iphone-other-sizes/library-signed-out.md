# iPhone, Library (signed out), Round 1

Result: **NOT PASSED** (lowest score 3). Build: `r1.app`. Small = KresAudit small2 (375 x 667 pt), large = KresAudit large2 (440 x 956 pt).
Screenshots are in `audit/round-1/screenshots/iphone/library-signed-out/`. Frames are in points. Short source names: `LPV` = `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift`, `AIS` = `Sources/KresUI/Shared/Screens/AlbumImportSheet.swift`.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | Page `#0B0B0D` and sign-in card `#161619` match; the two shortcut cards are glass `#2A2A2D` (001) |
| Layout | 3 | Import sheet footer stops 21 pt (small) and 86 pt (large) before the content edge (005) |
| Hierarchy | 3 | On the small phone the one main action is half under the player (002) |
| Typography | 4 | Text styles scale to the largest size; wrapped lines are left-aligned in a centred card (003) |
| Consistency | 3 | The same sign-in message has three designs (007) |
| Feedback | 4 | Pressed card lightens; import shows "Finding songs… 9 of 17" with a bar |
| States | 4 | Empty, invalid, loading, error and result states all seen in the import sheet |
| Usability | 3 | URL field capitalises and corrects links (006) |
| Accessibility | 3 | Title has no heading trait (004); button label 4.03:1 (008) |
| Responsive | 3 | Large phone fits; small phone hides the button (002); sign-in line is cut at large text (009) |
| Copy | 3 | "Sign in" is said three times in one card, with the term "brand channels" (007) |
| Motion and performance | 4 | Springs come from `RushMotion`; frame rate: needs device check |
| Liquid Glass and Apple design | 3 | Glass on content cards (001) |

## Controls used

| Control | Result |
|---|---|
| Menu button | Opens and folds the icon capsule |
| Library icon in the menu | Opens this screen, menu folds |
| Import button (36 pt drawn, 44 pt target) | Opens the import sheet |
| Link field: empty | Find Songs is disabled |
| Link field: invalid, long, special characters | Red message, Find Songs stays disabled |
| Link field: Thai text (added after the long text) | Marks above letters are not cut, red message |
| Link field: valid Apple Music album | 17 of 17 songs found |
| Link field: well-formed link to nothing | "Apple Music has nothing public at that link." |
| Find Songs, and Return in the field | Both start the search |
| Sign In in the import sheet | Opens the sign-in sheet on top; Cancel returns with the link kept |
| Cancel in the import sheet | Closes it |
| Sign In with Google | Opens the sign-in sheet |
| Google Sign-In / Paste Cookie | Paste Cookie tab opens; nothing typed |
| Cancel in the sign-in sheet | Closes it |
| Liked Music card | Opens Liked Music, with no way back (Bug 2) |
| Up Next card | Opens the queue panel |
| Queue panel Close | Large: closes. Small: opens Search instead (Bug 1) |
| Queue panel Lyrics tab (large) | Switches to "No lyrics available" |
| Swipe from the left edge on Liked Music | Opens the menu |
| Page scroll | Explore tucks away, player folds to the pill |
| Pull down | "Pull to refresh" pill appears; the refresh after release was not seen |

Not executed, and why:
- Create Playlist: disabled without an account. Not tested: signed-in state (sort picker, playlist grid, liked count).
- Google page, cookie field, Paste and both submit buttons: forbidden by the brief.
- Start Party: forbidden by the brief.
- Song playing (cards tinted by the cover, "tracks queued"): no song was played, to keep the Mac silent at night.
- Import rows marked "to check" with the version picker, and rows not found: the test album matched fully.
- Spotify link: not tried.
- Explore, Search, Settings, Replay and player controls: other screens.
- Refresh in the sign-in sheet: not pressed.

Modes: the small phone ran in system light mode with no change to the dark design. Largest text, Increase Contrast, and Reduce Transparency with Reduce Motion were captured on the small phone. The Reduce Motion animations themselves were not captured. The large phone was found at the largest text size and is now at `large`, the size the brief names. It was also in dark appearance, left as found.

## Findings

### IPHONE-LIBRARY-SIGNED-OUT-001: shortcut cards are glass in the content layer
- Severity: medium. Category: Liquid Glass, theme.
- Element: Liked Music and Up Next cards. Both sizes, normal state.
- Steps: open Library.
- Now: `rustGlassMaterial(.regular)`, fill `#2A2A2D`, bright rim up to `#6E6D71`. The sign-in card 24 pt below is solid `#161619` with a quiet hairline.
- Should be: `rushElevatedCard(cornerRadius: 16)`: `#161619`, 0.5 pt white 12 %. With Reduce Transparency on, the cards already look like this.
- Rule: `audit/theme.md:24` and `:41`; Apple Materials, "Liquid Glass" ("Don't use Liquid Glass in the content layer").
- Screenshots: `small-01-normal.png`, `small-18-reduce-both.png`.
- Source: `LPV:240-247`.
- Fix: replace the glass modifier with `rushElevatedCard(cornerRadius: 16)`, and keep `RushPressStyle` with a light fill while pressed.

### IPHONE-LIBRARY-SIGNED-OUT-002: the main action is half hidden on the small phone
- Severity: medium. Category: layout, hierarchy.
- Element: Sign In with Google. Small, default text, page at the top.
- Steps: open Library on the small phone, do not scroll.
- Now: the button is drawn from y 521 to 557, the player starts at y 539. Half of it is covered and the rest is faded, so its label cannot be read.
- Should be: the whole button above the player and above the 24 pt fade, so its bottom at y 515 or higher.
- Rule: Apple Layout, "Visual hierarchy"; `audit/theme.md:44`.
- Screenshot: `small-01-normal.png`.
- Source: `LPV:77-96`.
- Fix: on a narrow page remove the 36 pt person symbol with its 12 pt gap, and lower the card padding from 32 to 20. This gains 60 pt; 42 are needed.

### IPHONE-LIBRARY-SIGNED-OUT-003: wrapped text is left-aligned inside a centred card
- Severity: low. Category: typography.
- Element: sign-in card description, and its title at large text.
- Size: small at default text; both sizes at the largest text.
- Steps: open Library.
- Now: "brand channels." starts at the left edge of the text block (x 80) while symbol, title and button are centred on x 187.5.
- Should be: `.multilineTextAlignment(.center)`, as the same message has on Liked Music.
- Rule: Apple Layout, "Visual hierarchy"; `audit/theme.md:27`.
- Screenshots: `small-01-normal.png`, `small-15-ax5-scrolled.png`, `large-01-ax.png`; compare `small-11-liked-no-back.png`.
- Source: `LPV:81-86`.
- Fix: add `.multilineTextAlignment(.center)` to the card's `VStack`.

### IPHONE-LIBRARY-SIGNED-OUT-004: titles are not headings for VoiceOver
- Severity: medium. Category: accessibility.
- Element: "Library", "Sign In for Your Library", "Import from Apple Music or Spotify".
- Steps: read the accessibility tree.
- Now: all three are plain `StaticText`. On Home, "Song mixes" is a `Heading`.
- Should be: `.accessibilityAddTraits(.isHeader)` on each.
- Rule: Apple VoiceOver, "Navigation" ("Use titles and headings").
- Screenshot: `small-01-normal.png` (the trait shows only in the tree).
- Source: `LPV:25-27`, `LPV:81-83`, `AIS:31-32`; the pattern is at `HomeAndExploreViews.swift:211`.
- Fix: add the trait.

### IPHONE-LIBRARY-SIGNED-OUT-005: import sheet footer is not aligned to the content edge
- Severity: medium. Category: layout.
- Element: Sign In, Cancel and Create Playlist in the import sheet. Both sizes.
- Steps: tap the import button.
- Now: small: buttons end at x 334, Find Songs ends at x 355. Large: they end at about x 334, Find Songs at about x 420. The buttons float in the middle on the large phone.
- Should be: the right edge equal to the 20 pt sheet padding (x 355 and x 420).
- Rule: Apple Layout, "Visual hierarchy"; `audit/theme.md:27`.
- Screenshots: `small-02-import-sheet.png`, `large-03-import.png`.
- Source: `AIS:180-204`. The narrow `VStackLayout` is only as wide as its widest row.
- Fix: add `.frame(maxWidth: .infinity, alignment: .trailing)` to the footer.

### IPHONE-LIBRARY-SIGNED-OUT-006: the link field is not set up for a link
- Severity: medium. Category: usability.
- Element: link field in the import sheet. Both sizes.
- Steps: open the import sheet, tap the field, type a link.
- Now: normal letter keyboard with suggestions, and the first letter is made a capital ("Https://music.apple.com/…"). The placeholder is cut on both phones ("https://music.apple.com/…" on small), so Spotify is never shown on the small one. There is no clear button.
- Should be: `.typed(.address)` (URL keyboard, no capitals, no corrections), a placeholder that fits, and a clear button.
- Rule: Apple Virtual keyboards, "Best practices"; Apple Text fields, "Best practices".
- Screenshots: `small-03-import-invalid.png`, `small-06-import-error.png`, `large-03-import.png`.
- Source: `AIS:38-42`; `.typed` exists at `TouchDesign.swift:82`.
- Fix: add `.typed(.address)`, use the placeholder "Album or playlist link", and add a clear button when the field is not empty.

### IPHONE-LIBRARY-SIGNED-OUT-007: one sign-in message, three designs, and repeated words
- Severity: low. Category: consistency, copy.
- Element: sign-in card here, on Liked Music and on Home.
- Steps: compare the three screens signed out.
- Now: Library: title 17 pt, button 36 pt high, in a card. Liked Music: title about 22 pt, button 32 pt high, no card. Home: a row with "Sign in to YouTube Music" and "Sign In". The Library card says "Sign In for Your Library", then "Sign in to sync your library and brand channels.", then "Sign In with Google". "Brand channels" is a YouTube term that is not explained.
- Should be: one shared view with one title, for example "Your library is on YouTube Music" / "See your playlists and liked songs here." / "Sign In with Google".
- Rule: Apple Writing, "Best practices"; `audit/theme.md:50`.
- Screenshots: `small-01-normal.png`, `small-11-liked-no-back.png`.
- Source: `LPV:77-96`, `LPV:394-411`, `HomeAndExploreViews.swift:122-138`.
- Fix: make one sign-in prompt view and use it on Library and Liked Music. The wording is the owner's choice.

### IPHONE-LIBRARY-SIGNED-OUT-008: button label contrast is under 4.5:1
- Severity: low. Category: accessibility, colour.
- Element: Sign In with Google label, semibold, under 18 pt.
- Steps: scroll the page on the small phone and sample the button.
- Now: `#FFFFFF` on `#E2445A` = 4.03:1.
- Should be: 4.5:1 or more. Black on the same fill gives about 5.2:1.
- Rule: `audit/theme.md:47` and `:15`; Apple Accessibility, "Vision".
- Screenshot: `small-10-scrolled.png`.
- Source: `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:19` keeps white down to 2.6:1; used at `RushButtonStyle.swift:81`.
- Fix: this changes every main button, so decide it once for the app: a slightly darker fill under white text, or bold text (3:1 is then enough).

### IPHONE-LIBRARY-SIGNED-OUT-009: import sheet text is cut
- Severity: low. Category: responsive, accessibility.
- Element: footer sign-in line and the introduction. Small.
- Steps: (a) largest text, open the import sheet. (b) Default text, type a wrong link so the keyboard and the red message show.
- Now: (a) "Sign in to YouTube Mu…". (b) The introduction loses its last word: "saves them as a private…".
- Should be: full text in both cases.
- Rule: Apple Typography, "Supporting Dynamic Type"; `audit/theme.md:46`.
- Screenshots: `small-16-ax5-import.png`, `small-03-import-invalid.png`.
- Source: `AIS:33-35`, `AIS:186-192`.
- Fix: `.fixedSize(horizontal: false, vertical: true)` on both texts, with the sheet's content in a scroll view so it can grow. Put the Sign In button below its line at accessibility sizes.

### IPHONE-LIBRARY-SIGNED-OUT-010: empty queue hint is too faint
- Severity: low. Category: accessibility, colour.
- Element: "Play a song or album to fill Up Next." in the queue panel. Small.
- Steps: tap Up Next.
- Now: `#716669` on `#22171A` = 3.16:1.
- Should be: 4.5:1 or more; `RushTheme.secondaryText` `#8E8E93` on this panel gives about 5.3:1.
- Rule: `audit/theme.md:47`; Apple Accessibility, "Vision".
- Screenshot: `small-08-queue-panel.png`.
- Source: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:808-812`.
- Fix: set `.foregroundStyle(RushTheme.secondaryText)` on the description.

## Bugs

### Bug 1: the queue panel's Close button opens Search on the small phone
- Severity: high.
- Steps: small phone, Library, tap Up Next, tap the middle of Close (x 331, y 68).
- Expected: the panel closes.
- Actual: Search opens behind the panel, which stays open. The round Search button (y 20 to 76) covers the drawn cross, and Explore covers the end of the Queue tab. A tap beside the panel and a swipe on it do nothing. Only an unmarked strip below the Search button (tapped at y 85) closes it.
- Screenshots: `small-08-queue-panel.png`, `small-09-queue-close-opened-search.png`. The large phone is correct.
- Source: `Sources/KresUI/State/AppFeature.swift:74-92`, `Sources/KresUI/Shared/RootSplitView.swift:278-283` and `:313-337`.
- Likely cause: `PanelBox.frame` limits the height to the page minus margins and does not subtract the top row (`FoldingMenu.room`, 64 pt), and the top row is drawn over the panel.

### Bug 2: Liked Music opened from Library has no way back
- Severity: medium.
- Steps: Library, tap Liked Music (the card has a forward chevron), then look for Back or swipe from the left edge.
- Expected: a Back button, and the edge swipe returns to Library.
- Actual: no Back button. The edge swipe opens the menu.
- Screenshot: `small-11-liked-no-back.png`.
- Source: `Sources/KresUI/State/AppFeature.swift:113-120`, `Sources/KresUI/Shared/RootSplitView.swift:376-392`, `LPV:60`.
- Likely cause: `isInnerPage` is true only for playlist, album and artist, so a page that is also in the menu never counts as opened from another page.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`.
