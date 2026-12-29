---
type: methodology
title: Apple Design System Audit
created: 2026-12-24
updated: 2026-12-24
tags: [audit, methodology, ios, accessibility, design]
related: [design-research, kresmusic]
sources: ["Design_research.md"]
---

# Apple Design System Audit

Apple Design System Audit is a systematic review protocol for evaluating SwiftUI applications against Apple Human Interface Guidelines (HIG), material mechanics, accessibility metrics, and UI consistency rules.

## Protocol and Checks

1. **Layer Separation**: Verify that [[concepts/liquid-glass-ui-pattern]] is restricted to floating controls and navigation elements, never serving as the content layer.
2. **Contrast & Materials**: Ensure clear glass variants used over rich media maintain readability, and apply 35% dark dimming layers over bright content.
3. **Touch Target Dimensions**: Measure interactive controls against the 44 pt minimum target requirement, utilizing `.contentShape(FingerArea())` where visual elements are smaller.
4. **Typography & Scaling**: Audit text views for clipping at large accessibility text sizes across device form factors.
5. **Token Consistency**: Restrict corner radii and design tokens to a controlled set rather than arbitrary disparate values.
6. **Hardware Capabilities**: Confirm performance keys such as `CADisableMinimumFrameDurationOnPhone` are enabled for ProMotion hardware.