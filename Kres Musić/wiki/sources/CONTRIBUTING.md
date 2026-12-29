---
type: source
title: "Contributing to KresMusic"
authors: [PhxpL]
year: 2026
url: ""
venue: "KresMusic Repository"
tags: [contributing, development, setup, guidelines]
related: [kresmusic, app-network, rush-theme-swift]
sources: ["CONTRIBUTING.md"]
created: 2026-12-24
updated: 2026-12-24
---

# Contributing to KresMusic

This source outlines the development prerequisites, contribution workflows, security rules, and UI standards for contributing to the [[kresmusic]] project hosted at `PhxpL/KresMusic`.

## Set up

Building the project requires macOS 26+ on Apple Silicon, Swift 6.2+, and Rust with the `aarch64-apple-darwin` target.

```bash
./Scripts/bundle-app.sh
```

The first build creates the Rust framework that `swift build` and `swift test` link against.

## Make a change

1. Fork `PhxpL/KresMusic` and branch from `main`.
2. Keep the change focused, and add a test when you fix a bug that can be tested.
3. Run the checks:
   ```bash
   swift test
   (cd rust && cargo test --workspace && cargo clippy --workspace)
   ./Scripts/bundle-app.sh
   ```
   For the iPhone and iPad app, which needs `brew install xcodegen`, also run `./Scripts/build-ios.sh`.
   `./Scripts/build-ios.sh simulator` builds one for the simulator, and `Apps/iOS/KresMusic.xcodeproj` opens in Xcode after that.
4. Open a pull request saying what changed, why, and what you checked.

## Rules

- Never commit cookies, API keys, tokens or personal credentials.
- All network traffic in Swift goes through [[app-network]], so the user's proxy is never bypassed.
- Surfaces are solid and dark; Liquid Glass is for the controls that float above them. See [[rush-theme-swift]].