#!/usr/bin/env bash
# Uploads the exported IPA to TestFlight with the App Store Connect API key.
set -euo pipefail

KEY_DIR="$HOME/.appstoreconnect/private_keys"
mkdir -p "$KEY_DIR"
if [ ! -f "$KEY_DIR/AuthKey_${ASC_KEY_ID}.p8" ]; then
  echo "$ASC_KEY_P8_BASE64" | base64 --decode > "$KEY_DIR/AuthKey_${ASC_KEY_ID}.p8"
  chmod 600 "$KEY_DIR/AuthKey_${ASC_KEY_ID}.p8"
fi

IPA=""
for candidate in build/export/*.ipa; do
  if [ -f "$candidate" ]; then
    IPA="$candidate"
    break
  fi
done
[ -n "$IPA" ] || { echo "No IPA in build/export" >&2; exit 1; }

xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
# If altool upload is unavailable in the selected Xcode, use Transporter (xcrun iTMSTransporter).
