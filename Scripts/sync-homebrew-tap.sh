#!/usr/bin/env bash
set -euo pipefail

# Syncs Casks/kresmusic.rb from this repo to PhxpL/homebrew-tap and verifies exact match.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CASK_FILE="$ROOT_DIR/Casks/kresmusic.rb"
VERSION="$(awk -F'"' '/^[[:space:]]*version[[:space:]]*"/ { print $2; exit }' "$CASK_FILE")"

if [ -z "$VERSION" ]; then
    echo "error: could not parse version from $CASK_FILE" >&2
    exit 1
fi

REMOTE_SHA="$(gh api repos/PhxpL/homebrew-tap/contents/Casks/kresmusic.rb --jq '.sha')"
CONTENT="$(base64 -i "$CASK_FILE" | tr -d '\n')"

gh api --method PUT repos/PhxpL/homebrew-tap/contents/Casks/kresmusic.rb \
    -f message="chore(kresmusic): bump to v${VERSION}" \
    -f content="$CONTENT" \
    -f sha="$REMOTE_SHA" \
    --jq '.commit.sha + " " + .commit.message'

diff -u "$CASK_FILE" <(gh api repos/PhxpL/homebrew-tap/contents/Casks/kresmusic.rb --jq '.content' | base64 -d)
echo "Synced PhxpL/homebrew-tap to v${VERSION} (exact match)."
