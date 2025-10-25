#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="$PROJECT_ROOT/SwipeClean"
APP_ID="ai.xuming.swpi"
DEBUG_DIR="$PROJECT_ROOT/debug"
mkdir -p "$DEBUG_DIR"

# Shut down and erase booted simulators
booted_udids=$(xcrun simctl list devices | awk '/ Booted / {print $NF}' | tr -d '()')
if [[ -n "${booted_udids}" ]]; then
  for udid in $booted_udids; do
    xcrun simctl shutdown "$udid" || true
    xcrun simctl erase "$udid" || true
  done
fi

# Find latest available iOS runtime
SIM_RUNTIME="$(python3 <<'PY'
import json
import subprocess
import sys

output = subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "--json"], text=True)
data = json.loads(output)
runtimes = [
    runtime["identifier"]
    for runtime in data.get("runtimes", [])
    if runtime.get("isAvailable", True) and runtime["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS")
]
if not runtimes:
    sys.exit(1)
runtimes.sort()
print(runtimes[-1])
PY
)"

if [[ -z "$SIM_RUNTIME" ]]; then
  echo "Unable to locate an available iOS simulator runtime." >&2
  exit 1
fi

SIM_NAME="SwipeClean-Debug"
SIM_UDID=$(xcrun simctl create "$SIM_NAME" "iPhone 17" "$SIM_RUNTIME")
echo "Created simulator $SIM_NAME ($SIM_UDID) using runtime $SIM_RUNTIME"

cleanup() {
  xcrun simctl shutdown "$SIM_UDID" >/dev/null 2>&1 || true
  xcrun simctl delete "$SIM_UDID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

xcrun simctl boot "$SIM_UDID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$SIM_UDID" -b

pushd "$PROJECT_DIR" >/dev/null

echo "Building SwipeClean (Debug)..."
xcodebuild -scheme SwipeClean -configuration Debug -destination "platform=iOS Simulator,id=$SIM_UDID" clean build

echo "Clearing simulator logs..."
xcrun simctl spawn "$SIM_UDID" log erase --all >/dev/null 2>&1 || true

LOG_FILE="$DEBUG_DIR/log.txt"
: > "$LOG_FILE"

echo "Streaming device logs to $LOG_FILE"
xcrun simctl spawn "$SIM_UDID" log stream --level debug --predicate 'process == "SwipeClean"' | tee "$LOG_FILE" &
LOG_STREAM_PID=$!

LAUNCH_STATUS=0
{
  env SIMCTL_CHILD_SWC_FAKE_NOW="2025-10-23T12:00:00Z" \
    xcrun simctl launch --console-pty --terminate-running-process "$SIM_UDID" "$APP_ID" -- \
      --use-mock deterministic --factory-reset
} || LAUNCH_STATUS=$?

sleep 2
kill "$LOG_STREAM_PID" >/dev/null 2>&1 || true

if [[ $LAUNCH_STATUS -ne 0 ]]; then
  echo "App terminated with status $LAUNCH_STATUS"
  latest_crash=$(ls -t ~/Library/Logs/DiagnosticReports/SwipeClean-*.ips 2>/dev/null | head -n 1 || true)
  if [[ -n "$latest_crash" ]]; then
    cp -v "$latest_crash" "$DEBUG_DIR/last-crash.ips"
    echo "Copied crash log to $DEBUG_DIR/last-crash.ips"
  else
    echo "No SwipeClean crash report found."
  fi
  exit "$LAUNCH_STATUS"
fi

echo "App exited successfully."
popd >/dev/null
