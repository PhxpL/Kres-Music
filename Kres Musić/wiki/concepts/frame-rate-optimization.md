---
type: concept
title: Frame Rate Optimization
created: 2026-12-24
updated: 2026-12-24
tags: [ios, performance, promotion, swiftui]
related: [kresmusic, design-research]
sources: ["Design_research.md"]
---

# Frame Rate Optimization

Frame Rate Optimization for iOS applications involves enabling ProMotion high refresh rates (up to 120 Hz) by configuring `CADisableMinimumFrameDurationOnPhone` in the project settings (`project.yml`).

As identified in [[sources/Design_research]], omitting this configuration key limits custom animations and transitions on ProMotion-capable iPhones to 60 Hz.