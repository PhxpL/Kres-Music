# KresMusic iOS

SwiftUI iOS shell reusing `RushCore` (`DualDeckAudioEngine`, `AudioDSPProcessor`, `InnerTubeClient`, `NowPlayingBridge`, `KeychainStore`) and `KresCoreBindings` (multi-platform `KresCoreFFI.xcframework` with `ios-arm64` + `ios-arm64-simulator` slices).

## Build Prerequisites
1. Install iOS Rust targets (one time):
   ```bash
   rustup target add aarch64-apple-ios aarch64-apple-ios-sim
   ```
2. Build the multi-platform `KresCoreFFI.xcframework`:
   ```bash
   ./Scripts/build-rust.sh --ios
   ```
3. Build `KresMusicIOS` for iOS Simulator from Xcode or CLI:
   ```bash
   cd ios
   xcodebuild -scheme KresMusicIOS -destination 'generic/platform=iOS Simulator' build
   ```
4. To run on a physical iPhone, create an iOS App target in Xcode linking `KresMusicIOS`, add `ios/Info.plist` (includes `UIBackgroundModes: [audio]`), and sign with your Apple Developer team.
