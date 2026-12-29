---
type: query
title: "Research: Third-Party Liquid Glass Reference and Backport Libraries"
created: 2026-12-24
origin: deep-research
tags: [research]
---

# Research: Third-Party Liquid Glass Reference and Backport Libraries

# Third-Party Liquid Glass Reference and Backport Libraries

An overview of open-source projects, reference libraries, and backports that replicate or interface with Apple's **Liquid Glass** design system across various platforms, with a primary focus on iOS and Swift implementations.

## Overview of Open-Source Liquid Glass Projects

Open-source repositories across GitHub provide varying approaches to rendering real-time glass refraction, chromatic dispersion, and frosted surfaces without relying entirely on native OS primitives. 

| Project | Platform | Stars | License | Last Push | Rendering Approach |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ybouane/liquidglass` [1] | Plain JavaScript | 733 | None | Sep 2026 | WebGL over an HTML-to-image snapshot [1] |
| `Meridius-Labs/electron-liquid-glass` [1] | Electron on macOS | 596 | MIT | Dec 2025 | Apple's native glass [1] |
| `Glass-HQ/liquid-glass` [1] | Web, React, Electron | 571 | MIT | Dec 2026 | WebGL2 in a background worker [1] |
| `DnV1eX/LiquidGlassKit` [1, 2] | iOS 13–18 (UIKit) | 497 | None | Jan 2026 | Metal shaders with zero-copy IOSurface bridges [1, 2] |
| `QWEA0/Liquid-Glass-Android` [1] | Android Views | 413 | MIT | Dec 2026 | SDF refraction and AGSL on Android 13+ [1] |
| `BarredEwe/LiquidGlass` [8, 9] | iOS / SwiftUI & UIKit | 205 | None [9] | ~11 mos ago [9] | Real-time `MTLTexture` background snapshot with lazy redraw [8] |

---

## iOS Backport and SwiftUI Integration Libraries

### 1. LiquidGlassKit (`DnV1eX/LiquidGlassKit`)
`LiquidGlassKit` is a comprehensive backport designed to bring Apple's Liquid Glass system to iOS 13 through 18, while also providing advanced customisation layers for newer OS versions [2, 3].

* **API Parity & Factory Methods:** Features protocol abstractions (such as `AnySwitch` aligning `UISwitch` and custom `LiquidGlassSwitch`) and factory initializers that seamlessly dispatch to native OS components on modern iOS iterations while falling back to custom implementations on older releases [2, 3].
* **Rendering Architecture:** Implements a Metal-backed core rendering engine (`LiquidGlassView`) that computes refraction (simulating light bending), chromatic dispersion (prismatic edge color separation), Fresnel reflections, glare highlights, and smooth multi-rectangle shape merging [3].
* **Performance Optimization:** Leverages zero-copy techniques via `IOSurface` to bridge textures directly into the Metal pipeline, minimizing memory overhead and maintaining steady frame rates [2].

### 2. LiquidGlass (`BarredEwe/LiquidGlass`)
Maintained by BarredEwe, Maksim Grishutin, and contributors, `LiquidGlass` provides real-time frosted glass and liquid-like refraction for SwiftUI and UIKit views [8, 9].

* **Automatic Background Capture:** Drops in via modifiers like `.liquidGlassBackground(cornerRadius:)` without requiring manual snapshot boilerplate [8].
* **Battery-Friendly Pipeline:** Keeps its internal `MTKView` paused until content updates occur, utilizing lazy redraws and reduced-scale snapshots (e.g., 0.8×) to conserve memory and GPU cycles [8].
* **Update Modes:** Supports `.continuous`, `.once`, and `.manual` update strategies via its `updateMode` parameter [8].

---

## Complementary UI Frameworks: LNPopupUI

When building complex media or application dashboards that utilize modern modal and mini-player layouts (such as those found in [[apple]]'s Music and Podcasts applications), developers frequently pair glass surfaces with navigation wrappers like `LNPopupUI` [4, 5, 7].

* **Overview:** Developed by LeoNatan, `LNPopupUI` is a SwiftUI wrapper over the `LNPopupController` framework, enabling view controllers and SwiftUI views to dock collapsible mini-player popup bars to containers like `TabView` or `NavigationStack` [5, 6, 7].
* **Features:** Supports swipe-to-dismiss interactions, customizable popup bar titles/images, dynamic placement environments (`@Environment(\.popupBarPlacement)`), and automatic minimization behaviors on scroll [5, 7].

---

## Gaps and Contradictions
* **Licensing Clarity:** Several prominent repositories (including `DnV1eX/LiquidGlassKit` and `BarredEwe/LiquidGlass`) currently lack explicit open-source license files in their main branches, which may restrict commercial integration [1, 9].
* **Ecosystem Terminology:** The introduction of "iOS 26" references in early 2026 community specifications reflects futuristic version-number mocking or placeholder nomenclature used by open-source maintainers targeting hypothetical future Apple releases [2, 3, 7].

## Suggested Additional Sources
* Official Apple developer documentation regarding Metal performance shaders and `IOSurface` zero-copy rendering.
* Comparative benchmarks measuring thermal throttling and battery consumption between live Metal shader snapshots and native UIVisualEffect views.

## References

1. [Liquid Glass on GitHub: open-source projects compared](https://liquidglassdesign.com/blog/liquid-glass-github) — liquidglassdesign.com
2. [GitHub - DnV1eX/LiquidGlassKit: Backport of Apple’s Liquid Glass system for iOS 13–18 with native API parity. Includes a reimplementation for iOS 26+ that unlocks advanced customization beyond the native system's limits. · GitHub](https://github.com/DnV1eX/LiquidGlassKit) — github.com
3. [LiquidGlassKit/README.md at master · DnV1eX/LiquidGlassKit · GitHub](https://github.com/DnV1eX/LiquidGlassKit/blob/master/README.md) — github.com
4. [LNPopupUI — SwiftUI library reproducing the Apple Music…](https://vibing.inc/library/lnpopupui-vg-1407) — vibing.inc
5. [LNPopupUI - Swift Package Registry](https://swiftpackageregistry.com/LeoNatan/LNPopupUI) — swiftpackageregistry.com
6. [LNPopupUI: A SwiftUI library for presenting… | github.day](https://github.day/resources/lnpopupui) — github.day
7. [GitHub - LeoNatan/LNPopupUI: A SwiftUI library for presenting views as popups, much like the Apple Music and Podcasts apps. · GitHub](https://github.com/LeoNatan/LNPopupUI) — github.com
8. [GitHub - BarredEwe/LiquidGlass: Real‑time frosted glass and liquid‑like refraction for any SwiftUI view – no screenshots, no boilerplate. · GitHub](https://github.com/BarredEwe/LiquidGlass) — github.com
9. [LiquidGlass – Swift Package Index](https://swiftpackageindex.com/BarredEwe/LiquidGlass) — swiftpackageindex.com
