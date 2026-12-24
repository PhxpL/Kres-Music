# Icon capsule menu, iPhone, Round 1

**Result: FAIL.** Lowest score 2 (accessibility). Eight items are below 4.

- Small: `KresAudit small2`, 375 x 667 pt, 2x. Large: `KresAudit large2`, 440 x 956 pt, 3x. Signed out, build `r1.app`.
- Frames are in points, converted from the accessibility tree and from screenshots. Colours are sampled from screenshots.
- Screenshots: `audit/round-1/screenshots/iphone/icon-capsule-menu/`. Paths in the "Screenshot" lines are relative to it.
- `Root` = `Sources/KresUI/Shared/RootSplitView.swift`, `Menu` = `Sources/KresUI/Shared/Components/FoldingMenu.swift`.
- The capsule itself, its place and the absence of written names are the user's design and are not judged.

## Checklist

| Item | Score | Evidence |
|---|---|---|
| Theme match | 3 | The accent follows the cover, but the capsule is `#0D0D0E`, not the glass of its own button (`#2B2B2D`) or the theme's `#161619` |
| Layout | 3 | Every target is 44 x 44 pt, but on the small phone the capsule ends 30 pt inside the small player |
| Hierarchy | 4 | Home first, then the library, then account and settings, split by two dividers |
| Typography | 4 | No text in the menu; the symbols are Medium or Semibold, never light |
| Consistency | 3 | Selection, press style and symbol size differ from the Settings strip and inside the menu itself |
| Feedback | 4 | Every item reacts to a press, and the current page is marked |
| States | 3 | Selected is drawn, but not exposed; the signed-out account item is accent-coloured like the selected item |
| Usability | 4 | Opens and closes by button, by a touch beside it and by swipe; three quick taps ended in the right state |
| Accessibility | 2 | No Selected trait, symbols stay 15 pt at the largest text size, and there is no large content viewer |
| Responsive | 3 | Good on the large phone (215 pt free above the small player); overlaps on the small one |
| Copy | 3 | The button is called "Expand Sidebar", and there is no sidebar on iPhone |
| Motion and performance | 4 | Drops out of the button in about 0.3 s; with Reduce Motion it only fades, about 0.15 s. Frame rate: needs device check |
| Liquid Glass and Apple design | 3 | Glass over glass on the small phone; a 72 % black fill hides the material; the selected corner nearly touches the rim |

## Controls used

| Control | Result |
|---|---|
| Menu button, open and close | Works on both phones. 56 x 56 pt. Three taps in a row on small: ended open, as expected |
| Home | Opens Home, menu closes (small) |
| Library | Opens Library, menu closes (both) |
| Liked Music | Opens the signed-out Liked Music page, menu closes (small) |
| Replay | Opens Replay, menu closes (small) |
| Sign In (account) | Opens the sign-in sheet. Closed with Cancel, nothing typed. The menu is still open behind it, see bug 2 (small) |
| Settings | Opens Settings, menu closes (small) |
| Explore, menu open | Opens Explore, menu closes (small) |
| Search, menu open | Opens Search, menu closes (small) |
| Back, menu open on a playlist | Goes back to Home, menu closes (large) |
| Touch beside the menu | Closes it; the row under the finger did not open (small) |
| Swipe left, menu open | Closes it (small) |
| Swipe right from the left edge area (x = 20 pt) | Opens it (small) |
| Vertical swipe beside the open menu | The page does not scroll and the menu stays open (small) |
| Press and hold on Library, then slide off | Symbol dims from `#CACACA` to `#9B9B9C`, no action on release outside, no name shown (small) |
| Menu opened with the keyboard up | Keyboard stays; it covers part of the menu on small, see bug 1. Clear of it on large |

Modes, both phones: largest text, Increase Contrast, Reduce Transparency with Reduce Motion, system light and dark.
Light and dark look the same, as intended. All settings were put back.

**Not executed**
- Not tested: signed-in state (avatar, account list, channel name as the label).
- The "See what's new" update item: it needs a newer release to exist.
- VoiceOver itself. The page behind the open menu is still in the inspected tree, but that tree also lists elements the
  code hides from VoiceOver (the tucked-away Explore button), so it proves nothing. Needs a VoiceOver check.
- Haptics and frame rate: needs device check.
- Right-to-left languages, and a menu taller than the screen: not reached.

## Findings

### IPHONE-ICON-CAPSULE-MENU-001, high, accessibility
- **Element:** Home, Library, Liked Music, Replay. Both phones, every mode.
- **Steps:** open Library, open the menu, read the accessibility tree.
- **Now:** the current page is `Button "Library"` with no Selected trait. It is marked by colour only.
- **Should be:** the `.isSelected` trait on the current page. Explore and Search beside it have it (`Root:403`), and so do the
  pages of the Settings strip (`SettingsView.swift:234`).
- **Rule:** Apple, Accessibility, Vision: "Convey information with more than color alone."
- **Screenshot:** `small-replay-open.png`
- **Source:** `Root:636-638`
- **Fix:** add `.accessibilityAddTraits(isSelected ? .isSelected : [])` to `sidebarNavButton`.

### IPHONE-ICON-CAPSULE-MENU-002, high, accessibility
- **Element:** all symbols of the menu. Both phones, text size accessibility-extra-extra-extra-large.
- **Steps:** set the largest text size, open the menu.
- **Now:** the symbols are fixed at 15, 14 and 13.4 pt and do not grow, while the page's text does. A long press shows nothing.
  There is no large content viewer anywhere in `Sources`. In a menu without written names, low vision has no help.
- **Should be:** symbols that grow within the 44 pt targets (15 pt to about 22 pt), and the large content viewer with the item's
  name on a long press at accessibility sizes.
- **Rule:** Apple, Accessibility, Vision: "Support larger text sizes ... your text or icons".
- **Screenshot:** `small-largest-text.png`, `large-largest-text.png`
- **Source:** `Root:626`, `Root:659`, `Root:644`, `Menu:55`
- **Fix:** scale the symbol size with `@ScaledMetric` and cap it at 22 pt. Read it outside `.chromeTextSize()` (`Root:129`), which stops
  growth at xLarge. Add `.accessibilityShowsLargeContentViewer { Label(title, systemImage: systemImage) }` to each item.

### IPHONE-ICON-CAPSULE-MENU-003, high, layout and glass
- **Element:** open capsule over the small player. Small phone, page scrolled down.
- **Steps:** Explore, scroll down until the player is a small pill, open the menu.
- **Now:** the capsule ends at y = 426.5 pt and the pill starts at y = 397 pt: a 29.5 pt overlap. The capsule cuts through the round
  cover of the player. Both are glass, 56 and 52 pt wide, and read as one broken column.
- **Should be:** no overlap. At least 10 pt between them, which is the menu's own gap (`Menu:7`).
- **Rule:** `theme.md` Apple rule 1: "No glass on glass."
- **Screenshot:** `small-explore-scrolled-open.png`
- **Source:** `Root:124-132` (drawn over the player on purpose), `Menu:29` (free height ignores the player)
- **Fix:** while the menu is open and would reach the pill, fade the pill out with the menu's own spring and bring it back on close.
  Limiting the capsule's height instead would hide Settings behind a scroll.

### IPHONE-ICON-CAPSULE-MENU-004, medium, glass and colour
- **Element:** the capsule's surface. Both phones; worst with Reduce Transparency and while a song plays.
- **Steps:** open the menu on Home; repeat with Reduce Transparency; repeat with a song playing.
- **Now:** a black fill at 72 % lies on the glass.
  - Normal: `#0D0D0E` on the page's `#0B0B0D`, 1.01:1. Its own button is `#2B2B2D`.
  - Reduce Transparency: `#050506`, darker than the page it floats over. Its button is the correct `#161619`.
  - Song playing: the buttons and the player take the cover's colour; the capsule stays black.
- **Should be:** the same surface as the button it drops from. With Reduce Transparency exactly `#161619` (`elevatedSurface`).
- **Rule:** `theme.md` Brand identity: card, row, panel `#161619`; `theme.md` Apple rule 9.
- **Screenshot:** `small-home-open.png`, `small-reduce-transparency-motion.png`, `small-playing-open.png`
- **Source:** `Menu:41`
- **Fix:** no black fill when Reduce Transparency is on. Otherwise replace it with `RushTheme.elevatedSurface` at about 0.72, so page words stay
  as quiet as now and the capsule still rises from the page. Measure the symbols again afterwards; they have room (9:1 or more).

### IPHONE-ICON-CAPSULE-MENU-005, medium, consistency and colour
- **Element:** the selected item, and the signed-out account item. Both phones.
- **Steps:** open the menu on Home, then open Settings and compare the two strips.
- **Now:** the menu draws an accent symbol on accent at 20 %: `#FB4A62` on `#3E1B20`, 4.53:1. With an orange cover it falls to
  `#C37249` on `#39261C`, 3.97:1. The Settings strip draws the `onAccent` colour on accent at 85 %. The account symbol is also accent-coloured,
  so two items look active.
- **Should be:** one selection style: `onAccent` symbol on `accent.opacity(0.85)`. The account symbol in the same white as the others.
- **Rule:** `theme.md` Apple rule 3: colour the background of one or two primary actions, not symbols.
- **Screenshot:** `small-home-open.png`, `small-playing-open.png`
- **Source:** `Root:627-632`, `Root:860`; reference `SettingsView.swift:226-229`
- **Fix:** use the Settings strip's two values in the collapsed branch on touch, and white 78 % for the signed-out account symbol there.

### IPHONE-ICON-CAPSULE-MENU-006, medium, corners
- **Element:** background of the selected item. Both phones, clearest on Home, the first item.
- **Steps:** open the menu on Home and look at the top corners of the red square.
- **Now:** radius 10 inside a capsule of radius 28. The space to the rim is 6 pt at the sides and 8 pt at the top, but about 2.4 pt at the corners.
- **Should be:** radius 22 (28 minus the 6 pt inset), which is a circle at 44 pt.
- **Rule:** `theme.md` Apple rule 5: "Custom corners are concentric with their container."
- **Screenshot:** `small-home-open.png`
- **Source:** `Root:629-633`
- **Fix:** on touch use `Circle()` for the background and for the content shape. The Mac's sidebar can keep 10.

### IPHONE-ICON-CAPSULE-MENU-007, medium, copy
- **Element:** the menu button's spoken name. Both phones.
- **Steps:** read the button's label with the menu closed, then open.
- **Now:** "Expand Sidebar" and "Collapse Sidebar".
- **Should be:** "Open Menu" and "Close Menu". The iPhone has no sidebar and nothing expands.
- **Rule:** Apple, VoiceOver, Descriptions: "Provide alternative labels for all key interface elements."
- **Screenshot:** `small-home-open.png` (the label itself is only in the accessibility tree)
- **Source:** `Menu:63`
- **Fix:** change the two strings there and add their translations. Keep the Mac's strings in `Root:145`.

### IPHONE-ICON-CAPSULE-MENU-008, low, consistency
- **Element:** symbols and press reaction inside the menu. Both phones.
- **Steps:** open the menu and compare the items; hold one down.
- **Now:** pages are 15 pt Medium at white 78 % with the system's dimming on press. Settings is 14 pt Semibold at white 85 %, and it and the account
  item use the app's press style (scale 0.97, opacity 0.92). Items are 48 pt apart in the library and 52 pt apart in the footer.
- **Should be:** one size, weight and white for all (15 pt Medium, 78 %), `RushPressStyle` on all, 48 pt apart everywhere.
- **Rule:** `theme.md` Brand identity, Press: scale 0.97; Apple, Icons, Best practices: "Maintain visual consistency across all interface icons".
- **Screenshot:** `small-home-open.png`
- **Source:** `Root:626-627`, `Root:636`, `Root:642`, `Root:659-660`
- **Fix:** on touch, `.buttonStyle(RushPressStyle())` in `sidebarNavButton`, and the page items' font, white and spacing 4 in `compactSidebarFooter`.

## Bugs

### 1. Medium: the keyboard covers the end of the menu on a small iPhone
- **Steps:** small phone, Search, touch the search field, touch the menu button.
- **Expected:** the keyboard goes away and the whole menu can be used.
- **Actual:** the keyboard stays. It starts at y = 407 pt, over the last 19 pt of the capsule and the last 10 pt of the Settings target
  (373 to 417 pt). On the large phone the keyboard stays too, but does not reach the menu.
- **Source:** `Root:43-49`
- **Likely cause:** `setSidebar(expanded:)` does not end editing, and `Root:134` lets the keyboard lie over the layout.
- **Screenshot:** `small-keyboard-open.png`

### 2. Low: the menu stays open after the sign-in sheet
- **Steps:** open the menu, touch Sign In, touch Cancel.
- **Expected:** the menu is closed, as after every other item.
- **Actual:** the menu is still open over the page and needs one more touch.
- **Source:** `Root:643`, `Root:837-843`
- **Likely cause:** `openAccount` does not call `closeSidebarOverPage()`; Settings does (`Root:655`). The account list of a signed-in user is
  anchored to this button (`Root:652`), so close the menu only on the signed-out path.
- **Screenshot:** `small-after-signin-cancel.png`

## Skills called

Skills called: `design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ios-design-guidelines`, `apple-liquid-glass`
