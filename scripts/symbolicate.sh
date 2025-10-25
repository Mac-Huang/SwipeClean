#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEBUG_DIR="$PROJECT_ROOT/debug"
CRASH_FILE="$DEBUG_DIR/last-crash.ips"
OUTPUT_FILE="$DEBUG_DIR/last-crash.symbolicated.txt"

if [[ ! -f "$CRASH_FILE" ]]; then
  echo "Crash file not found at $CRASH_FILE" >&2
  exit 1
fi

DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
SYMBOLICATE="$DEVELOPER_DIR/../SharedFrameworks/DVTFoundation.framework/Versions/A/Resources/symbolicatecrash"
if [[ ! -x "$SYMBOLICATE" ]]; then
  echo "Unable to locate symbolicatecrash tool." >&2
  exit 1
fi

APP_PATH=$(find ~/Library/Developer/Xcode/DerivedData -path "*/Build/Products/Debug-iphonesimulator/SwipeClean.app" -print | sort | tail -n 1)
DSYM_PATH=$(find ~/Library/Developer/Xcode/DerivedData -path "*/Build/Products/Debug-iphonesimulator/SwipeClean.app.dSYM" -print | sort | tail -n 1)

if [[ -z "$APP_PATH" || -z "$DSYM_PATH" ]]; then
  echo "Unable to locate compiled app or dSYM for SwipeClean." >&2
  exit 1
fi

echo "Symbolicating $CRASH_FILE..."
"$SYMBOLICATE" "$CRASH_FILE" "$APP_PATH" "$DSYM_PATH" > "$OUTPUT_FILE"
echo "Symbolicated crash written to $OUTPUT_FILE"
