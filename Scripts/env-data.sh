#!/usr/bin/env bash
# Manages isolated local data folders for non-production KresMusic environments.
# Usage:
#   Scripts/env-data.sh status <preview|staging|pentest>
#   Scripts/env-data.sh seed   <preview|staging|pentest>
#   Scripts/env-data.sh reset  <preview|staging|pentest> --yes
#
# Hard-refuses to ever touch the Production folder (~/Library/Application Support/KresMusic).
set -euo pipefail

ACTION="${1:-}"
ENV_NAME="${2:-}"
CONFIRM="${3:-}"

usage() {
    echo "Usage: $0 <status|seed|reset> <preview|staging|pentest> [--yes]" >&2
    exit 1
}

[ -n "$ACTION" ] && [ -n "$ENV_NAME" ] || usage

case "$ENV_NAME" in
    preview) FOLDER_NAME="KresMusic Preview" ;;
    staging) FOLDER_NAME="KresMusic Staging" ;;
    pentest) FOLDER_NAME="KresMusic Pentest" ;;
    production|KresMusic)
        echo "error: refusing to modify Production data folder." >&2
        exit 2
        ;;
    *)
        echo "error: unsupported environment '$ENV_NAME' (expected preview|staging|pentest)" >&2
        exit 1
        ;;
esac

SUPPORT_DIR="${KRES_APP_SUPPORT_ROOT:-$HOME/Library/Application Support}"
TARGET_DIR="$SUPPORT_DIR/$FOLDER_NAME"

# Defense in depth: ensure resolved target name is never the Production folder.
if [ "$(basename "$TARGET_DIR")" = "KresMusic" ]; then
    echo "error: resolved path targets Production folder; aborting." >&2
    exit 2
fi

case "$ACTION" in
    status)
        echo "Environment: $ENV_NAME"
        echo "Data folder: $TARGET_DIR"
        if [ -d "$TARGET_DIR" ]; then
            echo "Exists: yes"
            ls -la "$TARGET_DIR"
        else
            echo "Exists: no"
        fi
        ;;
    seed)
        mkdir -p "$TARGET_DIR/credentials" "$TARGET_DIR/home-cache" "$TARGET_DIR/widget"
        chmod 700 "$TARGET_DIR/credentials"
        cat > "$TARGET_DIR/widget/now-playing.json" << EOF
{
  "title": "Synthetic Test Track (${ENV_NAME})",
  "artist": "KresMusic QA Fixture",
  "isPlaying": false,
  "upNext": ["Sample Track Two", "Sample Track Three"]
}
EOF
        cat > "$TARGET_DIR/pending-scrobbles.json" << EOF
[]
EOF
        cat > "$TARGET_DIR/.kres-env-seeded" << EOF
env=${ENV_NAME}
seeded_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
synthetic=true
EOF
        echo "Seeded synthetic ${ENV_NAME} data in: $TARGET_DIR"
        ;;
    reset)
        if [ "$CONFIRM" != "--yes" ]; then
            echo "Refusing to wipe '$TARGET_DIR' without --yes flag." >&2
            exit 1
        fi
        if [ -d "$TARGET_DIR" ]; then
            rm -rf "$TARGET_DIR"
            echo "Reset (removed) ${ENV_NAME} data folder: $TARGET_DIR"
        else
            echo "Nothing to reset; folder does not exist: $TARGET_DIR"
        fi
        ;;
    *)
        usage
        ;;
esac
