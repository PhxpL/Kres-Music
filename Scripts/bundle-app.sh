#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
elif [ -z "${SDKROOT:-}" ] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

SWIFT_BUILD_FLAGS=()
if [ -n "${SWIFT_BUILD_EXTRA_FLAGS:-}" ]; then
    # shellcheck disable=SC2206
    SWIFT_BUILD_FLAGS=(${SWIFT_BUILD_EXTRA_FLAGS})
fi

echo "Building Rust core (KresCoreFFI.xcframework)..."
"$ROOT_DIR/Scripts/build-rust.sh"

# Avoid stale/locked XCBuildData SQLite cache ("disk I/O error") on Command Line Tools
rm -rf "$ROOT_DIR/.build/out/Intermediates.noindex/XCBuildData"

echo "Building Rush (arm64 Release)..."
swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS[@]+"${SWIFT_BUILD_FLAGS[@]}"}

BIN_PATH="$(swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS[@]+"${SWIFT_BUILD_FLAGS[@]}"} --show-bin-path)/Rush"
APP_DIR="$ROOT_DIR/build/KresMusic.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Rush"
chmod +x "$MACOS_DIR/Rush"

if [ -d "$ROOT_DIR/WebRemote" ]; then
    cp -R "$ROOT_DIR/WebRemote" "$RESOURCES_DIR/WebRemote"
fi

if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Rush</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.kresmusic.player</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>KresMusic</string>
    <key>CFBundleDisplayName</key>
    <string>KresMusic</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2.0</string>
    <key>CFBundleVersion</key>
    <string>4</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>KresMusic uses your local network when Web Remote LAN control is enabled so your phone can control playback.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

echo "Ad-hoc signing KresMusic.app..."
codesign --force --deep --sign - "$APP_DIR"

echo "Done: $APP_DIR"
