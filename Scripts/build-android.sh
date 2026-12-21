#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUST_DIR="$ROOT_DIR/rust"
ANDROID_DIR="$ROOT_DIR/android"
JNILIBS_DIR="$ANDROID_DIR/app/src/main/jniLibs"
KOTLIN_OUT="$ANDROID_DIR/app/src/main/java"

if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck disable=SC1091
    . "$HOME/.cargo/env"
fi

if ! command -v cargo >/dev/null 2>&1; then
    echo "error: cargo not found. Install Rust with https://sh.rustup.rs" >&2
    exit 1
fi

if ! command -v cargo-ndk >/dev/null 2>&1; then
    echo "error: cargo-ndk not found." >&2
    echo "Install with:" >&2
    echo "  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android" >&2
    echo "  cargo install cargo-ndk" >&2
    exit 1
fi

if [ -z "${ANDROID_NDK_HOME:-}" ] && [ -z "${ANDROID_HOME:-}" ]; then
    echo "error: ANDROID_NDK_HOME (or ANDROID_HOME) is not set." >&2
    echo "Install Android Studio / NDK and export ANDROID_NDK_HOME before running this script." >&2
    exit 1
fi

mkdir -p "$JNILIBS_DIR" "$KOTLIN_OUT"

echo "Building kres-ffi for Android ABI(s) (${ANDROID_ABIS:-arm64-v8a})..."
ABI_ARGS=()
for abi in ${ANDROID_ABIS:-arm64-v8a}; do
    ABI_ARGS+=(-t "$abi")
done
(cd "$RUST_DIR" && cargo ndk \
    "${ABI_ARGS[@]}" \
    -o "$JNILIBS_DIR" \
    build --release -p kres-ffi)

SO_PATH="$JNILIBS_DIR/arm64-v8a/libkres_ffi.so"
if [ ! -f "$SO_PATH" ]; then
    echo "error: expected library not found at $SO_PATH" >&2
    exit 1
fi

echo "Generating UniFFI Kotlin bindings..."
(cd "$RUST_DIR" && cargo run -p kres-ffi --features bindgen --bin uniffi-bindgen -- \
    generate --library "$SO_PATH" --language kotlin --out-dir "$KOTLIN_OUT")

echo "Done: Android JNI libs in $JNILIBS_DIR"
echo "Kotlin bindings in $KOTLIN_OUT"
