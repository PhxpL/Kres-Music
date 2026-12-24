# iPad, Explore, Round 1

**Verdict: NOT PASSED (not verified).** The screen was never seen. Every finding below is **code-only**.

## Why code-only
The request for Simulator access to `KresAudit ipad-b` (E4287CE4-A262-465B-822F-E23D8D6D90DC) got no answer. A second
try, `attach`, was refused because access was not granted. The simulator tool forbids driving or capturing a refused
device another way, so none was done. Before the first request I booted the simulator with `simctl`, installed
`r1.app` and launched it. I also read appearance (light), text size (large) and Increase Contrast (disabled), and
changed none of them. The simulator is now shut down. No screenshots exist.

To finish: allow the device in Desktop's simulator panel and run this review again.

## Checklist
No item is scored: each needs the screen. The structured report carries 0 for "not scored".

| Item | Score | Evidence |
|---|---|---|
| Theme | not scored | Code uses `RushTheme` gutter, surfaces and hairline; not seen |
| Layout | not scored | IPAD-EXPLORE-001 (code) |
| Hierarchy | not scored | Not seen |
| Type | not scored | Not seen |
| Consistency | not scored | IPAD-EXPLORE-001 (code) |
| Feedback | not scored | IPAD-EXPLORE-002, BUG (silent refresh failure) |
| Accessibility | not scored | IPAD-EXPLORE-004, 005 (code) |
| Motion | not scored | Not seen |
| Apple design | not scored | Not seen |

## Controls
None was used. Found in code (`Shared/Screens/HomeAndExploreViews.swift`), not executed: Refresh button (:24), pull
to refresh (:14), cover cards (tap, context menu, hover), sideways shelves and their pointer paging arrows, and the
shared top buttons, menu button and player pill.

## Findings (all code-only)

### IPAD-EXPLORE-001: loading placeholders are smaller than the cards they stand for
- Severity: Medium. Category: layout / consistency. Element: loading skeleton. State: loading, full-width iPad (regular).
- Steps: open Explore before its rows have loaded.
- Now: placeholder covers are 160 × 160 pt. Should be: 200 pt in regular width (`TouchDesign.coverSide`, `Shared/Theme/TouchDesign.swift:22-23`), so the page does not jump when content arrives.
- Rule: `theme.md` "Metrics" and consistency; Apple `loading.md` (placeholders show where content will appear; judgment on size).
- Source: `Shared/Screens/HomeAndExploreViews.swift:154`. Screenshot: none.
- Fix: use `TouchDesign.coverSide(isWide: sizeClass == .regular)` for the placeholder covers.

### IPAD-EXPLORE-002: the first load says "Refreshing…"
- Severity: Low. Category: wording. Element: status capsule. State: first load.
- Steps: open Explore for the first time.
- Now: `isRefreshing` is `isLoading`, so the capsule reads "Refreshing…" above the placeholders, although nothing has loaded yet. Should be: "Loading…" while there are no rows, or no capsule over the skeleton.
- Rule: `ux-copy` loading states (judgment).
- Source: `Shared/Screens/HomeAndExploreViews.swift:14`, `Shared/Components/GesturePrimitives.swift:204,245`. Screenshot: none.
- Fix: show the capsule only when `isLoading && !sections.isEmpty`, or while the user pulls.

### IPAD-EXPLORE-003: the empty state blames the connection and offers no action
- Severity: Low. Category: wording / empty state. Element: "No Content Loaded". State: empty.
- Now: title "No Content Loaded", text "Check your internet connection, then refresh." The only refresh control is the icon at the top of the page. Should be: title "Couldn't Load Explore", same text, and a "Try Again" button inside the empty state, as the Home "load more" failure already has.
- Rule: `ux-copy` empty states; `writing.md`.
- Source: `Shared/Screens/HomeAndExploreViews.swift:42-47`. Screenshot: none.
- Fix: add `actions:` to the `ContentUnavailableView` calling `onRefresh`.

### IPAD-EXPLORE-004: no keyboard shortcut to refresh on iPad
- Severity: Medium. Category: accessibility / input. Element: Explore page with a hardware keyboard.
- Now: the Mac has ⌘R (`Mac/RushApp.swift:38`). No matching command was found for iPad (searched `KresUI` and `Apps/iOS` for `keyboardShortcut`). Should be: ⌘R refreshes the page and is listed in the ⌘-hold overlay.
- Rule: `theme.md` "The Mac is the reference"; iPadOS guidelines 5.1 and 5.2.
- Source: `Shared/Screens/HomeAndExploreViews.swift:24`. Screenshot: none.
- Fix: add `.keyboardShortcut("r", modifiers: .command)` to the Refresh button, or the same command in the iPad scene.

### IPAD-EXPLORE-005: loading placeholders have no accessibility label
- Severity: Low. Category: accessibility. Element: loading skeleton. State: loading.
- Now: the skeleton is bare shapes with no label. The status capsule's "Refreshing…" is the only text. Should be: one element labelled "Loading".
- Rule: `accessibility-review` 4.1.2 (judgment for placeholders).
- Source: `Shared/Screens/HomeAndExploreViews.swift:139`. Screenshot: none.
- Fix: `.accessibilityElement(children: .ignore).accessibilityLabel("Loading")`.

## Pointer (code-only)
Cards lift and show a play glyph on hover (`HomeAndExploreViews.swift:466`). Shelves show paging arrows on hover
(`:364`). Touch users can swipe the shelves. Nothing was tried with a pointer.

## Bugs

### Refresh that fails says nothing
- Severity: Low. Code-only, not reproduced.
- Steps: load Explore, turn the network off, press Refresh.
- Expected: a message that refresh failed. Actual by code: the old rows stay, with no message.
- Source: `State/AppState.swift:1061`. Likely cause: `try?` drops the error. BUG-007 covers Search only.

### Empty state may flash before the first load starts
- Severity: Low. Code-only, not reproduced.
- Steps: open Explore for the first time.
- Expected: placeholders. Actual by code: `sections` is empty and `isLoadingExplore` is false until a task runs, so "No Content Loaded" can draw first. Same pattern as BUG-010, which is logged for Home only.
- Source: `State/AppState.swift:1057-1059`, `Shared/Screens/HomeAndExploreViews.swift:39-47`.

## Not tested
Everything visual and interactive: portrait, landscape, resized or narrowest window (not known whether the simulator
allows it), largest text size, Reduce Motion, Reduce Transparency, Increase Contrast, system light mode, every
control, contrast sampling, frames, corners, glass, motion, frame rate (needs device check), VoiceOver. Signed-in
state. Other screen sizes.

## Skills called
`design:design-critique`, `design:accessibility-review`, `design:ux-copy`, `ipados-design-guidelines`,
`design:design-system`, `apple-design`, `apple-liquid-glass`, `liquid-glass`.

The Apple pages in `.claude/skills/apple-design/references/hig/` were not opened; page citations above are from
memory of the guidelines and are unchecked.
