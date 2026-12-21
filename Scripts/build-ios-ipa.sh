#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
BUILD_OUT="$ROOT_DIR/build"
DERIVED_DATA="$BUILD_OUT/ios-derived"
IPA_PATH="$BUILD_OUT/KresMusic-iOS.ipa"

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "error: xcodegen not found. Install with: brew install xcodegen" >&2
    exit 1
fi

echo "Generating KresMusicIOS.xcodeproj..."
(cd "$IOS_DIR" && xcodegen generate --spec project.yml)

echo "Building KresMusic.app for iphoneos (arm64, unsigned)..."
rm -rf "$DERIVED_DATA"
xcodebuild \
    -project "$IOS_DIR/KresMusicIOS.xcodeproj" \
    -scheme KresMusic \
    -configuration Release \
    -sdk iphoneos \
    -arch arm64 \
    -derivedDataPath "$DERIVED_DATA" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_IDENTITY="" \
    build

APP_PATH="$DERIVED_DATA/Build/Products/Release-iphoneos/KresMusic.app"
if [ ! -d "$APP_PATH" ]; then
    echo "error: expected KresMusic.app not found at $APP_PATH" >&2
    exit 1
fi

echo "Packaging $IPA_PATH..."
STAGE_DIR="$(mktemp -d /tmp/kresmusic-ipa.XXXXXX)"
trap 'rm -rf "$STAGE_DIR"' EXIT

mkdir -p "$STAGE_DIR/Payload"
cp -R "$APP_PATH" "$STAGE_DIR/Payload/KresMusic.app"
rm -f "$IPA_PATH"
(cd "$STAGE_DIR" && zip -qry "$IPA_PATH" Payload)

ls -lh "$IPA_PATH"
echo "Done: $IPA_PATH"
