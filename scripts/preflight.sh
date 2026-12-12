#!/usr/bin/env bash
# Checks that the variables the chosen signing mode needs are set.
# Prints only names, never values.
set -euo pipefail

MODE="${SIGNING_MODE:-api}"
MISSING=0

require() {
  local name="$1"
  local value="${!name:-}"
  if [ -z "$value" ]; then
    echo "MISSING: $name"
    MISSING=1
  fi
}

if [ "$MODE" = "api" ]; then
  for name in APPLE_TEAM_ID BUNDLE_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_BASE64; do
    require "$name"
  done
else
  for name in APPLE_TEAM_ID BUNDLE_ID P12_BASE64 P12_PASSWORD KEYCHAIN_PASSWORD PROFILE_BASE64 PROFILE_NAME; do
    require "$name"
  done
fi

# Uploading to TestFlight always needs the App Store Connect key.
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8_BASE64; do
  require "$name"
done

if [ "$MISSING" -ne 0 ]; then
  echo "Preflight failed. See docs/HANDOFF.md for the full list." >&2
  exit 1
fi

echo "Preflight OK: all required values are set (values are never printed)."
