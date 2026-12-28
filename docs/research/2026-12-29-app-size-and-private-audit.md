# KresMusic App Size Reduction & Private Repo Audit

**Date:** 2026-12-29  
**Target:** `/Applications/KresMusic.app` (`v1.4.0`, build `17`, **39 MB**) & `PhxpL/KresMusic-private`

## Measured Baseline

- **`KresMusic.app` total:** `39 MB` (`KresMusic.dmg`: `13 MB`)
- **`Contents/MacOS/Rush`:** `34 MB` (while `__TEXT` is only `13.2 MB`, with `78,028` symbols present)
- **`Contents/Resources/*.lproj` (23 languages):** `1.4 MB`
- **`Contents/PlugIns/KresWidget.appex/Contents/Resources/*.lproj` (duplicated 23 languages):** `1.2 MB`
- **`Contents/Resources/AppIcon.icns`:** `1.3 MB` (`icon_512x512@2x.png` alone is `773 KB`)
- **`build/KresCoreFFI.xcframework/macos-arm64/libkres_ffi.a`:** `51 MB` (static archive at link time; not shipped directly inside `.app`)

## Ranked Size Reductions (Zero Behavior Change)

| # | Change | Expected / Measured Saving | Risk |
|---|---|---|---|
| 1 | Run `strip -x` on `Contents/MacOS/Rush` and `KresWidget` in `Scripts/assemble-app.sh` (for `Release`, **before** `codesign`) | **34 MB → 15 MB (-19 MB, -56%)** *(verified on `/tmp/Rush-strip-test`)* | None (does not change execution; preserves global symbols needed for runtime) |
| 2 | Link with `-Xlinker -dead_strip` in SwiftPM Release flags (`Scripts/bundle-app.sh`) | Additional `-0.5 to -2 MB` | Low (verify AppIntents / Siri discovery with `check-intents.sh`) |
| 3 | Stop copying all 23 full-app `Localizable.strings` into `KresWidget.appex` (`assemble-app.sh`); ship only widget keys | **-1.1 MB** | Low (verify widget strings) |
| 4 | Optimize `AppIcon.icns` PNGs (`oxipng` / lossless or high-quality `pngquant`) | **-0.6 to -0.9 MB** | None |
| 5 | Rust `rust/Cargo.toml` release profile: test `opt-level = "s"` or `"z"` (currently `opt-level = 3`, `lto = "fat"`, `codegen-units = 1`, `strip = "symbols"`, `panic = "unwind"`) | **-1 to -4 MB** (avoid `panic = "abort"` unless UniFFI `catch_unwind` is verified safe) | Low–Medium (benchmark audio DSP if using `"z"`) |

## Bugs & Mismatches Found While Reading

1. **`Scripts/assemble-app.sh` skips `strip -x` on Release binaries:** Ships `19 MB` of unstripped symbol data inside `Contents/MacOS/Rush` (making the `.app` ~39 MB instead of **~20 MB**, and bloating the DMG).
2. **`Scripts/assemble-app.sh` duplicates full-app `Localizable.strings` into `KresWidget.appex`:** Copies `1.2 MB` of unrelated app strings into the widget extension.
3. **`PhxpL/KresMusic-private/HANDOFF.md` is stale:** Still lists `v1.3.4` (`b68d92c`), `homebrew-tap @ bcde3f4`, and tells maintainers to delete `PhxpL/promo-videos-1.0.3` (already deleted). `PhxpL/Kres-Music` and `PhxpL/homebrew-tap` are both on `v1.4.0` (`7cf73a4`).
4. **No automated `homebrew-tap` sync in `Scripts/` or `.github/workflows/`:** Caused `PhxpL/homebrew-tap` to drift behind `PhxpL/Kres-Music` on release.

## Sources

- Local measurement: `du -sh /Applications/KresMusic.app`, `size -m`, `nm | wc -l`, and `strip -x /tmp/Rush-strip-test` (`34M → 15M`)
- `Scripts/assemble-app.sh`, `Scripts/bundle-app.sh`, `Scripts/build-rust.sh`, `rust/Cargo.toml`
- `gh api repos/PhxpL/KresMusic-private/contents/HANDOFF.md`
