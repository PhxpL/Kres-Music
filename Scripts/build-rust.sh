#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUST_DIR="$ROOT_DIR/rust"
TARGET_TRIPLE="aarch64-apple-darwin"
BUILD_OUT="$ROOT_DIR/build"
UNIFFI_OUT="$BUILD_OUT/uniffi"
XCFRAMEWORK_DIR="$BUILD_OUT/KresCoreFFI.xcframework"
BINDINGS_DIR="$ROOT_DIR/Sources/KresCoreBindings"

if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck disable=SC1091
    . "$HOME/.cargo/env"
fi

if ! command -v cargo >/dev/null 2>&1; then
    echo "error: cargo not found. Install Rust with https://sh.rustup.rs" >&2
    exit 1
fi

export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-26.0}"

echo "Building kres-ffi ($TARGET_TRIPLE release)..."
(cd "$RUST_DIR" && cargo build --release --target "$TARGET_TRIPLE" -p kres-ffi)

LIB_PATH="$RUST_DIR/target/$TARGET_TRIPLE/release/libkres_ffi.a"
DYLIB_PATH="$RUST_DIR/target/$TARGET_TRIPLE/release/libkres_ffi.dylib"

echo "Generating UniFFI Swift bindings..."
rm -rf "$UNIFFI_OUT"
mkdir -p "$UNIFFI_OUT" "$BINDINGS_DIR"

(cd "$RUST_DIR" && cargo run --release -p kres-ffi --features bindgen --bin uniffi-bindgen -- \
    generate --library "$DYLIB_PATH" --language swift --out-dir "$UNIFFI_OUT")

# Rename header + modulemap so SwiftPM binaryTarget picks them up cleanly.
HEADER_DIR="$UNIFFI_OUT/Headers"
mkdir -p "$HEADER_DIR"
cp "$UNIFFI_OUT/kres_ffiFFI.h" "$HEADER_DIR/kres_ffiFFI.h"
cp "$UNIFFI_OUT/kres_ffiFFI.modulemap" "$HEADER_DIR/module.modulemap"

echo "Creating KresCoreFFI.xcframework..."
rm -rf "$XCFRAMEWORK_DIR"
if command -v xcodebuild >/dev/null 2>&1 && xcodebuild -version >/dev/null 2>&1; then
    xcodebuild -create-xcframework \
        -library "$LIB_PATH" \
        -headers "$HEADER_DIR" \
        -output "$XCFRAMEWORK_DIR"
else
    SLICE_DIR="$XCFRAMEWORK_DIR/macos-arm64"
    mkdir -p "$SLICE_DIR/Headers"
    cp "$LIB_PATH" "$SLICE_DIR/libkres_ffi.a"
    cp "$HEADER_DIR/kres_ffiFFI.h" "$SLICE_DIR/Headers/kres_ffiFFI.h"
    cp "$HEADER_DIR/module.modulemap" "$SLICE_DIR/Headers/module.modulemap"
    cat > "$XCFRAMEWORK_DIR/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>AvailableLibraries</key>
    <array>
        <dict>
            <key>HeadersPath</key>
            <string>Headers</string>
            <key>LibraryIdentifier</key>
            <string>macos-arm64</string>
            <key>LibraryPath</key>
            <string>libkres_ffi.a</string>
            <key>SupportedArchitectures</key>
            <array>
                <string>arm64</string>
            </array>
            <key>SupportedPlatform</key>
            <string>macos</string>
        </dict>
    </array>
    <key>CFBundlePackageType</key>
    <string>XFWK</string>
    <key>XCFrameworkFormatVersion</key>
    <string>1.0</string>
</dict>
</plist>
PLIST
fi

cp "$UNIFFI_OUT/kres_ffi.swift" "$BINDINGS_DIR/kres_ffi.swift"

echo "Done: $XCFRAMEWORK_DIR"
echo "Swift bindings: $BINDINGS_DIR/kres_ffi.swift"
