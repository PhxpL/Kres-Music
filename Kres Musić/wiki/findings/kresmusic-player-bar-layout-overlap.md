---
type: finding
title: "KresMusic Player Bar Layout Overlap and Contrast Deficits"
created: 2026-12-24
updated: 2026-12-24
tags: [kresmusic, findings, layout, accessibility]
source: "[[sources/Design_research]]"
confidence: high
replicated: false
related: [kresmusic, design-research]
sources: ["Design_research.md"]
---

# KresMusic Player Bar Layout Overlap and Contrast Deficits

## Findings

1. **Player Bar Trailing Inset**: In `FloatingGlassPlayerBar.swift` (`PlayerBarPosition`), the small player sits on the right and covers "more" buttons of underlying rows. Remediation requires giving scroll content a trailing inset while the pill is shown.
2. **Empty State Contrast**: When no song is playing, the player uses clear glass over text, measuring contrast ratios as low as 1.5:1. Remediation requires using `.regular` material in both states.

## Evidence

- Source: [[sources/Design_research]]
- Code locations: `FloatingGlassPlayerBar.swift`, line 208.