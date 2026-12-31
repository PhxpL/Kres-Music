# KresMusic Branch-to-Environment CI/CD

KresMusic is a native **macOS 26 (SwiftUI + Rust/UniFFI)** desktop app with a static **GitHub Pages** site (`docs/`) and no cloud backend database, auth server, or payment backend. Because of that, it uses **GitHub Actions + GitHub Environments + GitHub Releases + GitHub Pages** instead of AWS Amplify.

## Branch → Environment Map

```text
feature/* (PR)  ──▶  preview     (isolated DMG/ZIP artifact + noindex docs preview)
release/vX.Y.Z  ──▶  staging     (GitHub Pre-release DMG for QA/UAT; auto-runs on push)
                └──▶ pentest     (manual workflow_dispatch or pentest/*; isolated data + audit)
main + vX.Y.Z   ──▶  production  (official GitHub Release latest + GitHub Pages + Homebrew tap)
```

| Branch / Trigger | Environment | App Name & Bundle ID | Local Data Folder | Output |
| --- | --- | --- | --- | --- |
| `feature/*`, `fix/*`, PRs | `preview` | `KresMusic Preview` (`com.kresmusic.player.preview`) | `~/Library/Application Support/KresMusic Preview/` | Actions artifact (`7d` retention) + PR sticky comment + `noindex` docs preview |
| `release/**` (push) | `staging` | `KresMusic Staging` (`com.kresmusic.player.staging`) | `~/Library/Application Support/KresMusic Staging/` | GitHub Pre-release (`staging-<slug>`, `latest: false`) + SHA-256 (`14d` artifact) |
| `workflow_dispatch` on `release/*` or push `pentest/**` | `pentest` | `KresMusic Pentest` (`com.kresmusic.player.pentest`) | `~/Library/Application Support/KresMusic Pentest/` | Security report (`cargo audit`, `cargo deny`, Swift security tests) + Pentest DMG (`30d` artifact) |
| Tag `vX.Y.Z` on `main` (or manual dispatch from `main`) | `production` | `KresMusic` (`com.kresmusic.player`) | `~/Library/Application Support/KresMusic/` | Official GitHub Release (`latest: true`) + SHA-256 + optional Homebrew tap sync |

## How KresMusic Adapts Each Best Practice

1. **1 Branch (`release/*`) → 2 Environments (`staging` & `pentest`)**
   - `staging.yml` runs automatically on pushes to `release/**`.
   - `pentest.yml` runs separately via `workflow_dispatch` (accepting any `release/*` ref) or push to `pentest/**`, targeting the separate `pentest` GitHub Environment.
2. **Full Data & Widget Isolation**
   - `KRES_ENV` is baked into `Info.plist` (`KresEnvironment`) for both the app and widget extension by `Scripts/assemble-app.sh`.
   - `KresEnvironment` isolates `AppFolder` (SQLite DB + `0600` credentials), `KresWidgetLink.folder` (plus templated widget entitlements), `KresWidgetLink.kind`, and `PlayerCommand` distributed notifications.
   - Non-production builds automatically skip `UpdateChecker` polling so they never prompt users to overwrite a test copy with Production.
   - `pentest` builds set `KresEnvironment.disablesExternalSideEffects == true`.
3. **Access Control & `noindex`**
   - Production `docs/` stays live and indexable on GitHub Pages (`https://phxpl.github.io/Kres-Music/`).
   - PR changes to `docs/**` produce a separate `preview-docs-<pr>` artifact with `robots.txt` (`Disallow: /`) and `<meta name="robots" content="noindex, nofollow" />` injected automatically.
   - Build artifacts require GitHub authentication to download.
4. **Auto-Cleanup**
   - `cleanup-previews.yml` deletes `preview-*` artifacts immediately when a PR closes, and removes `staging-*` pre-releases/tags when a `release/*` branch is deleted.
   - Retention caps: `preview` 7 days, `staging` 14 days, `pentest` 30 days.
5. **Release Flow & Back-Merge Rule**
   1. Branch `feature/*` from `main` → open PR → verify `CI` + `Preview`.
   2. Cut `release/vX.Y.Z` from `main` → `staging` builds automatically as a Pre-release.
   3. *(Phase 2 / Security)* Dispatch `Pentest` targeting `release/vX.Y.Z`.
   4. Merge any bugfixes on `release/vX.Y.Z` **back into `main`** before finalizing.
   5. Tag `vX.Y.Z` on `main` → `Production` verifies `main` ancestry, builds, tests, and publishes.
   6. Delete `release/vX.Y.Z` → `Cleanup Previews` deletes its temporary staging pre-release.
6. **Pentest Seed & Reset**
   - Use `Scripts/env-data.sh` for deterministic synthetic fixtures without ever touching Production data:

```bash
./Scripts/env-data.sh seed pentest
./Scripts/env-data.sh status pentest
./Scripts/env-data.sh reset pentest --yes
```

   - The script hard-refuses `production` / `KresMusic`.

## Local Environment Builds

```bash
KRES_ENV=preview ./Scripts/build-dmg.sh     # build/KresMusic-Preview.dmg
KRES_ENV=staging ./Scripts/build-dmg.sh     # build/KresMusic-Staging.dmg
KRES_ENV=pentest ./Scripts/build-dmg.sh     # build/KresMusic-Pentest.dmg
./Scripts/build-dmg.sh                      # build/KresMusic.dmg (production)
```

## Recommended GitHub Repository Settings (One-Time Setup)

- **Settings → General:** Enable **Automatically delete head branches** (`delete_branch_on_merge`).
- **Settings → Branches / Rulesets:** Protect `main` and `release/**` (require PR + `CI` status check, block force-push).
- **Settings → Environments:** Create `staging`, `pentest`, and `production` environments:
  - `staging`: allow `release/*` branches.
  - `pentest`: allow `release/*` and `pentest/*` branches (optional required reviewers).
  - `production`: allow only `main` and `v*` tags + enable required reviewers before release.
- **Settings → Secrets:** Optionally add `HOMEBREW_TAP_TOKEN` (fine-grained token with write access to `PhxpL/homebrew-tap`) for automatic Homebrew cask updates on release.
