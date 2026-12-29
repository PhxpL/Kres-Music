---
type: concept
title: Touch Target Accessibility
created: 2026-12-24
updated: 2026-12-24
tags: [accessibility, ios, ui-design, fitts-law]
related: [kresmusic, design-research]
sources: ["Design_research.md"]
---

# Touch Target Accessibility

Touch Target Accessibility refers to the requirement that interactive UI elements maintain a minimum target size (typically 44 pt) to ensure ease of touch and adherence to Fitts' law.

As noted in [[sources/Design_research]], audit findings for [[entities/kresmusic]] revealed several player controls falling below this threshold (such as 24 pt artist links and 32 pt sort buttons). The recommended remediation is to keep visual drawing compact while enlarging the interactive hit area using `.contentShape(FingerArea())`.