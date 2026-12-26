#!/usr/bin/env bash
# Builds KresMusic, puts it in /Applications and opens it again.
# It closes a running KresMusic, so the music stops.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="/Applications/KresMusic.app"
RUNNING="^$APP/Contents/MacOS/Rush"

# Build first: if it fails, the installed app keeps running.
"$ROOT_DIR/Scripts/bundle-app.sh"

if pkill -f "$RUNNING"; then
    for _ in $(seq 50); do
        pgrep -f "$RUNNING" >/dev/null || break
        sleep 0.1
    done
    if pgrep -f "$RUNNING" >/dev/null; then
        echo "KresMusic did not close. Quit it, then run this again." >&2
        exit 1
    fi
fi

rm -rf "$APP"
ditto "$ROOT_DIR/build/KresMusic.app" "$APP"
codesign --verify --deep --strict "$APP"
open "$APP"
echo "Installed and opened: $APP"
