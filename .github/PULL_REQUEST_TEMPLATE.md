## What changes, and why



## Branch & Environment Flow

- Target branch:
  - [ ] `main` (regular feature/fix after `preview` check)
  - [ ] `release/*` (release freeze bugfix — **must merge back into `main` after release!**)
- [ ] Preview environment check passed (or `docs/` preview reviewed with `noindex`)

## How you checked it

- [ ] `swift test`
- [ ] `./Scripts/bundle-app.sh` builds (or `KRES_ENV=preview ./Scripts/bundle-app.sh`), and the app opens
- [ ] Rust changes: `cargo test --manifest-path rust/Cargo.toml`
- [ ] Security/data changes: verified isolated folder with `Scripts/env-data.sh` (no Production data touched)
- [ ] Screenshots for changes people can see, without account pictures or real lyrics
