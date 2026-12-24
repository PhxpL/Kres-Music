# Liked Music (signed out), iPhone 18 Pro, Round 1

Verdict: **FAIL** (lowest score 3). Screenshots are in `audit/round-1/screenshots/iphone/liked-music-signed-out/`.
Sizes in points are tap-space pixels / 1.7935, or screenshot pixels / 3.

## Scores

| Item | Score | Evidence |
|---|---|---|
| Theme | 4 | Base `#0B0B0D`, 24 pt gutter and capsule accent button match; only the text contrast on the accent misses (004). |
| Layout | 3 | The empty state sits about 98 pt above the middle of the free area (003); the refresh pill covers the title (008). |
| Hierarchy | 4 | Title, icon, heading, text and one accent action read in order. |
| Type | 4 | System text styles; at AXXXL everything wraps and the button stays on screen (`10-axxxl.png`). |
| Consistency | 3 | The same message and button are drawn differently on Library (002). |
| Feedback | 3 | Play, Previous and Next look enabled with nothing to play (005); the sign-in sheet is blank while it loads (006). |
| Accessibility | 3 | Button text 4.2:1, also with Increase Contrast (004); title is not a heading (009). |
| Motion | 4 | Press state seen (`02-signin-pressed.png`). Spring timing and frame rate: needs device check. |
| Apple design | 4 | Standard `ContentUnavailableView` with a clear next step; glass only on chrome. |

## Controls used

| Control | Result |
|---|---|
| Round three-line button (open, close) | Capsule opens, Liked Music shown selected (`08-menu-open.png`) |
| Menu: Home | Opens Home |
| Menu: Library | Opens Library (`09-library-compare.png`) |
| Menu: Liked Music | Opens this screen |
| Menu: Replay | Opens Replay, "No Replay Data Yet" |
| Menu: Sign In | Opens the sign-in sheet |
| Menu: Settings, then Done | Opens Settings, Done closes it |
| Explore | Opens Explore |
| Search | Opens Search |
| Sign In with Google (tap, hold) | Lighter while pressed; tap opens the sheet |
| Sheet: Paste Cookie tab | Form shown; submit button disabled with an empty field. Nothing typed |
| Sheet: Cancel | Closes the sheet |
| Pull to refresh | "Release to refresh", then "Refreshing…", then no change |
| Not Playing (player info) | Nothing happens |
| Previous | Nothing happens |
| Play | Nothing happens |
| Next | Nothing happens |
| Full-Screen Player | Disabled, nothing happens |
| Playback slider (drag) | Thumb moves and time reads 0:01 with nothing playing (bug B1) |

Modes: default, AXXXL text, Increase Contrast, system light (stays dark), Reduce Transparency (chrome turns opaque),
Reduce Motion (set with `defaults write` and relaunched; only the still picture was checked). All put back:
content size large, contrast disabled, appearance light, both defaults off. Simulator shut down.

## Not executed, and why

- Signed-in state (track list, header, Play, Shuffle, filter, sort, add to queue, rows, Like): needs an account.
- "Loading…" and "Couldn't Load Playlist" states: reachable only signed in.
- Google page fields and Next, cookie field, AuthUser field, "Sign In with a Cookie": forbidden by the brief.
- Sheet "Paste" (reads the clipboard into the cookie field), "Back to Google Sign-In", Refresh: not pressed.
- VoiceOver running, animation timing, frame rate: needs device check.
- Other screen sizes: only iPhone 18 Pro by the user's order.

## Findings

### IPHONE-LIKED-MUSIC-SIGNED-OUT-001 · Medium · Wording
- Element: empty state heading and description. Size/mode/state: all, signed out.
- Steps: menu > Liked Music.
- Now: "Sign In for Your Library" / "Sign in to sync your library and brand channels." Neither says anything about liked songs, and "brand channels" is account jargon.
- Should be: "Sign In to See Liked Music" / "Songs you like on YouTube Music appear here."
- Rule: `writing.md` › Best practices ("Choose simple, plain language"; clear next steps on blank screens).
- Screenshot: `01-default.png`. Source: `Sources/KresUI/Shared/Screens/LibraryAndPlaylistView.swift:396`, `:402`.
- Fix: branch on `appState.selectedDestination == .likedMusic` for both strings.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-002 · Medium · Consistency
- Element: heading and "Sign In with Google" button. State: default size.
- Steps: compare Liked Music with Library, both signed out.
- Now: button drawn about 31 pt high with smaller text; heading about title 2 size. Library draws the same button about 35 pt high and the same heading in 17 pt bold on a card.
- Should be: the same button size (36 pt drawn, the `.regular` size in `RushButtonStyle.swift` `metrics`) and one signed-out block for both pages.
- Rule: `theme.md` "Buttons" row; `apple-design` craft lens, same things look the same.
- Screenshot: `01-default.png`, `09-library-compare.png`. Source: `LibraryAndPlaylistView.swift:404-409` against `:75-97`.
- Fix: add `.controlSize(.regular)` to the button in `actions:`; better, share one view for both places.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-003 · Low · Layout
- Element: empty state block. State: default size.
- Steps: open the page.
- Now: block spans y 278 to 453 pt, middle 366 pt. The free area between the title (184 pt) and the player (745 pt) has its middle at 464 pt. About 94 pt of space above, 292 pt below.
- Should be: centred in the free area, within about 16 pt.
- Rule: `layout.md` › Visual hierarchy; judgment for the exact tolerance.
- Screenshot: `01-default.png`. Source: `LibraryAndPlaylistView.swift:411` (`minHeight: 360`).
- Fix: size the block from the scroll view, for example `.containerRelativeFrame(.vertical)` less the title, keeping 360 as the minimum.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-004 · Medium · Accessibility, contrast
- Element: "Sign In with Google" label. State: default size, and Increase Contrast.
- Steps: open the page, sample the button.
- Now: white on `#DD4258` = 4.2:1, semibold text under 17 pt. Increase Contrast does not change the fill.
- Should be: at least 4.5:1, for example a fill of `#D63A55` (about 4.6:1) under white.
- Rule: `theme.md` Apple rule 7; `accessibility.md` › Vision (contrast table).
- Screenshot: `01-default.png`, `11-increase-contrast.png`. Source: `Sources/KresUI/Shared/Theme/RustGlassEngine.swift:523` (accent at 0.85), `ArtworkPalette.swift:19`.
- Fix: darken the prominent fill until its text reaches 4.5:1, at the least when `colorSchemeContrast == .increased`. Shared button, so it changes every prominent button.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-005 · Medium · Visual state
- Element: player Previous, Play, Next (shared chrome, may be logged on other screens too). State: nothing playing.
- Steps: open the app, play nothing, tap each.
- Now: full white, reported as enabled, and nothing happens. Full-Screen Player beside them is dimmed and disabled.
- Should be: `.disabled(!hasTrack)` with glyphs at `white.opacity(0.35)`, as the Full-Screen button.
- Rule: `accessibility.md` / `buttons.md` › Best practices (state must be visible); consistency with the same bar.
- Screenshot: `01-default.png`. Source: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:389-435`.
- Fix: disable the three when `hasTrack` is false.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-006 · Low · Feedback, loading
- Element: web area of the sign-in sheet. State: first moments after opening.
- Steps: tap "Sign In with Google", look at once.
- Now: a plain grey area with no progress indicator about 2 s after the tap; the Google page was there at a later look.
- Should be: a `ProgressView` over the web area until the first page finishes.
- Rule: `loading.md` › Best practices ("Show something as soon as possible").
- Screenshot: `03-signin-sheet.png`, `04-signin-sheet-10s.png`. Source: `Sources/KresUI/Shared/Settings/YouTubeLoginSheet.swift:152-175`, `:605`.
- Fix: keep a `pageLoading` flag from the navigation delegate and overlay a spinner.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-007 · Low · Target size
- Element: "AuthUser index (optional)" field, sign-in sheet, Paste Cookie tab.
- Steps: open the sheet > Paste Cookie.
- Now: 72 x 34 pt.
- Should be: at least 44 pt high.
- Rule: `accessibility.md` › Mobility (44x44 pt on iOS).
- Screenshot: `05-signin-cookie-tab.png`. Source: `YouTubeLoginSheet.swift:253-257`.
- Fix: `.frame(width: 72, height: 44)` or a 44 pt field style on touch.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-008 · Low · Layout, overlap
- Element: "Refreshing…" pill over the page title. State: just after releasing a pull.
- Steps: pull the page down and let go.
- Now: the glass pill covers the upper part of "Liked Music".
- Should be: the content stays below the pill while it shows (pill height plus 8 pt), or the pill sits above the title.
- Rule: `layout.md` › Visual hierarchy.
- Screenshot: `07-refreshing-over-title.png`. Source: `Sources/KresUI/Shared/Components/GesturePrimitives.swift:239-275`.
- Fix: add a top inset to the scroll content while refreshing.

### IPHONE-LIKED-MUSIC-SIGNED-OUT-009 · Low · Accessibility presentation
- Element: page title "Liked Music".
- Steps: read the accessibility tree.
- Now: plain static text, no header trait (section titles on Home have it).
- Should be: `.accessibilityAddTraits(.isHeader)`.
- Rule: `voiceover.md` ("Use titles and headings to help people navigate").
- Screenshot: `01-default.png`. Source: `LibraryAndPlaylistView.swift:388`.
- Fix: add the trait.

## Bugs

### B1 · Low · The position slider moves with nothing playing
- Steps: play nothing, drag the player's slider to the right.
- Expected: the slider does not move.
- Actual: the thumb stays in the middle and the time reads 0:01 with duration "--:--"; it stays so across pages.
- Where: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:621-643`, `Sources/RushCore/Playback/DualDeckAudioEngine.swift:608`.
- Likely cause (from reading code): the scrubber has `hasTrack` but never disables on it, its range is `0...max(1, duration)`, and `seek` sets `position` with no track.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
