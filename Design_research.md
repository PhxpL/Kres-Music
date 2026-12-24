# Design research: Apple design language and Liquid Glass

Written 2026-12-24. The layout review at the end comes from reading code and from earlier audit notes. No simulator was used for this review.

**How far each source was checked.** Repositories: stars, license and last push were read from GitHub on 2026-12-24. Code was searched only in the three repositories under "Read the code first". Papers: title and abstract or a search summary, not the full text. Apple's Materials page: the quoted rules were read from the page.

## Short advice

1. **Separate the two layers.** Content is solid. Glass is only for controls and navigation that float above it.
2. **Use the system component before drawing your own.** It brings the material, motion and accessibility settings with it.
3. **Restrain.** One accent, few radii, few materials, one type scale. Most "looks off" problems are inconsistency, not missing effects.
4. **Measure.** 44 pt targets, 4.5:1 text contrast, and the largest text size are checks with a yes or no answer.
5. **Copy one screen a week.** Rebuild an Apple Music screen for practice only, then compare side by side. Do not ship copied assets or layouts.

## Apple's rules that matter most here

From [Materials](https://developer.apple.com/design/human-interface-guidelines/materials):

- "Don't use Liquid Glass in the content layer."
- Use Liquid Glass sparingly on custom controls.
- The clear variant is for rich media. Over bright content, add a dark dimming layer of 35%.
- Use standard materials for structure inside the content layer.

Also read [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass), [Scroll views](https://developer.apple.com/design/human-interface-guidelines/scroll-views) (scroll edge effects) and WWDC25 session [323, Build a SwiftUI app with the new design](https://developer.apple.com/videos/play/wwdc2025/323/).

## Read the code first

| Source | What to take from it |
|---|---|
| [Apple Landmarks sample](https://developer.apple.com/documentation/swiftui/landmarks-building-an-app-with-liquid-glass) | Official: glass containers, morphing badges, background extension, toolbar grouping |
| [Loriage/Minidisc](https://github.com/Loriage/Minidisc) (66 stars, MPL-2.0, active) | A real music app styled after Apple Music. `Views/Main/MainTabView.swift` uses `tabViewBottomAccessory` and `tabBarMinimizeBehavior(.onScrollDown)`. `Views/Main/PlayerContainer.swift` switches glass to `.identity` when the player expands. |
| [mertozseven/LiquidGlassSwiftUI](https://github.com/mertozseven/LiquidGlassSwiftUI) (68 stars, no license) | Smallest example of `GlassEffectContainer` with `glassEffectID` morphing |

The morphing pattern, written for this document:

```swift
@Namespace private var glass

GlassEffectContainer(spacing: 16) {
    VStack(spacing: 8) {
        if isOpen {
            actions.glassEffect().glassEffectID("actions", in: glass)
        }
        toggle.glassEffect(.regular.interactive()).glassEffectID("toggle", in: glass)
    }
}
```

## More projects with code

| Source | Stars | License | Note |
|---|---|---|---|
| [conorluddy/LiquidGlassReference](https://github.com/conorluddy/LiquidGlassReference) | 348 | none | SwiftUI API reference document |
| [sanjaynela/liquid-glass-ios-system](https://github.com/sanjaynela/liquid-glass-ios-system) | 34 | none | Glass design tokens |
| [DnV1eX/LiquidGlassKit](https://github.com/DnV1eX/LiquidGlassKit) | 499 | none | Metal refraction, backport to older iOS |
| [BarredEwe/LiquidGlass](https://github.com/BarredEwe/LiquidGlass) | 205 | none | Frosted and refracting effect for SwiftUI views |
| [LeoNatan/LNPopupUI](https://github.com/LeoNatan/LNPopupUI) | 663 | MIT | Mini player to full player presentation |
| [iDevelopper/PBPopupController](https://github.com/iDevelopper/PBPopupController) | 61 | MIT | Same idea in UIKit |
| [iyinchao/liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio) | 920 | MIT | Web playground that shows the optics |
| [shuding/liquid-glass](https://github.com/shuding/liquid-glass) | 1263 | MIT | SVG displacement, very short |
| [rdev/liquid-glass-react](https://github.com/rdev/liquid-glass-react) | 7004 | MIT | React component |

"none" means no license file, so read it but do not copy code from it.

## Papers

| Paper | Code or data | Why it helps |
|---|---|---|
| [UICrit: Enhancing Automated Design Evaluation with a UI Critique Dataset](https://arxiv.org/abs/2407.08850) (UIST 2024) | [google-research-datasets/uicrit](https://github.com/google-research-datasets/uicrit) | 1,000 mobile screens with human critiques. Read a sample to learn how designers criticize. |
| [UIClip: A Data-driven Model for Assessing User Interface Design](https://arxiv.org/abs/2404.12500) | not confirmed | Scores design quality from a screenshot |
| [Ferret-UI: Grounded Mobile UI Understanding](https://arxiv.org/abs/2404.05719) (Apple) | [ml-ferret](https://github.com/apple/ml-ferret) | How a model reads mobile screens |
| [Aalto Interface Metrics](https://www.researchgate.net/publication/328322553_Aalto_Interface_Metrics_AIM_A_Service_and_Codebase_for_Computational_GUI_Evaluation) | [aalto-ui/aim](https://github.com/aalto-ui/aim) (Python, MIT, last push 2023) | Measures clutter and color from a screenshot |
| [FFitts Law: Modeling Finger Touch with Fitts' Law](https://research.google/pubs/ffitts-law-modeling-finger-touch-with-fitts-law/) (CHI 2013) | none | Why small touch targets fail more than Fitts' law predicts |
| [Transparent Layered User Interfaces](https://www.billbuxton.com/transparency.html) (CHI 1995) | none | Attention cost of translucent layers |
| [An Experimental Evaluation of Transparent Menu Usage](https://www.chi1996.chistatic.hosting.acm.org/proceedings/papers/Harrison/blh_txt.html) (CHI 1996) | none | Text menus stayed usable up to 50% transparency; what is behind matters |
| [Technology and Society Through the Liquid Glass](https://www.diva-portal.org/smash/get/diva2:2082418/FULLTEXT02.pdf) (student thesis) | none | Legibility errors appeared at high transparency, in a static mock-up |

## KresMusic layout review

### Do these first

| # | Finding | Where | Fix |
|---|---|---|---|
| 1 | The small player now sits on the right and covers the "more" buttons of rows under it. This comes from today's move. | `FloatingGlassPlayerBar.swift`, `PlayerBarPosition` | Give scroll content a trailing inset while the pill is shown, or accept the overlap as on the old left side |
| 2 | With no song, the player uses clear glass over text. Apple keeps clear glass for media. The earlier audit measured icons as low as 1.5:1. | `FloatingGlassPlayerBar.swift:208` | Use `.regular` in both states |
| 3 | Text is cut at large text sizes: album, artist, lyrics and full player. | `audit/round-1/findings/iphone/` | Allow two lines, or switch rows to a stacked layout at accessibility sizes |
| 4 | `CADisableMinimumFrameDurationOnPhone` is not set, so custom animation on a ProMotion iPhone is limited to 60 Hz. | `Apps/iOS/project.yml` | Add the key and set it to true, then measure on a real device |
| 5 | Several player controls are under 44 pt, for example the artist link (24 pt) and the sort button (32 pt). | audit notes | Keep the drawing small and enlarge the hit area with `.contentShape(FingerArea())` |

### Consistency

- **Corner radius:** 19 different values are in use. 10, 14 and 12 are the most common. Reduce to four tokens, for example 8, 10, 12 and 20.
- **Non-continuous corners:** `YouTubeLoginSheet.swift:144`, `:251`, `:349`. Add `style: .continuous`.
- **Fixed text sizes:** most `.system(size:)` calls size icons. The fixed-size text left is on share cards, lyrics and karaoke, which scale in their own way, so nothing changes here.
- **Increase Contrast:** only one place reads `colorSchemeContrast`. Reduce Motion and Reduce Transparency are handled much more widely.
- **Scroll edges:** the app uses its own gradient masks (`FadesUnderPlayerBar`, `FadesUnderTopRow`). Try the system `scrollEdgeEffectStyle` on one screen and compare.

### What is already good

- One gate for text size (`.kres`) and one for 44 pt areas (`FingerArea`).
- Glass is mostly on controls, not on rows of content.
- The menu morphs from its button and respects Reduce Motion.
- Side capsule and selected circle are now concentric.

### Not covered

- No new screenshots were taken, so finding 1 rests on the earlier view of the Home screen and on the layout code.
- The audit notes cover 25 iPhone screens and 2 iPad screens. The other iPad screens, 12 iPhone screens and all Mac screens were not audited.
- Signed-in screens and frame rate on a real device were not checked.
