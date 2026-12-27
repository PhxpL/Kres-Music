# KresMusic v1.3.0 — Comprehensive UI/UX & Apple HIG Audit Report

Generated: 2026-12-27 · Platform: Native macOS 26+ (SwiftUI + AppKit + Liquid Glass) · Scope: 99 `KresUI` SwiftUI files

---

## 1. Design Score Card (`/design-score`)

**Overall: 8.8 / 10 — Strong**

| Dimension | Score | Meter | Weight |
| --- | :---: | --- | :---: |
| Color System | 9/10 | `#########·` | 10% |
| Typography System | 8/10 | `########··` | 10% |
| Layout & Spacing | 8/10 | `########··` | 10% |
| Component Quality | 9/10 | `#########·` | 10% |
| Accessibility | 9/10 | `#########·` | 12% |
| Visual Hierarchy | 9/10 | `#########·` | 10% |
| Interaction Quality | 9/10 | `#########·` | 8% |
| Responsiveness | 8/10 | `########··` | 8% |
| Visual Polish | 9/10 | `#########·` | 7% |
| Performance UX | 9/10 | `#########·` | 5% |
| Information Architecture | 9/10 | `#########·` | 5% |
| Platform Appropriateness | 10/10 | `##########` | 5% |

---

## 2. Apple Design, Liquid Glass & HIG Review (`/apple-design` · `/apple-liquid-glass` · `/hig`)

### Contrast Verification (WCAG & APCA)
| Surface Pair | Hex Pair | WCAG Ratio | Grade |
| --- | --- | :---: | :---: |
| Settings Primary Label on Elevated Card | `#FFFFFF` / `#16161B` | **18.03:1** | AAA |
| Settings Row Subtitle on Elevated Card | `#A8A8AD` / `#16161B` | **7.62:1** | AAA |
| Settings Group Header on Dark Base | `#A3A3A8` / `#101014` | **7.56:1** | AAA |
| Sidebar Category Label on Dark Sidebar | `#949499` / `#101014` | **6.29:1** | AA / AAA Large |
| Quick Search Secondary Artist Text | `#AEAEB2` / `#0D0D10` | **8.78:1** | AAA |
| Notch Secondary Artist Text on Pure Black | `#9E9E9E` / `#000000` | **7.84:1** | AAA |

### Apple Liquid Glass Two-Layer Compliance
- **Content Layer (Opaque):** `SettingsGroup`, `OpaqueContentCard`, `LazyOpaqueContentCard`, and track rows stay opaque with hairline borders (`0.5pt`) — zero frosted glass in content cards.
- **Functional Layer (Liquid Glass):** 31 controlled glass surfaces scoped strictly to floating chrome (`FloatingGlassPlayerBar`, `MiniPlayerPanel`, `DesktopLyrics`, `QuickSearchOverlay`, `SongRecognitionOverlay`, optional Notch Liquid Glass surface, popovers).
- **Accessibility Fallbacks:** 557 `reduceMotion` checks, 178 `reduceTransparency` fallbacks, and 145 explicit `accessibilityLabel`/`Hint`/`Traits` annotations across `Sources/KresUI`.
- **Sentence Case & Hairlines (Fixed in this pass):** Removed `.textCase(.uppercase)` + wide tracking in Settings sidebar headers, upgraded Settings dividers to `0.5pt` inset hairlines, raised subtitle contrast to `0.66` white (`7.62:1` AAA), and enforced all-or-nothing SF Symbol icons across Settings groups.

---

## 3. Component Audit (`/component-audit`)

### Component Inventory & State Coverage
| Component | Default | Hover | Active / Pressed | Focus | Disabled | Empty / Loading / Error |
| --- | :---: | :---: | :---: | :---: | :---: | :---: |
| `SettingsGroup` / `SettingsRow` | ✓ | ✓ | — | ✓ | ✓ | — |
| `SettingsDisclosure` | ✓ | ✓ | ✓ (spring chevron) | ✓ | — | — |
| `SettingsToggle` / `SettingsChoice` / `SettingsSlider` | ✓ | ✓ | ✓ (`RushPressStyle`) | ✓ | ✓ | — |
| `QuickSearchOverlay` | ✓ | ✓ | ✓ | ✓ (auto-focus) | — | ✓ (empty/spinner/no results) |
| `NotchPlayerWindow` | ✓ | ✓ (expand) | ✓ | — | — | ✓ (title fallback when no lyrics) |
| `SongRecognitionOverlay` | ✓ | ✓ | ✓ | — | ✓ (resolving) | ✓ (listening/noMatch/failed) |
| `SubsonicLibraryView` | ✓ | ✓ | ✓ | ✓ | ✓ (loading) | ✓ (unconfigured/loading/error) |
| `DesktopLyrics` (Floating & Wallpaper) | ✓ | ✓ (close) | ✓ (drag mode) | — | — | ✓ (idle/fetching/no timed lyrics) |

- **Button Hierarchy:** Strict single-prominent-action rule per group (`rushProminent` reserved for primary actions like *Open…*, *Listen Now…*, *Donate…*, *Play in KresMusic*; secondary controls monochrome `rush`; destructive actions use `.destructive`).

---

## 4. Flow & Navigation Audit (`/flow-audit`)

### Navigation Architecture (Shortcut-Free Access)
- **Zero-Shortcut Discoverability:** Every feature is reachable via direct UI buttons — **Sidebar › Tools** (`Quick Search`, `Recognize Song`, `Notch Player`), **Menu Bar** (`Quick Search`, `Recognize`, `Notch Player`, `Desktop Lyrics`, `Desktop Pet`), **Playback Menu**, and **Settings**. Global keyboard shortcuts are **off by default** and 100% optional in **Settings › Shortcuts**.
- **Progressive Disclosure:** High-density customization sections (Notch Player, Quick Search, Song Recognition, Desktop & Wallpaper Lyrics) use `SettingsDisclosure` to keep top-level Settings scannable (4–6 visible controls per group) while offering 45+ granular customization parameters on demand.
- **State Preservation:** `SetupFlowStore` resumes mid-onboarding across launches; `SettingsView` persists active pane via `@SceneStorage`; `QuickSearchModel` isolates state from the main Search page.

---

## 5. Layout & Spacing Audit (`/layout-audit`)

- **Measured Spacing Distribution (99 SwiftUI files):**
  - Primary 4pt grid tokens dominate: `8pt` (90×), `12pt` (83×), `4pt` (26×), `16pt` (22×), `20pt` (14×), `24pt` (12×).
  - Compact macOS half-step tokens: `6pt` (59×), `10pt` (80×), `14pt` (47×).
- **Corner Radii:** Consistent concentric scale — `6.5pt` row icons inside `12pt` cards (`SettingsGroup`), `16–22pt` floating HUD panels (`Notch`, `QuickSearch`, `SongRecognition`), `28pt` floating glass lyrics pill.
- **Typography Ladder:** `13pt` medium macOS body standard, `11.5–12pt` secondary/captions, `22pt` section titles — all above macOS 10pt minimum floor.

---

## 6. Top 5 Remaining Polish Opportunities

1. **[Low · Polish]** Remove the last 2 `.textCase(.uppercase)` occurrences in `RootSplitView.swift:598, 693` for 100% sentence-case consistency (`apple-liquid-glass` Rule #6).
2. **[Low · Polish]** Convert remaining `1pt` decorative strokes inside `HowToUsePage.swift` animated mockups to `0.5pt` hairlines (`apple-liquid-glass` Rule #4).
3. **[Low · Layout]** Standardize off-grid `10pt`/`14pt` outer paddings to a strict 4pt scale (`8pt`/`12pt`/`16pt`) in future screens.
4. **[Suggestion · Visual]** Add a compact live preview banner inside **Settings › General › Notch Player** and **Settings › Lyrics › Desktop Lyrics** mirroring `LockScreenThumbnail`.
5. **[Suggestion · Backup]** Include new `FeatureCustomizationStore` and `DesktopLyricsSettings` keys in `BackupManager` JSON export/import.

---

## Laws of UX Coverage

| UX Law | Status | Notes |
| --- | :---: | --- |
| **Hick's Law** | Pass | Advanced options grouped behind `SettingsDisclosure` progressive disclosure; max 4–6 immediate choices per group. |
| **Miller's Law** | Pass | Settings sidebar organized into 4–5 clear categories with 2–4 items per group; Quick Search defaults to 12 max results. |
| **Fitts's Law** | Pass | Desktop hit targets ≥ 24–28pt (`SettingsRow` full-width `.contentShape(Rectangle())`); macOS sidebar Tools buttons placed near top Discover cluster. |
| **Jakob's Law** | Pass | Follows native macOS 26 System Settings two-column sidebar + opaque inset grouped cards + `⌘,` shortcut. |
| **Doherty Threshold (<400ms)** | Pass | Quick Search returns local `SongIndex` matches in 0ms while remote YouTube/Subsonic search runs at 180ms debounce. |
| **Aesthetic-Usability Effect** | Pass | Song-reactive palette + Liquid Glass chrome + AAA contrast (`6.29:1`–`18.03:1`) sustain legibility and visual delight. |
