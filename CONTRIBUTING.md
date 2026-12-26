# Contributing to KresMusic

KresMusic is **open-source under the MIT License**.

You can help by:

- **Report a bug or ask for a feature** in [Issues](https://github.com/PhxpL/Kres-Music/issues/new/choose).
- **Report a security problem** privately, as described in [SECURITY.md](SECURITY.md).

## Release Checklist

Before every release:

1. Bump `VERSION` and `BUILD` in `Scripts/assemble-app.sh` and `version` in `Casks/kresmusic.rb`.
2. Run `Scripts/build-dmg.sh` so `Scripts/generate-dmg-background.swift` regenerates `Resources/dmg-background.tiff` with the exact current version (`vX.Y.Z`) and **no `Beta` labels**.
3. Verify no stale version or `Beta` labels remain in `SettingsPages.swift`, `FirstLaunchTermsSheet.swift`, or `Resources/dmg-readme.txt`.
4. Update `sha256` in `Casks/kresmusic.rb` to match the new `build/KresMusic.dmg`.
