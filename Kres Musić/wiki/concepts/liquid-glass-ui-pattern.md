---
type: concept
title: Liquid Glass UI Pattern
tags: ["ui", "design-system", "aesthetics", "kresmusic", "design", "swiftui", "ios", "ui-pattern", "glassmorphism"]
related: ["rush-theme-swift", "kresmusic", "apple", "design-research"]
sources: ["CONTRIBUTING.md", "Design_research.md"]
created: 2026-12-24
updated: 2026-12-24
---

# Liquid Glass UI Pattern

The Liquid Glass UI Pattern is a design guideline enforced in [[kresmusic]] via [[rush-theme-swift]] to maintain visual hierarchy across application views. It is also recognized as an Apple design material and visual effect used for floating controls and navigation elements in modern iOS applications.

## Guidelines and Placement Rules
- **Base Surfaces:** Must remain solid and dark (`CONTRIBUTING.md`).
- **Floating Controls:** Liquid Glass styling is restricted exclusively to interactive control elements that float above the base surfaces (`CONTRIBUTING.md`).
- **Content Layer:** It should never be used in the content layer according to [[Design_research]] and Apple's Human Interface Guidelines.
- **Variations:** Clear variants are reserved for rich media, while bright content backgrounds require a 35% dark dimming layer.

## Implementation
Morphing animations between states can be implemented in SwiftUI using `GlassEffectContainer` and `glassEffectID` bindings.