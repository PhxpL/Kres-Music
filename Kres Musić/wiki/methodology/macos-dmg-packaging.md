---
type: methodology
title: "macOS DMG Packaging and Finder Staging"
created: 2026-12-24
updated: 2026-12-24
tags: [macos, dmg, packaging, tiffutil, automation]
related: [kresmusic]
sources: ["PushGithub.md"]
---

# macOS DMG Packaging and Finder Staging

This methodology outlines the technical protocols for assembling, styling, and compressing macOS disk image (`.dmg`) installers for [[entities/kresmusic]], leveraging `tiffutil`, AppleScript Finder automation, and the GitHub CLI.

## Rationale
Standard macOS disk images require specific visual styling, HiDPI background assets, custom volume icons, and precise Finder window layouts to provide a polished installation experience without jarring UI defaults or unreadable dark label text.

## Core Procedures

### 1. HiDPI Background Preparation
To ensure sharp rendering on both standard and Retina displays, installers use a combined multi-resolution TIFF file generated via `tiffutil`:
- Create `1x` assets at `660 × 420` pixels.
- Create `2x` Retina assets at `1320 × 840` pixels.
- Combine using the command:
  ```bash
  tiffutil -cathidpicheck dmg-bg-1x.png dmg-bg-2x.png -out Resources/dmg-background.tiff
  ```

### 2. Finder Window Automation and Label Contrast Workarounds
Finder renders label text in black by default. Because [[entities/kresmusic]] utilizes dark matte branding (`Resources/AppIcon.png`), light frosted nameplate pills must be incorporated into the underlying background artwork behind the app and Applications folder icons to ensure legibility.

Window bounds and icon placements configured in `Scripts/build-dmg.sh`:
- **Window Bounds**: `{380, 220, 1040, 668}`
- **Icon Size**: `112`, Text Size: `13`
- **KresMusic.app Position**: `{185, 206}` (label pill at `y = 284`)
- **Applications Folder Position**: `{475, 206}` (label pill at `y = 284`)
- **README.txt Position**: `{330, 560}` (tucked below the visible area)

### 3. Volume Icon Application Sequence
To prevent Finder from wiping custom volume icons during initial mounting and window opening routines, `.VolumeIcon.icns` and `SetFile -a C` must be applied strictly *after* the Finder AppleScript completes its window styling operations.

### 4. Verification and Distribution
- Run verification prior to release:
  ```bash
  hdiutil verify build/KresMusic.dmg
  ```
- Publish via GitHub CLI (`gh release create` or `gh release upload ... --clobber`).