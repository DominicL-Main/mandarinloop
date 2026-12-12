#!/usr/bin/env bash
# Builds an unsigned .ipa for sideloading tools or for later re-signing.
# Needs no Apple account.
set -euo pipefail

rm -rf build
mkdir -p build/Payload

xcodebuild archive -project MandarinLoop.xcodeproj -scheme MandarinLoop \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/MandarinLoop.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  CURRENT_PROJECT_VERSION="${BUILD_NUMBER:-1}"

APP=""
for candidate in build/MandarinLoop.xcarchive/Products/Applications/*.app; do
  if [ -d "$candidate" ]; then
    APP="$candidate"
    break
  fi
done
[ -n "$APP" ] || { echo "No .app in archive" >&2; exit 1; }

cp -R "$APP" build/Payload/
( cd build && zip -qry MandarinLoop-unsigned.ipa Payload )
scripts/verify-ipa.sh build/MandarinLoop-unsigned.ipa
