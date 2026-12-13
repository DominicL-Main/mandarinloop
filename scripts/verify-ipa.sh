#!/usr/bin/env bash
# Fails the build when the .app is missing something the App Store or the app needs.
set -euo pipefail

IPA="${1:?usage: verify-ipa.sh <path to .ipa>}"
[ -f "$IPA" ] || { echo "No IPA at $IPA" >&2; exit 1; }

LIST=$(unzip -l "$IPA")
STATUS=0

check() {
  local pattern="$1"
  local label="$2"
  if printf '%s\n' "$LIST" | grep -qF "$pattern"; then
    echo "OK      $label"
  else
    echo "MISSING $label ($pattern)"
    STATUS=1
  fi
}

check "Payload/MandarinLoop.app/Info.plist" "Info.plist"
check "Payload/MandarinLoop.app/MandarinLoop" "app binary"
check "Payload/MandarinLoop.app/Assets.car" "asset catalog (app icon and colors)"
check "Payload/MandarinLoop.app/PrivacyInfo.xcprivacy" "privacy manifest"
check "Payload/MandarinLoop.app/lemmas_seed.json" "seed lemmas"
check "Payload/MandarinLoop.app/clips_seed.json" "seed clips"
check "Payload/MandarinLoop.app/lessons_unit1.json" "seed lessons"
check "Payload/MandarinLoop.app/roleplays.json" "scripted role-plays"
check "Payload/MandarinLoop.app/tone_pairs.json" "tone pairs"
check "Payload/MandarinLoop.app/ai_defaults.json" "AI defaults"
check "Payload/MandarinLoop.app/Localizable.loctable" "compiled localisation catalog"

exit "$STATUS"
