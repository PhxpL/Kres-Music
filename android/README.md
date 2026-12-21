# KresMusic Android (Scaffold)

Native Android shell using the shared **Rust core (`rust/crates/kres-ffi`)** via **UniFFI 0.29** Kotlin bindings and **Media3 / ExoPlayer** (`PlaybackService`).

## Prerequisites
- JDK 17+
- Android Studio / Android SDK (API 35) + NDK
- `cargo-ndk` and Rust Android targets:
  ```bash
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  cargo install cargo-ndk
  export ANDROID_NDK_HOME="$HOME/Library/Android/sdk/ndk/<version>"
  ```

## Build Rust Core & Kotlin Bindings
From the repository root:
```bash
./Scripts/build-android.sh
```
This outputs:
- `android/app/src/main/jniLibs/<abi>/libkres_ffi.so`
- `android/app/src/main/java/uniffi/kres_ffi/kres_ffi.kt`

Then open `android/` in Android Studio (or run `./gradlew assembleDebug` once Gradle wrapper is generated).
