---
type: concept
title: Morphing Pattern
created: 2026-12-24
updated: 2026-12-24
tags: [swiftui, animation, ui-pattern, liquid-glass]
related: [liquid-glass-ui-pattern, design-research]
sources: ["Design_research.md"]
---

# Morphing Pattern

The Morphing Pattern is a SwiftUI layout and animation technique utilizing `GlassEffectContainer` and `glassEffectID` to achieve fluid shape and container transitions between controls.

As demonstrated in Apple Landmarks and [[sources/Design_research]], namespace-backed glass effects allow interface elements to morph smoothly:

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