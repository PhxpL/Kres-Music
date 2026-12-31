#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
KRES_ENV="${KRES_ENV:-production}"
case "$KRES_ENV" in
  production)
    DEFAULT_APP_NAME="KresMusic"
    DEFAULT_DMG_NAME="KresMusic.dmg"
    ;;
  preview)
    DEFAULT_APP_NAME="KresMusic Preview"
    DEFAULT_DMG_NAME="KresMusic-Preview.dmg"
    ;;
  staging)
    DEFAULT_APP_NAME="KresMusic Staging"
    DEFAULT_DMG_NAME="KresMusic-Staging.dmg"
    ;;
  pentest)
    DEFAULT_APP_NAME="KresMusic Pentest"
    DEFAULT_DMG_NAME="KresMusic-Pentest.dmg"
    ;;
  *)
    echo "error: unsupported KRES_ENV='$KRES_ENV' (expected preview|staging|pentest|production)" >&2
    exit 1
    ;;
esac
APP_NAME="${KRES_APP_NAME:-$DEFAULT_APP_NAME}"
APP_BUNDLE_NAME="${APP_NAME}.app"
APP_PATH="${KRES_OUTPUT_APP:-$ROOT_DIR/build/${APP_BUNDLE_NAME}}"
DMG_PATH="${KRES_OUTPUT_DMG:-$ROOT_DIR/build/${DEFAULT_DMG_NAME}}"
RW_DMG_DIR="$(mktemp -d /tmp/kresmusic-rw.XXXXXX)"
RW_DMG_PATH="$RW_DMG_DIR/KresMusic-rw.dmg"
VOLUME_NAME="$APP_NAME"
STAGE_DIR="$(mktemp -d /tmp/kresmusic-dmg.XXXXXX)"
MOUNT_DIR=""

BG_ASSET="$ROOT_DIR/Resources/dmg-background.tiff"
VOL_ICON="$ROOT_DIR/Resources/AppIcon.icns"
README_SRC="$ROOT_DIR/Resources/dmg-readme.txt"

cleanup() {
  if [[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
  fi
  rm -rf "$RW_DMG_DIR" "$STAGE_DIR"
}
trap cleanup EXIT

# Always built again, so an old app never ends up in a new DMG.
echo "Building ${APP_BUNDLE_NAME} first (env: ${KRES_ENV})..."
KRES_ENV="$KRES_ENV" KRES_APP_NAME="$APP_NAME" KRES_OUTPUT_APP="$APP_PATH" bash "$ROOT_DIR/Scripts/bundle-app.sh"

echo "Verifying code signature..."
codesign --verify --deep --strict "$APP_PATH"

APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist")"
BG_TO_COPY="$BG_ASSET"
if [[ "$KRES_ENV" == "production" ]]; then
  echo "Generating DMG installer background for v${APP_VERSION}..."
  swift "$ROOT_DIR/Scripts/generate-dmg-background.swift" "$APP_VERSION" "$BG_ASSET"
else
  BG_TO_COPY="$STAGE_DIR/background.tiff"
  echo "Generating isolated DMG installer background for v${APP_VERSION} (${KRES_ENV})..."
  swift "$ROOT_DIR/Scripts/generate-dmg-background.swift" "${APP_VERSION}-${KRES_ENV}" "$BG_TO_COPY"
fi

echo "Staging ${APP_BUNDLE_NAME}, Applications shortcut, and assets..."
ditto "$APP_PATH" "$STAGE_DIR/${APP_BUNDLE_NAME}"
ln -s /Applications "$STAGE_DIR/Applications"

if [[ -f "$BG_TO_COPY" ]]; then
  mkdir -p "$STAGE_DIR/.background"
  cp "$BG_TO_COPY" "$STAGE_DIR/.background/background.tiff"
  [[ "$BG_TO_COPY" != "$BG_ASSET" ]] && rm -f "$BG_TO_COPY"
fi

if [[ -f "$VOL_ICON" ]]; then
  cp "$VOL_ICON" "$STAGE_DIR/.VolumeIcon.icns"
fi

if [[ -f "$README_SRC" ]]; then
  cp "$README_SRC" "$STAGE_DIR/README.txt"
fi

# Calculate generous writable image size (app size + 64 MB headroom)
APP_MB="$(du -sm "$STAGE_DIR" | awk '{print $1}')"
IMAGE_MB="$((APP_MB + 64))"

echo "Creating temporary writable DMG (${IMAGE_MB} MB)..."
rm -f "$RW_DMG_PATH"
# Remove unused -fsargs so custom volume icon attributes work identically across macOS releases
hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGE_DIR" \
  -fs HFS+ \
  -format UDRW \
  -size "${IMAGE_MB}m" \
  "$RW_DMG_PATH" >/dev/null

echo "Mounting writable DMG to apply custom layout..."
MOUNT_DIR="/Volumes/${VOLUME_NAME}"
if [[ -d "$MOUNT_DIR" ]]; then
  hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
  sleep 1
fi
hdiutil attach -readwrite -noverify -noautoopen -mountpoint "$MOUNT_DIR" "$RW_DMG_PATH" >/dev/null

if [[ -d "$MOUNT_DIR/.background" ]] && command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "$MOUNT_DIR/.background"
fi

# Apply Finder window appearance, background, icon sizes, and exact positions
if [[ -f "$MOUNT_DIR/.background/background.tiff" ]]; then
  echo "Styling Finder installer window..."
  BG_FILE="$MOUNT_DIR/.background/background.tiff"
  osascript <<EOF
with timeout of 25 seconds
  tell application "Finder"
    set dmgFolder to POSIX file "$MOUNT_DIR" as alias
    set bgAlias to POSIX file "$BG_FILE" as alias
    open dmgFolder
    set win to container window of dmgFolder
    set current view of win to icon view
    set toolbar visible of win to false
    set statusbar visible of win to false
    set sidebar width of win to 0
    -- Inner canvas: 660x420 (+28px macOS titlebar = 448px height)
    set bounds of win to {380, 220, 1040, 668}
    set viewOptions to icon view options of win
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 112
    set text size of viewOptions to 13
    set background picture of viewOptions to bgAlias
    set position of item "${APP_BUNDLE_NAME}" of win to {185, 206}
    set position of item "Applications" of win to {475, 206}
    try
      set position of item "README.txt" of win to {330, 560}
    end try
    close win
    open dmgFolder
    delay 1
    update dmgFolder without registering applications
    delay 1
    close (container window of dmgFolder)
  end tell
end timeout
EOF
fi

# Apply custom volume icon AFTER Finder finishes (Finder on recent macOS clears .VolumeIcon.icns during open/update)
if [[ -f "$VOL_ICON" ]]; then
  echo "Applying custom volume icon..."
  rm -f "$MOUNT_DIR/.VolumeIcon.icns"
  cp "$VOL_ICON" "$MOUNT_DIR/.VolumeIcon.icns"
  if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$MOUNT_DIR"
    SetFile -a V "$MOUNT_DIR/.VolumeIcon.icns"
  fi
fi

# Ensure Spotlight doesn't index the DMG and flush DS_Store cleanly
chmod -Rf go-w "$MOUNT_DIR" >/dev/null 2>&1 || true
sync
sleep 2

echo "Detaching writable DMG..."
hdiutil detach "$MOUNT_DIR" >/dev/null
MOUNT_DIR=""

echo "Compressing final $(basename "$DMG_PATH")..."
rm -f "$DMG_PATH"
hdiutil convert "$RW_DMG_PATH" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH" >/dev/null

echo "Verifying $(basename "$DMG_PATH")..."
hdiutil verify "$DMG_PATH"
ls -lh "$DMG_PATH"

if [[ "${1:-}" == "--install" ]]; then
  if [[ "$KRES_ENV" != "production" ]]; then
    echo "Installing ${APP_BUNDLE_NAME} into /Applications (side-by-side with Production)..."
  else
    echo "Installing ${APP_BUNDLE_NAME} into /Applications..."
  fi
  rm -rf "/Applications/${APP_BUNDLE_NAME}"
  ditto "$APP_PATH" "/Applications/${APP_BUNDLE_NAME}"
  codesign --verify --deep --strict "/Applications/${APP_BUNDLE_NAME}"
  echo "Installed: /Applications/${APP_BUNDLE_NAME}"
fi

echo "Done: $DMG_PATH"
