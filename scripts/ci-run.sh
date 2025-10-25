#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="$PROJECT_ROOT/SwipeClean"
cd "$PROJECT_DIR"

SCHEME="SwipeClean"
SIM_DEVICE_NAME="SwipeClean-CI"
SIM_RUNTIME="$(python3 - <<'PY'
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
  echo "Unable to find an available iOS simulator runtime." >&2
  exit 1
fi

DEVICE_ID="$(xcrun simctl create "$SIM_DEVICE_NAME" "iPhone 17" "$SIM_RUNTIME")"
echo "Created simulator $SIM_DEVICE_NAME with id $DEVICE_ID using runtime $SIM_RUNTIME"

cleanup() {
  xcrun simctl shutdown "$DEVICE_ID" >/dev/null 2>&1 || true
  xcrun simctl delete "$DEVICE_ID" >/dev/null 2>&1 || true
}
trap cleanup EXIT

boot_simulator() {
  xcrun simctl boot "$DEVICE_ID" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$DEVICE_ID" -b
}

boot_simulator

echo ":: Build ::"
xcodebuild -scheme "$SCHEME" -destination "platform=iOS Simulator,id=$DEVICE_ID" clean build

echo ":: Unit Tests ::"
xcodebuild test \
  -scheme "$SCHEME" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -only-testing:SwipeCleanTests \
  -parallel-testing-enabled NO

echo ":: Reset simulator ::"
xcrun simctl shutdown "$DEVICE_ID"
xcrun simctl erase "$DEVICE_ID"
boot_simulator

echo ":: UI Tests ::"
xcodebuild test \
  -scheme "$SCHEME" \
  -destination "platform=iOS Simulator,id=$DEVICE_ID" \
  -only-testing:SwipeCleanUITests \
  -parallel-testing-enabled NO
