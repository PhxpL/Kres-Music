#!/usr/bin/env bash
# Puts a finished `swift build` together as a signed .app with its widget, languages and Siri actions.
# Usage: assemble-app.sh <folder with the binaries> <Debug|Release> <path of the .app>
# KRES_ENV (preview|staging|pentest|production) isolates bundle ID, app name, widget folder and data folder.
# KRES_BUNDLE_ID and KRES_APP_NAME override those defaults if set.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_DIR="$1"
CONFIGURATION="$2"
APP_DIR="$3"

VERSION="1.5.1"
BUILD="20"
KRES_ENV="${KRES_ENV:-production}"
case "$KRES_ENV" in
    production)
        DEFAULT_BUNDLE_ID="com.kresmusic.player"
        DEFAULT_APP_NAME="KresMusic"
        DATA_FOLDER="KresMusic"
        ;;
    preview)
        DEFAULT_BUNDLE_ID="com.kresmusic.player.preview"
        DEFAULT_APP_NAME="KresMusic Preview"
        DATA_FOLDER="KresMusic Preview"
        ;;
    staging)
        DEFAULT_BUNDLE_ID="com.kresmusic.player.staging"
        DEFAULT_APP_NAME="KresMusic Staging"
        DATA_FOLDER="KresMusic Staging"
        ;;
    pentest)
        DEFAULT_BUNDLE_ID="com.kresmusic.player.pentest"
        DEFAULT_APP_NAME="KresMusic Pentest"
        DATA_FOLDER="KresMusic Pentest"
        ;;
    *)
        echo "error: unsupported KRES_ENV='$KRES_ENV' (expected preview|staging|pentest|production)" >&2
        exit 1
        ;;
esac
BUNDLE_ID="${KRES_BUNDLE_ID:-$DEFAULT_BUNDLE_ID}"
APP_NAME="${KRES_APP_NAME:-$DEFAULT_APP_NAME}"

CONTENTS_DIR="$APP_DIR/Contents"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
WIDGET_DIR="$CONTENTS_DIR/PlugIns/KresWidget.appex"
WIDGET_RESOURCES_DIR="$WIDGET_DIR/Contents/Resources"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

rm -rf "$APP_DIR"
mkdir -p "$CONTENTS_DIR/MacOS" "$RESOURCES_DIR" "$WIDGET_DIR/Contents/MacOS" "$WIDGET_RESOURCES_DIR"
cp "$BIN_DIR/Rush" "$CONTENTS_DIR/MacOS/Rush"
cp "$BIN_DIR/KresWidget" "$WIDGET_DIR/Contents/MacOS/KresWidget"
cp -R "$ROOT_DIR/WebRemote" "$RESOURCES_DIR/WebRemote"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
for logo in KresLogoWhite.png KresLogoBlack.png KresLogoTemplate.png; do
    if [ -f "$ROOT_DIR/Resources/$logo" ]; then
        cp "$ROOT_DIR/Resources/$logo" "$RESOURCES_DIR/$logo"
    fi
done
if [ -f "$ROOT_DIR/Resources/KresLogoWhite.png" ]; then
    cp "$ROOT_DIR/Resources/KresLogoWhite.png" "$WIDGET_RESOURCES_DIR/KresLogoWhite.png"
fi
cp "$ROOT_DIR/LICENSE" "$ROOT_DIR/THIRD_PARTY_NOTICES.md" "$RESOURCES_DIR/"

# Languages for the main app. KresWidget keeps its own minimal literals instead of
# duplicating ~1.2 MB of unrelated full-app strings into the extension bundle.
for catalog in "$ROOT_DIR"/Resources/*.xcstrings; do
    [ -e "$catalog" ] || continue
    xcrun xcstringstool compile "$catalog" --output-directory "$RESOURCES_DIR"
done

shared_info() {
    cat << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD</string>
    <key>KresEnvironment</key>
    <string>$KRES_ENV</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
PLIST
}

{
    shared_info
    cat << PLIST
    <key>CFBundleExecutable</key>
    <string>Rush</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>KresMusic uses the microphone for karaoke scoring and to recognize songs playing around you.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>KresMusic uses your local network when phones are allowed to control playback.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST
} > "$CONTENTS_DIR/Info.plist"

{
    shared_info
    cat << PLIST
    <key>CFBundleExecutable</key>
    <string>KresWidget</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID.widget</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
PLIST
} > "$WIDGET_DIR/Contents/Info.plist"
plutil -lint -s "$CONTENTS_DIR/Info.plist" "$WIDGET_DIR/Contents/Info.plist"

# Siri, Shortcuts and the widget's buttons find their actions through this description,
# which Xcode would write and `swift build` does not.
describe_intents() {
    local module="$1" output="$2"
    # Swift's build folder for a module ends in -p for a program and in -t for a library, and some
    # versions of Swift leave the ending out.
    local builds="$BIN_DIR/../../Intermediates.noindex/Rush.build/$CONFIGURATION"
    local objects="" name
    for name in "$module-p" "$module-t" "$module"; do
        [ -d "$builds/$name.build/Objects-normal/arm64" ] || continue
        objects="$builds/$name.build/Objects-normal/arm64"
        break
    done
    if [ -z "$objects" ]; then
        echo "error: no build folder for $module in $builds. Found instead:" >&2
        find "$BIN_DIR/../.." -maxdepth 5 -name "$module*" >&2 || true
        find "$BIN_DIR/../.." -name '*.swiftconstvalues' >&2 || true
        return 1
    fi
    find "$ROOT_DIR/Sources/$module" -name '*.swift' > "$WORK_DIR/$module.sources"
    # A release build has one file for the whole module, a debug build one for each source file.
    if [ -e "$objects/$module-primary.swiftconstvalues" ]; then
        echo "$objects/$module-primary.swiftconstvalues"
    else
        find "$objects" -name '*.swiftconstvalues'
    fi > "$WORK_DIR/$module.values"
    xcrun appintentsmetadataprocessor \
        --output "$output" \
        --toolchain-dir "$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")" \
        --module-name "$module" \
        --sdk-root "$(xcrun --sdk macosx --show-sdk-path)" \
        --xcode-version "$(xcodebuild -version | awk '/Build version/ { print $3 }')" \
        --platform-family macOS \
        --deployment-target 26.0 \
        --target-triple arm64-apple-macos26.0 \
        --source-file-list "$WORK_DIR/$module.sources" \
        --swift-const-vals-list "$WORK_DIR/$module.values" \
        --force > "$WORK_DIR/$module.log" 2>&1 || { cat "$WORK_DIR/$module.log"; return 1; }
    [ -d "$output/Metadata.appintents" ] || { cat "$WORK_DIR/$module.log"; echo "No actions found in $module"; return 1; }
}
describe_intents KresUI "$RESOURCES_DIR"
describe_intents KresWidget "$WIDGET_RESOURCES_DIR"

# Strip local symbols from Release binaries before signing (~19 MB smaller for Rush).
if [ "$CONFIGURATION" = "Release" ]; then
    strip -x "$CONTENTS_DIR/MacOS/Rush"
    strip -x "$WIDGET_DIR/Contents/MacOS/KresWidget"
fi

# From the inside out: signing the app with --deep would drop the widget's entitlements.
# Template a temporary entitlements file for non-production environments so the widget
# can only read its own isolated Application Support folder.
WIDGET_ENTITLEMENTS="$WORK_DIR/widget.entitlements"
sed "s|/Library/Application Support/KresMusic/widget/|/Library/Application Support/${DATA_FOLDER}/widget/|g" \
    "$ROOT_DIR/Scripts/widget.entitlements" > "$WIDGET_ENTITLEMENTS"
plutil -lint -s "$WIDGET_ENTITLEMENTS"
codesign --force --sign - --entitlements "$WIDGET_ENTITLEMENTS" "$WIDGET_DIR"
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
