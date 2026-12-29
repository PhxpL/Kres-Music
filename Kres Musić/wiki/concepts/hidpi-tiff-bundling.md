---
type: concept
title: "HiDPI TIFF Bundling"
created: 2026-12-24
updated: 2026-12-24
tags: [hidpi, graphics, tiffutil, macos]
related: [kresmusic]
sources: ["PushGithub.md"]
---

# HiDPI TIFF Bundling

HiDPI TIFF bundling is the technique of combining standard (`1x`) and high-resolution Retina (`2x`) graphic assets into a single multi-resolution TIFF file using macOS developer tools like `tiffutil -cathidpicheck`. This ensures that installer window backgrounds render with crisp fidelity across both standard and Retina displays.