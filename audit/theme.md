# KresMusic design standard for this audit

Taken from the code and from Apple's current pages on 2026-12-24. `T` = `Sources/KresUI/Shared/Theme/`.
No separate theme document was found in the repository, in untracked files or in the two other worktrees.

## Brand identity (project rules win)
| Role | Value | Source |
|---|---|---|
| Page base | `#0B0B0D` `baseBackground` | T/RushTheme.swift:10 |
| Card, row, panel | `#161619` `elevatedSurface` | T/RushTheme.swift:13 |
| Inset, zebra | white 6 %, 3 % | T/RushTheme.swift:16, :19 |
| Hairline | 0.5 pt, white 12 %, strong 18 % | T/RushTheme.swift:22, :25, :41 |
| Text | white, `#8E8E93` | T/RushTheme.swift:29-30 |
| Accent | `#FB4A62`, or the accent of the cover | T/RushTheme.swift:33, T/ArtworkPalette.swift:6 |
| Text on accent | white or black, whichever reads better | T/ArtworkPalette.swift:16 |
| Destructive | `#FF453A` | T/RushTheme.swift:36 |
| Metrics | gutter 24, sidebar 224 / 60, side panel 356 | T/RushTheme.swift:40-44 |
| Type | `.kres`: exact size on Mac, text style on touch; Regular to Heavy | T/RushTheme.swift:46-61, T/TouchDesign.swift:31 |
| Motion | `RushMotion` ui 0.38/0.86, momentum 0.38/0.82, press 0.24/0.78, hover 0.22/1.0 | T/RushTheme.swift:66-92 |
| Press | scale 0.97 on pages and cards | T/RushTheme.swift:97 |
| Buttons | capsule, circle for icons; accent only for the main action | T/RushButtonStyle.swift:3-28 |
| Finger area | 44 pt on touch, drawing may be smaller | T/TouchDesign.swift:26-57 |

- Content is solid. Glass is for controls that float above it: CONTRIBUTING.md:31, T/RushTheme.swift:5.
- Inside a glass panel buttons are fills, not more glass: T/RustGlassEngine.swift:398.
- Dark only. No light theme. No new gradients.
- The Mac is the reference; a difference not listed in the spec is a finding:
  docs/superpowers/specs/2026-12-23-mobile-apps-design.md:117.
- iPhone upright; iPad is the iPhone layout, wider: same file :121-129, :161-166.
- **Newer than the spec (user's drawings, 2026-12-23/24), so not findings:** no side strip on touch, a round
  three-line button top left that drops a capsule of icons; Explore and Search as round buttons top right; the
  small player pill bottom left; Cover, Lyrics and Queue as three icons at the bottom of the full-screen player.
  Layout changes come from the user's own pictures.

## Apple rules applied
Read live on 2026-12-24 from developer.apple.com/design/human-interface-guidelines/. Last changed: materials
2025-09-09, motion 2025-09-09, color 2025-12-16, layout 2026-09-09. Also
developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass.
Where the local copies in `.claude/skills/apple-design/references/hig/` differ, the live page wins.

1. Glass only on the control and navigation layer, sparingly. No glass on glass. (materials, adopting)
2. Regular for text-heavy surfaces; clear only over rich media, consider 35 % dimming. (materials)
3. Colour the background of one or two primary actions, not symbols or many controls. (color, buttons)
4. A scroll edge effect under floating bars, not a painted band. (layout, adopting)
5. Custom corners are concentric with their container. (toolbars, adopting)
6. Text 17/11 pt touch, 13/10 pt Mac (default/minimum). Controls 44/28 pt touch, 28/20 pt Mac. (typography, accessibility)
7. Contrast 4.5:1 up to 17 pt, 3:1 from 18 pt or bold. (accessibility)
8. Motion is brief, cancellable and optional. (motion)
9. Must hold with Reduce Transparency, Increase Contrast, Reduce Motion and both ends of the glass setting. (adopting)
10. Standard components first; do not mix text and icons in one group; top menu items match swipe actions. (adopting)

## Drift measured before Round 1
- **Corners:** 19 radius values. 10 (31), 14 (16), 12 (15), 8 (8), 7 (6), then 14 rarer ones. No tokens.
  Not `.continuous`: YouTubeLoginSheet.swift:143, :244, :336 and FloatingGlassPlayerBar.swift:223 (`.circular`).
- **White opacities:** about 40 values for text and fills, where the theme names four.
- **Shadows:** 11 different black opacities outside the glass engine.
- **Springs:** 8 hand-written springs outside `RushMotion`, plus `.easeInOut` in SettingsPages, ArtworkImage and KaraokeView.
- **Frame rate:** `CADisableMinimumFrameDurationOnPhone` is missing from the iOS Info.plist (Apps/iOS/project.yml).

## Proposed tokens (Round 1, adjust after measuring)
`RushRadius`: small 8, row 10, card 12, panel 20, all `.continuous`; nested = outer minus padding.
`RushShadow`: contact, raised, floating.
