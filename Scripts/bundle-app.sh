#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
elif [ -z "${SDKROOT:-}" ] && [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
fi

# Named because Xcode 26 would use an older build system, which leaves out what assemble-app.sh
# needs for Siri and the widget.
SWIFT_BUILD_FLAGS=(--build-system swiftbuild)
if [ -n "${SWIFT_BUILD_EXTRA_FLAGS:-}" ]; then
    # shellcheck disable=SC2206
    SWIFT_BUILD_FLAGS+=(${SWIFT_BUILD_EXTRA_FLAGS})
fi

echo "Building Rust core (KresCoreFFI.xcframework)..."
"$ROOT_DIR/Scripts/build-rust.sh"

# Avoid stale/locked XCBuildData SQLite cache ("disk I/O error") on Command Line Tools
rm -rf "$ROOT_DIR/.build/out/Intermediates.noindex/XCBuildData"

echo "Building Rush (arm64 Release)..."
swift build -c release --arch arm64 "${SWIFT_BUILD_FLAGS[@]}"

KRES_ENV="${KRES_ENV:-production}"
case "$KRES_ENV" in
    production) DEFAULT_APP_NAME="KresMusic" ;;
    preview)    DEFAULT_APP_NAME="KresMusic Preview" ;;
    staging)    DEFAULT_APP_NAME="KresMusic Staging" ;;
    pentest)    DEFAULT_APP_NAME="KresMusic Pentest" ;;
    *)
        echo "error: unsupported KRES_ENV='$KRES_ENV' (expected preview|staging|pentest|production)" >&2
        exit 1
        ;;
esac
APP_NAME="${KRES_APP_NAME:-$DEFAULT_APP_NAME}"
BIN_DIR="$(swift build -c release --arch arm64 "${SWIFT_BUILD_FLAGS[@]}" --show-bin-path)"
APP_DIR="${KRES_OUTPUT_APP:-$ROOT_DIR/build/${APP_NAME}.app}"

echo "Assembling ${APP_NAME}.app (env: ${KRES_ENV}) with its widget, languages and Siri actions..."
KRES_ENV="$KRES_ENV" "$ROOT_DIR/Scripts/assemble-app.sh" "$BIN_DIR" Release "$APP_DIR"

echo "Done: $APP_DIR"
