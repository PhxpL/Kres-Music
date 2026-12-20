#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="$ROOT_DIR/build/KresMusic.app"
DMG_PATH="$ROOT_DIR/build/KresMusic.dmg"
STAGE_DIR="$(mktemp -d /tmp/kresmusic-dmg.XXXXXX)"

trap 'rm -rf "$STAGE_DIR"' EXIT

if [[ ! -d "$APP_PATH" ]]; then
  echo "Building KresMusic.app first..."
  bash "$ROOT_DIR/Scripts/bundle-app.sh"
fi

echo "Verifying code signature..."
codesign --verify --deep --strict "$APP_PATH"

echo "Staging KresMusic.app + Applications shortcut..."
ditto "$APP_PATH" "$STAGE_DIR/KresMusic.app"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating KresMusic.dmg..."
rm -f "$DMG_PATH"
if command -v diskutil >/dev/null 2>&1 && diskutil image create --help >/dev/null 2>&1; then
  diskutil image create from "$STAGE_DIR" --volumeName "KresMusic" --format UDZO "$DMG_PATH"
else
  hdiutil create -volname "KresMusic" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH"
fi

echo "Verifying KresMusic.dmg..."
hdiutil verify "$DMG_PATH"
ls -lh "$DMG_PATH"

if [[ "${1:-}" == "--install" ]]; then
  echo "Installing KresMusic.app into /Applications..."
  rm -rf /Applications/KresMusic.app
  ditto "$APP_PATH" /Applications/KresMusic.app
  codesign --verify --deep --strict /Applications/KresMusic.app
  echo "Installed: /Applications/KresMusic.app"
fi

echo "Done: $DMG_PATH"
