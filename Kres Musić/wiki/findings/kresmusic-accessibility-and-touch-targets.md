---
type: finding
title: "KresMusic Accessibility Text Clipping and Touch Target Deficiencies"
created: 2026-12-24
updated: 2026-12-24
tags: [kresmusic, findings, accessibility, touch-targets]
source: "[[sources/Design_research]]"
confidence: high
replicated: false
related: [kresmusic, design-research, touch-target-accessibility]
sources: ["Design_research.md"]
---

# KresMusic Accessibility Text Clipping and Touch Target Deficiencies

## Findings

1. **Text Clipping**: Album, artist, lyrics, and full player views suffer from text truncation at large accessibility text sizes. Remediation involves allowing two lines or switching to a stacked layout at accessibility sizes.
2. **Sub-minimum Touch Targets**: Several player controls fall below the 44 pt interactive minimum (e.g., artist link at 24 pt, sort button at 32 pt). Remediation requires keeping the visual drawing compact while enlarging the hit area with `.contentShape(FingerArea())`.
3. **ProMotion Refresh Rate**: `CADisableMinimumFrameDurationOnPhone` is missing from `Apps/iOS/project.yml`, capping custom animations on ProMotion iPhones at 60 Hz.

## Evidence

- Source: [[sources/Design_research]]
- Audit round 1 findings across iPhone screens.