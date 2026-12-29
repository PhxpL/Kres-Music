---
type: source
title: "Release, Assets & DMG Guide for KresMusic"
created: 2026-12-24
updated: 2026-12-24
tags: [kresmusic, release, dmg, macos, workflow]
related: [kresmusic]
sources: ["PushGithub.md"]
authors: []
year: 2026
url: ""
venue: ""
---

# Release, Assets & DMG Guide for KresMusic

This source document provides operational guidelines for publishing KresMusic updates, drafting user-facing release notes, creating HiDPI DMG installer backgrounds, and managing GitHub releases and asset uploads.

## 📝 Release Notes Guidelines

Release notes should remain short, friendly, non-technical, and lightly accented with emojis. They should emphasize user-perceived benefits rather than internal code refactors or commit hashes.

### Template Structure

```markdown
> 🧪 **Beta Notice:** KresMusic is currently in **beta**. If you spot a bug or anything feels off, please [open an issue](https://github.com/PhxpL/KresMusic/issues).

### What's New

**✨ New**
- Short, clear benefit users will notice.

**🚀 Better**
- Faster, smoother, or cleaner experience.

**🛠️ Fixed**
- Plain-language summary of what no longer breaks.

---

**⬇️ Install:** Download `KresMusic.dmg`, drag **KresMusic** into **Applications**.
If macOS blocks the first launch, right-click **KresMusic** → **Open**.
```

---

## 🎨 Project Asset Inventory

| Asset | Path | Purpose |
| --- | --- | --- |
| App icon (image) | `Resources/AppIcon.png` | Design reference (matte obsidian + white play/waveform) |
| App icon (macOS) | `Resources/AppIcon.icns` | App icon **and** DMG volume icon (`.VolumeIcon.icns`) |
| DMG background | `Resources/dmg-background.tiff` | HiDPI (`1x` + `2x`) installer background (`660×420` / `1320×840`) |
| DMG first-launch note | `Resources/dmg-readme.txt` | Copied as `README.txt` inside the DMG (tucked below view) |
| DMG builder script | `Scripts/build-dmg.sh` | Stages app, styles Finder window, sets volume icon, compresses |
| Animated banner | `docs/images/hero.webp`, `docs/images/hero-still.webp` | Top of `README.md` (`1600×600`) |
| Screenshots | `docs/images/*.webp` | App pictures in `README.md`. Use made-up songs, covers and lyrics, and no account pictures |

---

## 🛠️ DMG Background and HiDPI TIFF Workflow

To update `Resources/dmg-background.tiff`:
1. Maintain design consistency with `Resources/AppIcon.png`.
2. Export `1x` (`660 × 420` px) and `2x` (`1320 × 840` px) assets.
3. Combine using `tiffutil`:
   ```bash
   tiffutil -cathidpicheck dmg-bg-1x.png dmg-bg-2x.png -out Resources/dmg-background.tiff
   ```
4. Configure Finder alignment in `Scripts/build-dmg.sh`:
   - Window bounds: `{380, 220, 1040, 668}`
   - Icon size: `112`, text size: `13`
   - `KresMusic.app` position: `{185, 206}` (label pill at `y = 284`)
   - `Applications` position: `{475, 206}` (label pill at `y = 284`)
   - `README.txt` position: `{330, 560}`
   - Place light frosted nameplate pills behind icon labels to maintain text contrast against custom dark backgrounds.
5. Apply `.VolumeIcon.icns` and `SetFile -a C` *after* the Finder AppleScript finishes styling to prevent Finder from clearing custom volume icons.

---

## 🚀 Build, Verify & GitHub Publishing Workflow

### Build and Verify
```bash
./Scripts/build-dmg.sh
hdiutil verify build/KresMusic.dmg
```

### Commit and Push
```bash
git status
git add <files>
git commit -m "chore(release): short summary"
git push origin main
```

### Publish Release via GitHub CLI
```bash
gh release create vX.Y.Z build/KresMusic.dmg \
  --title "KresMusic vX.Y.Z" \
  --notes-file docs/releases/vX.Y.Z.md \
  -R PhxpL/KresMusic
```

### Shadow Update (Replace DMG Asset)
```bash
gh release upload v1.2.0-hotfix build/KresMusic.dmg --clobber -R PhxpL/KresMusic
```