# Contributing to KresMusic

1. Fork `PhxpL/KresMusic` and create a feature branch from `main`.
2. Run tests before pushing:
   ```bash
   rustup target add aarch64-apple-darwin
   ./Scripts/build-rust.sh
   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
   ```
3. Verify the `.app` bundle builds cleanly:
   ```bash
   ./Scripts/bundle-app.sh
   ```
4. Never commit cookies, API keys, tokens, or personal credentials.
5. Open a Pull Request describing the change and verification results.
