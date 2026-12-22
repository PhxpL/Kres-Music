# 🎵 PushGithub.md — Release, Assets & DMG Guide

A quick reference for publishing KresMusic updates, writing **What's New** notes, and keeping our GitHub assets and DMG installer consistent.

---

## 📝 1. How to Write "What's New" (GitHub Release Notes)

Keep release notes **short, friendly, non-technical, and lightly accented with emojis**. Highlight what users will *feel* and *notice*, not internal code changes.

- **Lead with the vibe** — One short sentence about what got better.
- **Keep bullets user-focused** — Group into `✨ New`, `🚀 Better`, and `🛠️ Fixed`.
- **Skip internal jargon** — No crate names, refactors, function names, or commit hashes.
- **Always include the Beta notice** — Remind users to report bugs on GitHub Issues.

### Template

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

## 🎨 2. Project Sources, Icons, Pictures & Backgrounds

| Asset | Path | Purpose |
| --- | --- | --- |
| App icon (image) | `Resources/AppIcon.png` | Design reference (matte obsidian + white play/waveform) |
| App icon (macOS) | `Resources/AppIcon.icns` | App icon **and** DMG volume icon (`.VolumeIcon.icns`) |
| DMG background | `Resources/dmg-background.tiff` | HiDPI (`1x` + `2x`) installer background (`660×420` / `1320×840`) |
| DMG first-launch note | `Resources/dmg-readme.txt` | Copied as `README.txt` inside the DMG (tucked below view) |
| DMG builder script | `Scripts/build-dmg.sh` | Stages app, styles Finder window, sets volume icon, compresses |
| Hero live demo GIF | `docs/demo.gif` | Animated preview shown at the top of `README.md` (`900×564`) |
| Screenshots | `docs/preview.png`, `docs/home-lyrics.png`, `docs/now-playing.png`, `docs/lyrics-queue.png` | Static gallery images in `README.md` |

---

## 3. How to Update the DMG Background

Only update `Resources/dmg-background.tiff` when branding, text, or layout changes.

1. **Match the AppIcon style** — Use `Resources/AppIcon.png` as the reference: matte obsidian charcoal background, subtle frosted pearl-white glow, minimal monochrome audio accents.
2. **Export both resolutions**:
   - `1x`: `660 × 420` px
   - `2x`: `1320 × 840` px (Retina)
3. **Combine into a single HiDPI TIFF**:
   ```bash
   tiffutil -cathidpicheck dmg-bg-1x.png dmg-bg-2x.png -out Resources/dmg-background.tiff
   ```
4. **Keep Finder alignment locked** (configured in `Scripts/build-dmg.sh`):
   - Window bounds: `{380, 220, 1040, 668}` (`660 × 420` inner canvas + `28 px` title bar)
   - Icon size: `112`, text size: `13`
   - `KresMusic.app` position: `{185, 206}` (label pill sits at `y = 284`)
   - `Applications` position: `{475, 206}` (label pill sits at `y = 284`)
   - `README.txt` position: `{330, 560}` (neatly below the visible area)
   - Because Finder draws **black** labels over custom backgrounds, keep light frosted nameplate pills behind both labels so text stays readable.
5. **Important macOS Finder quirk** — Apply `.VolumeIcon.icns` and `SetFile -a C` **after** the Finder AppleScript finishes styling the window (`Scripts/build-dmg.sh` already handles this). Otherwise Finder clears the custom volume icon during `open`/`update`.

---

## 4. Build, Verify & Push to GitHub

### Build and verify the DMG
```bash
./Scripts/build-dmg.sh
hdiutil verify build/KresMusic.dmg
```

*(Optional)* Quick visual check: open `build/KresMusic.dmg` in Finder to confirm the title-bar icon, background, label pills, and drag arrow look right.

### Commit and push code/assets
```bash
git status
git add <files>
git commit -m "chore(release): short summary"
git push origin main
```

### Publish a new release
```bash
gh release create vX.Y.Z build/KresMusic.dmg \
  --title "KresMusic vX.Y.Z" \
  --notes-file docs/releases/vX.Y.Z.md \
  -R PhxpL/KresMusic
```

### Shadow update (replace DMG without changing release notes)
```bash
gh release upload v1.2.0-hotfix build/KresMusic.dmg --clobber -R PhxpL/KresMusic
```
