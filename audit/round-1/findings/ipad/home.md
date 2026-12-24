# iPad, Round 1: Home (code-only, INCOMPLETE)

**Verdict: not PASS. Not scored.** The screen was never seen or used.

## What blocked the run (second attempt, 2026-12-24)
`attach` on 729224B4-2BEE-4E66-AA5A-C135B0CF962A was refused: "The user has not granted Claude access to
"KresAudit ipad-a (iOS 27.3)"... nobody answered". The simulator tool forbids driving or capturing the device another
way after that. This attempt ran no `simctl` command, so it booted, installed, changed and shut down nothing.
No screenshots exist.

**To finish:** allow "KresAudit ipad-a" in Desktop's simulator panel, then run this screen again.

An earlier attempt was blocked the same way. By its own account it used `simctl` to boot, launch and take one
screenshot alongside its first refusal, deleted the screenshot unviewed, and shut the simulator down.

## Checklist
| Item | Score | Evidence |
|---|---|---|
| theme | not scored | code only, see 003, 004 |
| layout | not scored | code only, see 002 |
| hierarchy | not scored | not seen |
| type | not scored | code only, see 006 |
| consistency | not scored | code only, see 002 |
| feedback | not scored | not used |
| accessibility | not scored | code only, see 001, 005 |
| motion | not scored | not seen |
| Apple design | not scored | code only, see 003, 007 |

## Controls
None used. Not executed: Refresh, pull to refresh, Sign In, the list/grid picker, cards, song rows, row menus, context
menus, paging arrows, Try Again.

## Findings (all code-only, none confirmed on screen)
Paths are under `Sources/KresUI/`.

| ID | Severity | Category | Element and state | Now | Should be | Rule | Source | Fix |
|---|---|---|---|---|---|---|---|---|
| IPAD-HOME-001 | Medium | accessibility | List/grid picker, all sizes | No `accessibilityLabel`; the buttons are symbol-only (`list.bullet`, `square.grid.2x2`) | Labels "List" and "Grid" | `iconHelp` comment, Theme/RustGlassEngine.swift:765; accessibility.md | Shared/Screens/HomeAndExploreViews.swift:278-297 | Add `.iconHelp("List")` and `.iconHelp("Grid")` |
| IPAD-HOME-002 | Low | layout | Loading skeleton, regular width | 160 pt squares; loaded cards are 200 pt, so the page shifts on load | `TouchDesign.coverSide(isWide:)` | theme.md, consistency with loaded state | HomeAndExploreViews.swift:147-158; Theme/TouchDesign.swift:28 | Size the skeleton from `coverSide` and the size class |
| IPAD-HOME-003 | Medium | glass | List/grid picker | Glass capsule inside the scrolling content | Solid fill (`RushTheme.insetFill`) | theme.md "Content is solid. Glass is for controls that float above it"; materials.md | HomeAndExploreViews.swift:266-276 | Replace `rushChromeGlass` with a fill |
| IPAD-HOME-004 | Low | glass | Pull-to-refresh pill with no song playing | `.clear` glass under text, over ordinary content, no dimming | `.regular` | theme.md Apple rule 2 | Shared/Components/GesturePrimitives.swift:272 | Always use `.regular` |
| IPAD-HOME-005 | Medium | target size | List/grid picker | Buttons drawn 28 x 24 pt, 2 pt apart: centres 30 pt apart, so the two 44 pt finger areas overlap by about 14 pt | Centres at least 44 pt apart | theme.md "Finger area 44 pt on touch"; accessibility.md | HomeAndExploreViews.swift:270, 291-294 | Widen each segment to 44 pt |
| IPAD-HOME-006 | Low | type | List/grid picker icons, large text | Fixed `.system(size: 12)` does not follow text size | `.kres(12, weight: .semibold)` | theme.md Type row | HomeAndExploreViews.swift:285 | Use `.kres` |
| IPAD-HOME-007 | Medium | keyboard | Home with a hardware keyboard | No `.commands` or Refresh shortcut in the iPad app; the only command menu is in the Mac app | Command-R refreshes, and shortcuts show in the Command-hold list | keyboards.md; Mac/RushApp.swift:38 is the reference | Shared/Screens/HomeAndExploreViews.swift:24 | Add `.keyboardShortcut("r")` to Refresh |
| IPAD-HOME-008 | Low | accessibility | Paging arrows, pointer hover | Symbol-only buttons with no label | "Previous" and "Next" | `iconHelp` comment, RustGlassEngine.swift:765 | HomeAndExploreViews.swift:385-393 | Add `.iconHelp` |
| IPAD-HOME-009 | Low | wording | Sign-in banner | "Sign in to sync your library and brand channels." | "Sign in to see your library and channels." | ux-copy: plain words | HomeAndExploreViews.swift:120 | Reword |

Pointer hover (code-only): cards scale 1.03 with a play button, song rows highlight, paging arrows appear when a shelf
has more than 3 items. Contrast (computed from tokens, not sampled): `#8E8E93` on `#161619` is about 5.5:1.

## Bugs (code-only, not reproduced)
- Low. Steps: with Home loaded, go offline, press Refresh. Expected: an error. Actual by code: nothing changes and no
  message appears. `State/AppState.swift:1013`. Likely cause: `try?` drops the error.

## Not tested
Everything on screen: portrait, landscape, resized window (whether the simulator allows it is unknown), largest text,
Reduce Motion, Reduce Transparency, Increase Contrast, light mode, real hover and keyboard, signed-in state, other iPad
and iPhone sizes, frame rate (needs device check).

Source lines for the findings were re-read in this attempt.

Skills called: design:design-critique, design:accessibility-review, design:ux-copy, ipados-design-guidelines,
design:design-system, apple-design, apple-liquid-glass, liquid-glass.

Not done from the brief: the Apple HIG component pages were only searched for headings and key lines, not read in
full, so the page names in the Rule column are pointers, not checked quotes.
