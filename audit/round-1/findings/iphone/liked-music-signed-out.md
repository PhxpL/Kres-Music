# iPhone: Liked Music (signed out), Round 1

Build: `builds/r1.app` (sources at a1e0edd). Date: 2026-12-24.
Tested on: KresAudit small (375 x 667 pt, 2x). All frames below are in points.
**Not tested: KresAudit large.** Claude's access to that simulator was not granted (the request went unanswered), so
nothing was driven, read or captured there. The app was installed and launched on it once before the refusal, then it
was shut down.

Screenshots: `audit/round-1/screenshots/iphone/liked-music-signed-out/`

## Result: FAIL (lowest score 3)

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Page samples `#0B0B0D`, description `#919198`, accent capsule; the accent follows the cover while a song plays |
| 2 | Layout | 4 | Title at the 24 pt gutter, block centred, nothing under the player at the default text size |
| 3 | Hierarchy | 4 | Title, icon, message, one accent button; the only filled button on the page |
| 4 | Typography | 4 | Text styles throughout; 28 pt class bold title, bold message, secondary description |
| 5 | Consistency | 3 | The same sign-in block has another button height and title size on Library (002) |
| 6 | Feedback | 4 | Press lightens the button `#E04358` to `#F45C71`; the sheet opens on release |
| 7 | States | 4 | Signed-out, pressed, playing and paused states are drawn; the page keeps its name when empty |
| 8 | Usability | 3 | Opened from Library there is no Back button (003) |
| 9 | Accessibility | 3 | Button text 4.11:1 (001), no headings (004), current page not announced (005) |
| 10 | Responsive | 3 | At the largest text the button starts under the player and the pill covers text (006); large phone not tested |
| 11 | Copy | 3 | The message is about the library and brand channels, not liked songs (007) |
| 12 | Motion and performance | 4 | Page works with Reduce Motion on; frame rate: needs device check |
| 13 | Liquid Glass and Apple design | 4 | Glass only on the floating controls, solid with Reduce Transparency; content is not glass |

## Controls used

| Control | Result |
|---|---|
| Menu button | Opens and closes the icon capsule |
| Menu: Home, Library, Liked Music | Each opens its page and closes the menu |
| Library card "Liked Music" | Opens this page, without a way back (003) |
| Explore, Search (top right) | Each opens its page |
| Sign In with Google: tap | Opens the sign-in sheet |
| Sign In with Google: 2.5 s press | Pressed look, then the sheet opens on release |
| Sheet: Google Sign-In / Paste Cookie | Switches between the two views; nothing typed or submitted |
| Sheet: Cancel | Closes the sheet, back on this page |
| Player: Play, Previous, Next with no song | No visible result (BUG-003) |
| Player: song title area with no song | No visible result |
| Player: Full-Screen Player with no song | Disabled, not pressed |
| Player: position slider with no song | Moves and shows 0:01 (BUG-002), and opens the menu (BUG-001) |
| Player: Pause while a song plays | Pauses |
| Pill: Repeat | Off, All, One, Off |
| Pill: Volume | Popover with Mute and a slider opens; closed by a tap outside |
| Pill: Queue | Opens the panel with its empty state |
| Panel: Lyrics tab, Close | Lyrics empty state is shown; Close works |
| Scroll, pull down at the default size | Page stays in place, no refresh (nothing to load signed out) |
| Swipe from the left edge | Opens the menu |

Not executed:
- Sheet: Paste, Sign In with a Cookie, the Google page, both fields: forbidden by the brief. Refresh and Back to
  Google Sign-In in the sheet were not pressed; they belong to the sign-in screen.
- Start Party: forbidden by the brief.
- Menu items Replay, Sign In and Settings, the pill's Play, Mute and the volume slider, holding Previous or Next, and
  the full-screen player: not pressed in this run.
- Filter, sort, Play, Shuffle, song rows, loading and "Couldn't Load Playlist": not tested: signed-in state.

## Modes (small phone)

| Mode | Result |
|---|---|
| Largest text (page capped at accessibility2 by `TouchDesign.swift:70`) | See 006 |
| Increase Contrast | Description rises from 6.28:1 to 8.23:1; the button stays at 4.11:1 (001) |
| Reduce Transparency and Reduce Motion, on together | Glass becomes solid; page and menu work |
| System light and dark appearance | The sampled text, button and page colours are the same; the app stays dark |
| Song playing | Accent and page tint follow the cover; button text 4.51:1, description 6.12:1 |

All settings were put back.

## Findings

### IPHONE-LIKED-MUSIC-SIGNED-OUT-001: button text has too little contrast
- Severity: medium. Category: accessibility. Element: "Sign In with Google".
- Size, mode, state: small, default accent, normal and pressed; the same with Increase Contrast.
- Steps: sign out, open Liked Music with no song playing.
- Now: white semibold 15 pt text on `#E04358`, 4.11:1. Pressed `#F45C71`, 3.17:1. Increase Contrast changes nothing.
- Should be: at least 4.5:1 in the normal state, and higher with Increase Contrast.
- Rule: `theme.md` Apple rule 7; Apple Accessibility, "Vision" (up to 17 pt: 4.5:1).
- Screenshots: `small-default.png`, `small-pressed.png`, `small-contrast.png`.
- Source: `Sources/KresUI/Shared/Theme/RustGlassEngine.swift:523`; the text colour is chosen from the full accent at
  `Sources/KresUI/Shared/Theme/ArtworkPalette.swift:18`, with a limit of 2.6.
- Fix: lower the fill's opacity on the dark page. By calculation 0.80 gives about `#CB3D51` and 4.85:1. Make the
  pressed state darker instead of lighter, and use a darker fill when `colorSchemeContrast` is increased.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-002: the same sign-in block is drawn in two sizes
- Severity: medium. Category: consistency. Element: icon, message and button.
- Size, mode, state: small, default.
- Steps: compare Library with Liked Music, both signed out.
- Now: here the button is drawn 146 x 32 pt, the icon is 48 pt and the message is on the bare page. On Library, with the
  same words, the button is 168 x 36 pt, the icon is 36 pt, the message is smaller and it sits in a card.
- Should be: one component; the button at the default `.rushProminent` height of 36 pt in both places.
- Rule: `theme.md` "Buttons"; `RushButtonStyle.swift` (default touch size 36, 15, 13; small 32, 12, 12).
- Screenshots: `small-default.png`, `small-library-compare.png`.
- Source: `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift:394-411` against `:76-95`.
- Cause: the measured size matches `.small`, which `ContentUnavailableView` appears to set for its actions.
- Fix: share one signed-out view between the two pages, or set `.controlSize(.regular)` on this button.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-003: no way back after opening the page from Library
- Severity: medium. Category: usability. Element: top row.
- Size, mode, state: small, default.
- Steps: menu, Library, tap the "Liked Music" card with its chevron.
- Now: the page opens with no Back button. A swipe from the left edge opens the menu instead of going back.
- Should be: the 56 pt round Back button beside the menu button, as on playlist pages, and the edge swipe going back,
  when the page was opened from Library. From the menu it stays as it is.
- Rule: Apple Toolbars, "Navigation" (the standard Back button retraces the steps through a hierarchy).
- Screenshot: `small-default.png` (the page looks the same from both entries).
- Source: `Sources/KresUI/State/AppFeature.swift:115-120` (`isInnerPage` leaves out `.likedMusic`), used at
  `Sources/KresUI/Shared/RootSplitView.swift:376`.
- Fix: remember that the page was opened from a card, and treat it as an inner page in that case.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-004: the page has no headings for VoiceOver
- Severity: medium. Category: accessibility. Element: "Liked Music" and "Sign In for Your Library".
- Size, mode, state: small, all text sizes.
- Steps: read the accessibility tree.
- Now: both are plain StaticText. Section titles on Home, such as "Christmas Hits", carry the Header trait.
- Should be: the page title is a header, at level 1; the message title is a header too.
- Rule: Apple VoiceOver, "Navigation" (titles and headings).
- Screenshot: `small-default.png`.
- Source: `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift:388`, `:395`.
- Fix: `.accessibilityAddTraits(.isHeader)` on both, and `.accessibilityHeading(.h1)` on the page title.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-005: the menu does not say which page is open, and is called a sidebar
- Severity: medium. Category: accessibility. Element: menu button and the heart in the capsule.
- Size, mode, state: small, menu open on this page.
- Steps: open Liked Music, open the menu, read the accessibility tree.
- Now: the heart is red on a tinted square, but its element is only `Button "Liked Music"` with no Selected trait. The
  menu button is labelled "Expand Sidebar" / "Collapse Sidebar", and the iPhone has no sidebar.
- Should be: the open page has the Selected trait; the button says "Open Menu" / "Close Menu" on touch.
- Rule: Apple VoiceOver, "Descriptions"; `theme.md` "no side strip on touch".
- Screenshot: `small-scrub-opens-menu.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:592-640`; `Sources/KresUI/Shared/Components/FoldingMenu.swift:54-65`.
- Fix: `.accessibilityAddTraits(isSelected ? .isSelected : [])`, as the corner buttons already do at
  `RootSplitView.swift:403`, and a touch label for the menu button.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-006: at the largest text the button is under the player, then the pill covers the text
- Severity: medium. Category: responsive. Element: description and button.
- Size, mode, state: small, accessibility-extra-extra-extra-large.
- Steps: set the largest text size, open the page, scroll to the end.
- Now: the button spans y 510 to 568 and the player starts at y 536, so its label is cut. The page scrolls only 57 pt.
  At the end the pill (x 12 to 64) covers the left 6 pt of the button (x 58) and touches the second line of the
  description. The button stays usable after the scroll. The description also starts at x 16, not at the 24 pt gutter.
- Should be: enough room at the end to bring the button above the top of the pill (y 397), and a 24 pt gutter.
- Rule: `theme.md` "gutter 24"; Apple Accessibility, "Vision"; Apple Layout, "Adaptability".
- Screenshots: `small-axxxl.png`, `small-axxxl-scrolled.png`.
- Source: `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift:384-412` (the list branch has bottom padding, this
  branch has none).
- Fix: `.padding(.horizontal, RushTheme.pageGutter)` on the message and about 120 pt of bottom padding at accessibility
  sizes, or a smaller icon there so that the block fits.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-007: the message does not say what this page is for
- Severity: low. Category: copy. Element: message and description.
- Size, mode, state: all.
- Steps: open the page signed out.
- Now: "Sign In for Your Library" and "Sign in to sync your library and brand channels.", the same as on Library. Liked
  songs are not mentioned, "sign in" is said three times, and "brand channels" does not help here.
- Should be: "See Your Liked Songs" and "Songs you like on YouTube Music appear here after you sign in." The button
  keeps "Sign In with Google".
- Rule: Apple Writing, "Best practices" (clear next steps on blank screens, content that fits the context).
- Screenshot: `small-default.png`.
- Source: `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift:396`, `:402`.
- Fix: choose the words by `selectedDestination == .likedMusic`, and translate them in every language of the app.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-008: the hidden Explore button is still in the accessibility tree
- Severity: low. Category: accessibility. Element: Explore, top right, page scrolled down.
- Size, mode, state: small, largest text, scrolled to the end.
- Steps: scroll the page, wait, read the accessibility tree.
- Now: Explore is invisible, but an element `Button "Explore"` of 22 x 22 pt remains inside Search (x 324, y 37).
- Should be: no element while it is tucked away.
- Rule: Apple VoiceOver, "Navigation"; `theme.md` "Finger area" 44 pt.
- Screenshot: `small-axxxl-scrolled.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:404-409`. The code already sets `.accessibilityHidden`, so confirm
  with VoiceOver on a device before changing it.
- Fix: if VoiceOver does reach it, take the button out of the view tree once the animation has ended.

## Bugs

These are in the player, which is on every page. They do not lower the score.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-BUG-001: dragging the position slider from its start opens the menu
- Severity: medium.
- Steps: with the slider at 0:00, drag its thumb from x 37 to x 200.
- Expected: only the position changes.
- Actual: the position changes and the menu opens over the page. Screenshot: `small-scrub-opens-menu.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:52-68` and `:138`; `Sources/KresUI/State/AppFeature.swift:108`.
- Likely cause: the edge swipe is a simultaneous gesture on the whole window and accepts any start with x under 60. The
  slider's thumb is inside that strip at the start of a song. Leave the player's area out, or use a narrower edge.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-BUG-002: the position slider works with no song
- Severity: low.
- Steps: with "Not Playing", drag the slider to the middle.
- Expected: the slider is disabled and stays at 0:00.
- Actual: the thumb stays in the middle and the time says 0:01, beside "--:--". Screenshot: `small-scrub-opens-menu.png`.
- Source: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:624-647`;
  `Sources/RushCore/Playback/DualDeckAudioEngine.swift:608-622`.
- Likely cause: `hasTrack` is passed in but the slider is not disabled by it, the range falls back to 0 to 1 second, and
  `seek(to:)` does not check for a song.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-BUG-003: Play, Previous and Next look active with no song and do nothing
- Severity: low.
- Steps: with "Not Playing", tap Play, Next and Previous.
- Expected: disabled, as the Full-Screen Player button beside them is, or Play starts something.
- Actual: enabled in the accessibility tree, white icons, no visible result.
- Source: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:388-425`.
- Likely cause: only the Full-Screen Player button has `.disabled(!hasTrack)`.

## Needs a check elsewhere
- Large iPhone: every size and mode, not tested.
- Frame rate of the menu, the sheet and the press: needs device check.
- Not tested: signed-in state.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ios-design-guidelines,
apple-liquid-glass
