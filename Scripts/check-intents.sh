#!/usr/bin/env bash
# Fails when an app has lost an action that Siri, Shortcuts or people's own shortcuts use.
# Usage: check-intents.sh <path of the .app>
set -euo pipefail

python3 - "$1/Contents/Resources/Metadata.appintents/extract.actionsdata" << 'PYTHON'
import json
import sys

expected = {
    "CurrentSongIntent", "DesktopLyricsIntent", "LikeSongIntent", "NextSongIntent",
    "PlayPauseIntent", "PlaySongIntent", "PreviousSongIntent", "PrivateSessionIntent",
}
with open(sys.argv[1]) as file:
    found = json.load(file)
actions = set(found["actions"])
if actions != expected:
    sys.exit(f"Missing actions: {sorted(expected - actions)}. Unexpected: {sorted(actions - expected)}")
if len(found["autoShortcuts"]) != 6:
    sys.exit(f"Expected 6 shortcuts, found {len(found['autoShortcuts'])}")
print("All 8 actions and 6 shortcuts are there")
PYTHON
