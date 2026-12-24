# Round 1, iPhone, Explore

Device: iPhone 18 Pro simulator `216BDFA8-020A-417F-9678-2951915166AF`, iOS 27.3, 402×874 pt, signed out, build `r1.app`.
System appearance was light for the whole run (the app stayed dark).
Point values: screenshot pixels ÷ 3. Screenshots are in `audit/round-1/screenshots/iphone/explore/`.

**Result: FAIL** (lowest score 2).

## Checklist

| # | Item | Score | Evidence |
|---|---|---|---|
| 1 | Theme match | 4 | Base `#0b0b0d`, secondary `#8e8e93`, white titles; menu icons break the accent rule (007). |
| 2 | Layout | 4 | 24 pt gutter and even shelves; the Song Info sheet floats its content (004). |
| 3 | Hierarchy | 4 | Page title, shelf title, card title and subtitle read in order. |
| 4 | Typography | 2 | Largest text cuts "New albums & sing…" and leaves about 3 to 9 characters of a card title (001). |
| 5 | Consistency | 3 | All-accent menu icons (007), glass card inside a sheet (004). |
| 6 | Feedback | 3 | Play Next, Add to Queue and Copy Title show nothing (005). |
| 7 | States | 3 | No mark on the playing card (006); loading and empty states not reached. |
| 8 | Usability | 4 | Tap plays or opens, long press gives the menu, Back returns (position lost, see Bugs). |
| 9 | Accessibility | 2 | Truncation at largest text (001, 002); captions at 2.3 to 2.6:1 (003). |
| 10 | Responsive | 2 | Cards stay 160 pt wide while their text grows about three times (001). |
| 11 | Copy | 4 | Clear labels; "Track ID" is developer wording (008). |
| 12 | Motion and performance | 4 | No fault seen in stills. Frame rate: needs device check. |
| 13 | Liquid Glass and Apple design | 3 | Glass on glass in Song Info (004). |

## Controls used

| # | Control | Result |
|---|---|---|
| 1 | Explore round button | Opened Explore; icon takes the accent. |
| 2 | Page scroll | Scrolled; Explore button tucks away, player shrinks. |
| 3 | Shelf swipe (New music videos) | Scrolled sideways. |
| 4 | Album card tap | Opened the album. |
| 5 | Track card tap | Played the song; no mark on the card. |
| 6 | Track card long press | Menu: Play Now, Play Next, Add to Queue, Go to Artist, Song Info…, Copy Title. |
| 7 | Album card long press | Menu: Open. |
| 8 | Open (menu) | Opened the album. |
| 9 | Play Now | Started the chosen song. |
| 10 | Play Next | Menu closed; no confirmation. |
| 11 | Add to Queue | Menu closed; no confirmation. |
| 12 | Go to Artist (menu) | Opened the artist page, which showed loading. |
| 13 | Song Info… | Sheet opened at medium height. |
| 14 | Sheet drag up | Sheet went to large. |
| 15 | Copy Title (sheet) | No visible change. |
| 16 | Done (sheet) | Sheet closed. |
| 17 | Back | Returned to Explore, at the top. |
| 18 | Refresh | Tapped; no refreshing pill caught in the captures. |
| 19 | Pull down on the page | Run once; no pill caught in the read afterwards. |
| 20 | Pause (player) | Paused. |

Modes: default, largest text (`accessibility-extra-extra-extra-large`), Increase Contrast, Reduce Motion with Reduce Transparency (simulator defaults keys; glass turned solid). All put back; simulator shut down.
Note: the closing `detach` call of the simulator tool reported that it detached the panels of three other simulators (`iPhone 18 Pro`, `KresAudit iphone-a`, `iPad Pro 13-inch (M5)`). It was called with this device's UDID. No command was sent to those devices.

### Not executed
- Signed-in state (Like / Unlike, account content): not tested, no sign-in by order.
- Loading skeleton, empty state, failed load: Explore loaded at once and the network was not cut.
- Go to Album: not offered on the items tried. Copy Title in the card menu and Go to Artist in the sheet: not tapped.
- Pressed state: not captured. The code scales to 0.97 (`Shared/Theme/RushTheme.swift:123`).
- Hover paging arrows: need a pointer. Sign In banner, list/grid picker, Try Again: Home only.
- VoiceOver speech, Bold Text, frame rate (needs device check).
- Other iPhone sizes: not tested, by order.

## Findings

### IPHONE-EXPLORE-001 — Largest text makes shelves unreadable
- Severity: High. Category: typography, accessibility.
- Element: shelf titles, card titles and subtitles.
- Size / mode / state: 402 pt, largest accessibility text, default page.
- Steps: set largest text, open Explore.
- Now: "New albums & sing…"; titles such as "ทิ้งเธอไว้ใ…", subtitles "Single • INK…". Cards stay 160 pt wide, one line each.
- Should be: titles reflow (2 lines or more at accessibility sizes); cards widen with the text size.
- Rule: `ios-design-guidelines` 3.2 "Layouts must reflow — never truncate or clip essential text".
- Screenshot: `08-ax5.png`.
- Source: `Sources/KresUI/Shared/Screens/HomeAndExploreViews.swift:210`, `:454`, `:459`, `:195`; `Shared/Theme/TouchDesign.swift:22`.
- Fix: at `dynamicTypeSize.isAccessibilitySize`, allow 2 to 3 lines, grow `titleHeight` and `textHeight` to match, and use a wider cover side (for example 280 pt).

### IPHONE-EXPLORE-002 — Song Info buttons read "Cop…" and "Go t…"
- Severity: High. Category: accessibility, layout.
- Element: action row of Song Info.
- Size / mode / state: largest accessibility text, medium sheet.
- Steps: long press a track card, scroll the menu, Song Info….
- Now: "Cop…", "Go t…", "Done" in one row. At normal size "Go to Artist" is already set smaller than "Copy Title".
- Should be: full labels; stack the buttons vertically when they do not fit, and let the sheet scroll.
- Rule: `ios-design-guidelines` 3.2.
- Screenshot: `09-song-info-ax5.png`, `04-song-info.png`.
- Source: `Sources/KresUI/Shared/Player/TrackInfoSheet.swift:74`.
- Fix: `ViewThatFits` (row, then column) inside a `ScrollView`.

### IPHONE-EXPLORE-003 — Captions above the player are faded to 2.3–2.6:1
- Severity: Medium. Category: colour, accessibility.
- Element: subtitles of the second shelf ("BLVCKHEART", "Maithai Jaitawan") on the first screenful.
- Size / mode / state: default size, at rest; the same with Increase Contrast.
- Steps: open Explore, do not scroll.
- Now: `#535357` and `#4c4c50` on `#0b0b0d`, 2.57:1 and 2.30:1. The same style higher up is `#8e8e93`, 6.03:1.
- Should be: at least 4.5:1 for text that is clear of the bar.
- Rule: `theme.md` line 47 (contrast 4.5:1 up to 17 pt).
- Screenshot: `01-default.png`, `10-increase-contrast.png`.
- Source: `Sources/KresUI/Shared/Player/FloatingGlassPlayerBar.swift:1233-1237`, `:1246-1257` (the fade starts 24 pt above the bar's safe area).
- Fix: start the fade at the bar's top edge, not above it; turn it off or shorten it with Increase Contrast.

### IPHONE-EXPLORE-004 — Song Info is a glass card inside a glass sheet
- Severity: Medium. Category: Liquid Glass, layout.
- Element: Song Info sheet.
- Size / mode / state: default size, medium and large.
- Steps: long press a track card, Song Info…, drag up.
- Now: a second rounded glass surface inside the system sheet, its lower edge visible about 30 pt above the sheet's. At large, the content sits in the middle with about 270 pt empty between the grabber and the artwork, and more below the buttons.
- Should be: one surface (the system sheet), content top-aligned, sheet as tall as its content.
- Rule: `theme.md` line 41 "No glass on glass".
- Screenshot: `04-song-info.png`, `05-song-info-large.png`.
- Source: `Sources/KresUI/Shared/Player/TrackInfoSheet.swift:105-114`.
- Fix: on touch drop `rustGlassMaterial` (keep it for Mac), top-align, size the detent to the content.

### IPHONE-EXPLORE-005 — Queue and copy actions give no visible answer
- Severity: Medium. Category: feedback.
- Element: Play Next, Add to Queue (card menu), Copy Title (sheet).
- Size / mode / state: default size, a song playing (queue actions).
- Steps: choose each action.
- Now: the menu closes, or nothing changes at all for Copy Title. No text, symbol change or banner.
- Should be: brief confirmation, for example the button reading "Copied" with a checkmark, and a short "Added to Queue" capsule.
- Rule: `ios-design-guidelines` 8.7 "Provide immediate feedback for every user action".
- Screenshot: `04-song-info.png` (the sheet looked the same after Copy Title).
- Source: `Sources/KresUI/Shared/Player/TrackInfoSheet.swift:75-81`; `Shared/Components/TrackRowView.swift:464-469`.
- Fix: one shared short-lived status capsule, and a copied state on the sheet button.

### IPHONE-EXPLORE-006 — The playing song is not marked on its card
- Severity: Low. Category: states.
- Element: track cards in the shelves.
- Size / mode / state: default size, song playing.
- Steps: tap a card under Trending.
- Now: the card looks exactly as before; only the player and the page colour change.
- Should be: a playing indicator or accent title on the current card, plus the `.isSelected` trait.
- Rule: checklist item "states"; song rows already have an active title style (`Shared/Theme/RushTheme.swift:60`).
- Screenshot: `07-playing.png`.
- Source: `Sources/KresUI/Shared/Screens/HomeAndExploreViews.swift:411-485`.
- Fix: compare the track id with `appState.engine.currentTrack?.id` in `HomeCardView`.

### IPHONE-EXPLORE-007 — Every menu icon is accent red
- Severity: Low. Category: colour, consistency.
- Element: card context menus.
- Size / mode / state: default size, menu open.
- Steps: long press a card.
- Now: all 6 icons (and "Open") use the accent `#FB4A62`, or the cover's accent.
- Should be: monochrome (label colour) icons.
- Rule: `theme.md` line 43 "Colour the background of one or two primary actions, not symbols or many controls".
- Screenshot: `03-track-menu.png`.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:225` (`.tint(appState.accent)` reaches the menus).
- Fix: give menu content a white tint.

### IPHONE-EXPLORE-008 — "Track ID" row shows an internal code
- Severity: Low. Category: copy.
- Element: Song Info.
- Size / mode / state: default size, song that is not playing.
- Steps: open Song Info.
- Now: the only detail row is "Track ID  6Pz8M0IUKv0".
- Should be: listener facts first (album, duration); drop the ID or label it "YouTube ID" below them.
- Rule: `design:ux-copy` "No jargon".
- Screenshot: `04-song-info.png`.
- Source: `Sources/KresUI/Shared/Player/TrackInfoSheet.swift:62`.
- Fix: remove the row, or move it last and rename it.

## Bugs

### B1 — Explore loses its place on Back (Medium)
- Steps: scroll down, swipe the last shelf sideways, long press a card, Go to Artist, Back.
- Expected: the same scroll position and shelf position.
- Actual: the page is back at the top.
- Source: `Sources/KresUI/Shared/RootSplitView.swift:671-689`.
- Likely cause: the `switch` rebuilds the page and no scroll position is kept.

### B2 — A failed Explore refresh says nothing (Medium, from code, not reproduced)
- Steps: go offline with content on screen, tap Refresh.
- Expected: a message that the refresh failed, with retry.
- Actual (from code): the old content stays and no message appears.
- Source: `Sources/KresUI/State/AppState.swift:1061`.
- Likely cause: `try?` drops the error.

### B3 — Artist page shows two loading indicators (Low, seen on the way; not this screen)
- Steps: Go to Artist from a card menu.
- Expected: one indicator.
- Actual: a "Refreshing…" pill and a "Loading…" spinner together.
- Source: `Sources/KresUI/Shared/Components/GesturePrimitives.swift:239-247` (pill); artist page spinner not located.
- Likely cause: the pill follows any loading flag, including the first load.

## Skills called
`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
