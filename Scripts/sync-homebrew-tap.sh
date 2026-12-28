#!/usr/bin/env bash
set -euo pipefail

# Updates Casks/kresmusic.rb in PhxpL/homebrew-tap directly (single source of truth).
# Usage: Scripts/sync-homebrew-tap.sh <version> <dmg-sha256>
VERSION="${1:-}"
SHA256="${2:-}"

if [ -z "$VERSION" ] || [ -z "$SHA256" ]; then
    echo "usage: $0 <version> <dmg-sha256>" >&2
    exit 1
fi

TMP_CASK="$(mktemp)"
trap 'rm -f "$TMP_CASK"' EXIT

cat > "$TMP_CASK" << RUBY
cask "kresmusic" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/PhxpL/Kres-Music/releases/download/v#{version}/KresMusic.dmg"
  name "KresMusic"
  desc "Open-source native macOS player for YouTube Music with synced lyrics"
  homepage "https://phxpl.github.io/Kres-Music/"

  depends_on arch: :arm64
  depends_on macos: ">= :tahoe"

  app "KresMusic.app"

  zap trash: [
    "~/Library/Application Support/KresMusic",
    "~/Library/Preferences/com.kresmusic.player.plist",
  ]
end
RUBY

REMOTE_SHA="$(gh api repos/PhxpL/homebrew-tap/contents/Casks/kresmusic.rb --jq '.sha')"
CONTENT="$(base64 -i "$TMP_CASK" | tr -d '\n')"

gh api --method PUT repos/PhxpL/homebrew-tap/contents/Casks/kresmusic.rb \
    -f message="chore(kresmusic): bump to v${VERSION}" \
    -f content="$CONTENT" \
    -f sha="$REMOTE_SHA" \
    --jq '.commit.sha + " " + .commit.message'

echo "Updated PhxpL/homebrew-tap to v${VERSION}."
