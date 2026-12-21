# KresMusic GitHub Release Note Format

Whenever creating or editing a GitHub release for `PhxpL/KresMusic`, always use this exact structure (matching `v1.1.0` and `v1.2.0`) — do **not** use PR diff trees, `Evidence`, or `Merge Danger` sections in release notes.

```markdown
## What's New in vX.Y.Z

KresMusic is a native **macOS 26+ (Apple Silicon)** YouTube Music client built with **Swift 6.2**, **SwiftUI**, **Liquid Glass**, **AVFoundation**, and an **11-crate Rust Edition 2024** workspace bridged via **UniFFI 0.29**.

### Highlights
- **Feature Name** — Short, concrete description of what changed and why it matters.
- **Another Change** — Keep bullets scannable, bold the lead-in phrase, and use backticks for code/shortcuts/metrics.
- **Verified Build** — Include actual Rust/Swift test counts and DMG size + `hdiutil verify` status.

### Installation
1. Download `KresMusic.dmg` below.
2. Open the DMG and drag **KresMusic.app** to **Applications**.
3. **Requirements:** macOS 26.0+ on Apple Silicon (`arm64`).
4. *Note:* The app is ad-hoc signed. If macOS Gatekeeper warns on first launch, right-click **KresMusic.app** → **Open**, or run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/KresMusic.app
   ```
```

## Rules
- Release title format: `KresMusic vX.Y.Z — <Short Theme>`
- Always attach a freshly built & checksum-verified `build/KresMusic.dmg`.
- Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Scripts/bundle-app.sh` before building the DMG.
