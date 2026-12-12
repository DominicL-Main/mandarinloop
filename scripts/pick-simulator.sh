#!/usr/bin/env bash
# Prints SIM_UDID=<udid> for the first available iPhone simulator.
# Never hardcode a simulator name: names change between Xcode versions.
set -euo pipefail

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
pick = ""
for runtime in sorted(devices):
    if "iOS" not in runtime:
        continue
    for device in devices[runtime]:
        if device.get("isAvailable") and device["name"].startswith("iPhone"):
            pick = device["udid"]
if not pick:
    sys.exit(1)
print(pick)')

[ -n "$UDID" ] || { echo "No iPhone simulator found" >&2; exit 1; }
echo "SIM_UDID=$UDID"
