# Round 1 · iPhone · Icon capsule menu

iPhone 18 Pro simulator (`KresAudit iphone-b`, iOS 27.3), 402×874 pt, signed out, build `r1.app`.
Screenshots are in `audit/round-1/screenshots/iphone/icon-capsule-menu/` (1206×2622 px, 3x).
The capsule itself and the round buttons are the user's design and are not findings.

## Score: FAIL (lowest 2)

| Item | Score | Evidence |
|---|---|---|
| Theme | 3 | Capsule fill `#0D0D0D` (`#050506` with Reduce Transparency), darker than `elevatedSurface` `#161619`; accent on a non-selected icon |
| Layout | 3 | Gaps of 4 and 8 pt and dividers of 16.7 and 26.2 pt in one column; selection corner not concentric |
| Hierarchy | 4 | Selected page reads first (accent on tinted square, about 4.6:1); the account glyph competes |
| Type | 4 | No text in the capsule; glyphs mix 14 semibold, 15 medium and a 28 pt badge |
| Consistency | 3 | Material differs from the button it drops from; two press styles in one capsule |
| Feedback | 3 | Page icons only dim on press; account and gear scale |
| Accessibility | 2 | Page stays in the accessibility tree while the menu is open; no selected trait; no large-content viewer |
| Motion | 4 | From code: spring 0.38/0.86, Reduce Motion gives a 0.16 s ease-out fade; frame rate `needs device check` |
| Apple design | 3 | Extra black layer under the glass; no large-content viewer on an icon-only bar |

## Controls used

| Control | Result |
|---|---|
| Menu button, open | Capsule drops down (56 pt wide, 340 pt high), six icons |
| Menu button, close | Capsule closes |
| Home | Opens Home, menu closes |
| Library | Opens Library, menu closes |
| Liked Music | Opens Liked Music (signed out), menu closes |
| Replay | Opens Replay, menu closes |
| Account ("Sign In") | Opens the sign-in sheet; after Cancel the menu is still open (bug 1) |
| Settings | Opens Settings, menu closed |
| Tap outside (page, and over the player's buttons) | Menu closes, nothing behind it acts |
| Swipe right from the left edge | Menu opens |
| Swipe left | Menu closes |
| Vertical drag on the page, menu open | Nothing happens (bug 2) |
| Explore button, menu open | Opens Explore, menu closes |
| Search button, menu open | Opens Search, menu closes |
| Back beside the menu button, menu open | Goes back, menu closes |
| Long press on Library, Replay (AX5) | Icon dims; opens the page on release; no large-content viewer |

Also seen: menu over Home, Library, Replay, Explore loading, Search (with keyboard and while searching), a playlist, a scrolled page;
largest text size, Increase Contrast, Reduce Transparency, Reduce Motion, system light mode (the app stays dark).
All settings were put back (light appearance, `large`, contrast off, Reduce Transparency and Reduce Motion off) and the simulator was shut down.

Not executed:
- Sign-in sheet contents: not tested, by order. Only Cancel was pressed.
- Not tested: signed-in state (account avatar, account list).
- Downloads and Local Library icons are not on this platform. The update arrow shows only when an update exists.
- VoiceOver running for real; Reduce Motion animation watched frame by frame; frame rate (`needs device check`).
- Other iPhone sizes.

## Findings

### IPHONE-ICON-CAPSULE-MENU-001 · Medium · accessibility
- **Element:** page and player behind the open menu.
- **State:** menu open, any page.
- **Steps:** open the menu, read the accessibility tree.
- **Now:** every page element (Refresh, Sign In, song rows, Share…) and all player buttons are still listed.
- **Should be:** only the menu button, Back, Explore, Search and the capsule icons; an escape gesture closes the menu.
- **Rule:** the code's own intent ("VoiceOver stays in the menu", RootSplitView.swift:98); `accessibility.md` › Vision.
- **Screenshot:** `01-open-home.png`.
- **Source:** `Sources/KresUI/Shared/RootSplitView.swift:99`, `:120`, `:336`.
- **Fix:** make the open menu a modal accessibility container (`.accessibilityAddTraits(.isModal)` on the whole `touchMenu`), add `.accessibilityAction(.escape)`, and confirm with VoiceOver.

### IPHONE-ICON-CAPSULE-MENU-002 · Medium · accessibility
- **Element:** Home, Library, Liked Music, Replay icons.
- **State:** selected.
- **Now:** no selected trait; the tree shows plain `Button "Home"`. Explore and Search do report `(Selected)`.
- **Should be:** the current page carries `.isSelected`.
- **Rule:** `accessibility.md` › Vision (do not rely on colour alone).
- **Screenshot:** `01-open-home.png`.
- **Source:** `RootSplitView.swift:593-638`.
- **Fix:** `.accessibilityAddTraits(isSelected ? .isSelected : [])` in `sidebarNavButton`.

### IPHONE-ICON-CAPSULE-MENU-003 · Medium · material, theme
- **Element:** capsule background.
- **State:** open; also Reduce Transparency.
- **Now:** black 72 % is laid over the content before the glass. Fill `#0D0D0D`; the menu button above is `#2D2D30`. With Reduce Transparency the capsule is `#050506` and the button `#161619`. Page titles still show faintly through ("Home", "Song").
- **Should be:** same material as the button it drops from; `elevatedSurface` `#161619` when solid.
- **Rule:** `theme.md` line 9 (panel `#161619`); apple-liquid-glass: one material for one control group.
- **Screenshot:** `01-open-home.png`, `10-open-reduce-transparency.png`.
- **Source:** `Sources/KresUI/Shared/Components/FoldingMenu.swift:38-41`.
- **Fix:** remove `.background(Color.black.opacity(0.72))`; give the capsule's glass a tint of `RushTheme.elevatedSurface` (about 0.85) so page words do not show.

### IPHONE-ICON-CAPSULE-MENU-004 · Medium · feedback
- **Element:** Home, Library, Liked Music, Replay.
- **State:** pressed.
- **Now:** `.buttonStyle(.plain)`: the glyph only dims. Account and gear in the same capsule use `RushPressStyle` (scale 0.97).
- **Should be:** `RushPressStyle` on all six.
- **Rule:** `theme.md` line 19 (press scale 0.97).
- **Screenshot:** `02-pressed-library.png`.
- **Source:** `RootSplitView.swift:636` against `:648`, `:664`.
- **Fix:** replace `.plain` with `RushPressStyle()` on touch.

### IPHONE-ICON-CAPSULE-MENU-005 · Low · corners
- **Element:** selection square behind the current page.
- **Now:** 44×44 pt, radius 10, inside a capsule of radius 28; inset about 8 pt at the top and 6 pt at the sides.
- **Should be:** concentric: a circle (radius 22) with 6 pt inset on top and sides.
- **Rule:** `toolbars.md` › Best practices (custom corners concentric with the bar).
- **Screenshot:** `01-open-home.png`.
- **Source:** `RootSplitView.swift:629-633`; `FoldingMenu.swift` / `RootSplitView.swift:351` (top padding 8).
- **Fix:** `Circle()` for the background and content shape on touch; top padding 6.

### IPHONE-ICON-CAPSULE-MENU-006 · Low · spacing
- **Element:** icon column.
- **Now:** gaps between icons 4 pt (Library to Replay) and 8 pt (account to gear); across the first divider 16.7 pt, across the second 26.2 pt.
- **Should be:** one gap (4 pt) and both dividers 16.5 pt.
- **Rule:** `theme.md` drift list; ios-design-guidelines 1.5.
- **Screenshot:** `01-open-home.png`.
- **Source:** `RootSplitView.swift:642`, `:667` against `:351`.
- **Fix:** on touch, footer spacing 4 and no `.padding(.vertical, 10)` at its top (keep 6 pt at the bottom).

### IPHONE-ICON-CAPSULE-MENU-007 · Low · colour
- **Element:** account glyph, signed out.
- **Now:** accent `#FB4A62`, the same colour as the selected page, so two items look chosen.
- **Should be:** white 85 % like the gear; accent only for the current page.
- **Rule:** `theme.md` rule 3 (do not colour symbols; line 40).
- **Screenshot:** `03-open-library.png`.
- **Source:** `RootSplitView.swift:860`.
- **Fix:** white in the capsule's badge when signed out.

### IPHONE-ICON-CAPSULE-MENU-008 · Medium · accessibility
- **Element:** all six icons.
- **State:** largest text size.
- **Now:** fixed 15/14 pt glyphs that do not grow, and a long press shows no large-content viewer.
- **Should be:** long press at accessibility sizes shows each icon's large glyph and name, as system bars do.
- **Rule:** `accessibility.md` › Vision, "Support larger text sizes" (text or icons).
- **Screenshot:** `07-open-ax5.png`, `08-longpress-ax5.png`.
- **Source:** `RootSplitView.swift:626`, `:659`.
- **Fix:** `.accessibilityShowsLargeContentViewer { Label(title, systemImage: systemImage) }` on each icon.

### IPHONE-ICON-CAPSULE-MENU-009 · Low · wording
- **Element:** menu button label.
- **Now:** "Expand Sidebar" / "Collapse Sidebar". A touch screen has no sidebar.
- **Should be:** "Open Menu" / "Close Menu".
- **Rule:** `writing.md`: names match what people see.
- **Screenshot:** `01-open-home.png`.
- **Source:** `FoldingMenu.swift:63`.
- **Fix:** change the two strings and their translations.

### IPHONE-ICON-CAPSULE-MENU-010 · Low · icons
- **Element:** capsule glyphs.
- **Now:** pages 15 pt medium (semibold when chosen), gear 14 pt semibold, account badge 28 pt; the top-row buttons use 19 pt semibold.
- **Should be:** one size and weight on touch: 19 pt semibold for all, badge 28 pt.
- **Rule:** ios-design-guidelines 7.10; `theme.md` line 15.
- **Screenshot:** `01-open-home.png`.
- **Source:** `RootSplitView.swift:626`, `:659`.

### IPHONE-ICON-CAPSULE-MENU-011 · Low · interaction
- **Element:** keyboard with the menu open.
- **Steps:** Search, tap the field, open the menu.
- **Now:** the keyboard stays up under the menu.
- **Should be:** opening the menu ends text input.
- **Rule:** `modality.md` / `menus.md`: one thing in focus at a time (reviewer's judgment).
- **Screenshot:** not saved.
- **Source:** `RootSplitView.swift:43-49`.
- **Fix:** resign focus in `setSidebar(expanded: true)`.

### IPHONE-ICON-CAPSULE-MENU-012 · Low · alignment
- **Element:** menu capsule against the other left-edge and top-row pieces.
- **Now:** capsule x 10.3–65.8 pt (56 pt); the small player pill under it on a scrolled page is about x 12.5–63.7 pt (51 pt). The top row is 10 pt from the left edge and 12 pt from the right.
- **Should be:** one edge (12 pt) and one width (56 pt) for both.
- **Rule:** `layout.md` › Visual hierarchy (alignment).
- **Screenshot:** `06-open-scrolled.png`.
- **Source:** `FoldingMenu.swift:48`; `RootSplitView.swift:413`.

## Bugs

1. **Low · account button leaves the menu open.** Steps: open the menu, tap Sign In, tap Cancel. Expected: menu closed, as after Settings. Actual: still open. `RootSplitView.swift:643`. Likely cause: `openAccount` does not call `closeSidebarOverPage()` (may be wanted for the signed-in account list).
2. **Low · a drag beside the open menu does nothing.** Steps: open the menu, drag up on the page. Expected: menu closes, or the page scrolls. Actual: neither. `RootSplitView.swift:340-345`. Likely cause: the invisible layer handles only taps.

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.
