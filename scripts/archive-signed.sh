#!/usr/bin/env bash
# Archives a signed build and exports a store IPA.
# Two modes: `api` (App Store Connect key, cloud signing) and `manual` (p12 + profile).
set -euo pipefail

mkdir -p build

KEY_DIR="$HOME/.appstoreconnect/private_keys"
KEY_PATH="$KEY_DIR/AuthKey_${ASC_KEY_ID:-x}.p8"

COMMON=( -project MandarinLoop.xcodeproj -scheme MandarinLoop -configuration Release
         -destination 'generic/platform=iOS' -archivePath build/MandarinLoop.xcarchive
         DEVELOPMENT_TEAM="$APPLE_TEAM_ID" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID"
         MARKETING_VERSION="$MARKETING_VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" )

# macOS bash 3.2: expand a possibly empty array with the ${arr[@]+"${arr[@]}"} idiom.
AUTH=()

if [ "${SIGNING_MODE:-api}" = "api" ]; then
  mkdir -p "$KEY_DIR"
  echo "$ASC_KEY_P8_BASE64" | base64 --decode > "$KEY_PATH"
  chmod 600 "$KEY_PATH"
  AUTH=( -allowProvisioningUpdates -authenticationKeyPath "$KEY_PATH"
         -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" )
  xcodebuild archive "${COMMON[@]}" CODE_SIGN_STYLE=Automatic ${AUTH[@]+"${AUTH[@]}"}
  STYLE=automatic
  PROFILES=""
else
  KC="$RUNNER_TEMP/build.keychain-db"
  security create-keychain -p "$KEYCHAIN_PASSWORD" "$KC"
  security set-keychain-settings -lut 21600 "$KC"
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KC"
  echo "$P12_BASE64" | base64 --decode > "$RUNNER_TEMP/cert.p12"
  security import "$RUNNER_TEMP/cert.p12" -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k "$KC"
  security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" "$KC" >/dev/null
  security list-keychain -d user -s "$KC" login.keychain-db
  mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles"
  echo "$PROFILE_BASE64" | base64 --decode > "$HOME/Library/MobileDevice/Provisioning Profiles/app.mobileprovision"
  xcodebuild archive "${COMMON[@]}" CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Apple Distribution" PROVISIONING_PROFILE_SPECIFIER="$PROFILE_NAME"
  STYLE=manual
  PROFILES="<key>provisioningProfiles</key><dict><key>${BUNDLE_ID}</key><string>${PROFILE_NAME}</string></dict><key>signingCertificate</key><string>Apple Distribution</string>"
  rm -f "$RUNNER_TEMP/cert.p12"
fi

cat > build/ExportOptions.plist <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>${APPLE_TEAM_ID}</string>
  <key>signingStyle</key><string>${STYLE}</string>
  <key>uploadSymbols</key><true/>
  ${PROFILES}
</dict></plist>
EOF

xcodebuild -exportArchive -archivePath build/MandarinLoop.xcarchive \
  -exportPath build/export -exportOptionsPlist build/ExportOptions.plist \
  ${AUTH[@]+"${AUTH[@]}"}

ls build/export/*.ipa
