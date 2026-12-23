#!/usr/bin/env bash
# Builds the iPhone and iPad app into build/ios. Nothing is signed.
# Usage: build-ios.sh [device|simulator]
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_FOLDER="$ROOT_DIR/Apps/iOS"
FRAMEWORK="$ROOT_DIR/build/KresCoreFFI.xcframework"

case "${1:-device}" in
    device) PLATFORM="iOS"; PRODUCTS="Release-iphoneos"; CONFIGURATION="Release" ;;
    simulator) PLATFORM="iOS Simulator"; PRODUCTS="Debug-iphonesimulator"; CONFIGURATION="Debug" ;;
    *) echo "usage: $0 [device|simulator]" >&2; exit 1 ;;
esac

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "error: xcodegen not found. Install it with: brew install xcodegen" >&2
    exit 1
fi
if [ ! -d "$FRAMEWORK/ios-arm64" ] || [ ! -d "$FRAMEWORK/ios-arm64-simulator" ]; then
    "$ROOT_DIR/Scripts/build-rust.sh" --ios
fi

# The Mac's script has the version, so there is one place to change it.
number() { sed -n "s/^$1=\"\(.*\)\"$/\1/p" "$ROOT_DIR/Scripts/assemble-app.sh"; }
export KRES_VERSION KRES_BUILD
KRES_VERSION="$(number VERSION)"
KRES_BUILD="$(number BUILD)"
if [ -z "$KRES_VERSION" ] || [ -z "$KRES_BUILD" ]; then
    echo "error: no VERSION or BUILD in Scripts/assemble-app.sh" >&2
    exit 1
fi

# One icon for every system. iOS does not hand it to the app, so the app has it as a picture too.
for images in AppIcon.appiconset Logo.imageset; do
    cp "$ROOT_DIR/Resources/AppIcon.png" "$APP_FOLDER/App/Assets.xcassets/$images/AppIcon.png"
done

xcodegen generate --quiet --spec "$APP_FOLDER/project.yml"
xcodebuild -quiet \
    -project "$APP_FOLDER/KresMusic.xcodeproj" -scheme KresMusic \
    -configuration "$CONFIGURATION" -destination "generic/platform=$PLATFORM" \
    -derivedDataPath "$ROOT_DIR/build/ios" ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build

echo "Done: $ROOT_DIR/build/ios/Build/Products/$PRODUCTS/KresMusic.app"
