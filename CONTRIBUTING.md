# Contributing to KresMusic

## Set up

You need macOS 26+ on Apple Silicon, Xcode 26 and [Rust](https://rustup.rs) with the `aarch64-apple-darwin` target.

```bash
git clone https://github.com/PhxpL/KresMusic.git
cd KresMusic
./Scripts/bundle-app.sh
open build/KresMusic.app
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
- All network traffic in Swift goes through `AppNetwork`, so the user's proxy is never bypassed.
- Surfaces are solid and dark; Liquid Glass is for the controls that float above them. See `Sources/KresUI/Shared/Theme/RushTheme.swift`.
