#!/usr/bin/env bash
# Create (or reuse) the GitHub repository and push `main` to it.
#
# The token is read from $GH_TOKEN, or from a file given as $1, or from
# $TEMP/mandarinloop_token. The token is never printed and never written
# into the repository.
#
# Usage:
#   GH_TOKEN=... scripts/push-to-github.sh
#   scripts/push-to-github.sh /path/to/token-file
#
# Environment:
#   REPO_NAME  repository name (default: mandarinloop)
#   PRIVATE    "true" for a private repo (default: false)
#   FORGET     "1" deletes the token file after a successful push
set -euo pipefail

REPO_NAME="${REPO_NAME:-mandarinloop}"
PRIVATE="${PRIVATE:-false}"
DESCRIPTION="Offline-first Mandarin learning app for iPhone"
TOKEN_FILE="${TEMP:-/tmp}/mandarinloop_token"

TOKEN="${GH_TOKEN:-}"
if [ -z "$TOKEN" ] && [ -n "${1:-}" ] && [ -f "$1" ]; then
  TOKEN="$(tr -d '\r\n' < "$1")"
  TOKEN_FILE="$1"
fi
if [ -z "$TOKEN" ] && [ -f "$TOKEN_FILE" ]; then
  TOKEN="$(tr -d '\r\n' < "$TOKEN_FILE")"
fi

if [ -z "$TOKEN" ]; then
  echo "No token found. Set GH_TOKEN, or write it to $TOKEN_FILE." >&2
  exit 1
fi

if ! git rev-parse --verify main >/dev/null 2>&1; then
  echo "Branch main does not exist here. Run this from the repo root." >&2
  exit 1
fi

# Keep the token out of the process list: curl reads its headers from stdin.
api() {
  local method="$1" path="$2" body="${3:-}"
  if [ -n "$body" ]; then
    printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\n' "$TOKEN" \
      | curl -sS -X "$method" -K - -d "$body" "https://api.github.com$path"
  else
    printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\n' "$TOKEN" \
      | curl -sS -X "$method" -K - "https://api.github.com$path"
  fi
}

json_field() {
  # json_field <json-on-stdin> <dotted.path> — prints "" when absent
  python -c 'import json,sys
try:
    d = json.load(sys.stdin)
except Exception:
    print(""); raise SystemExit
for part in sys.argv[1].split("."):
    if not isinstance(d, dict) or part not in d:
        print(""); raise SystemExit
    d = d[part]
print(d if isinstance(d, str) else json.dumps(d))' "$1"
}

USER_JSON="$(api GET /user)"
LOGIN="$(printf '%s' "$USER_JSON" | json_field login)"
if [ -z "$LOGIN" ]; then
  MSG="$(printf '%s' "$USER_JSON" | json_field message)"
  echo "GitHub rejected the token: ${MSG:-unknown error}" >&2
  echo "The token needs repo contents write access (and the workflow scope for .github/workflows)." >&2
  exit 1
fi
echo "Authenticated as $LOGIN"

REPO_JSON="$(api GET "/repos/$LOGIN/$REPO_NAME")"
if [ -n "$(printf '%s' "$REPO_JSON" | json_field full_name)" ]; then
  echo "Repository $LOGIN/$REPO_NAME already exists; reusing it."
else
  echo "Creating repository $LOGIN/$REPO_NAME (private=$PRIVATE)"
  CREATED="$(api POST /user/repos "$(printf '{"name":"%s","private":%s,"description":"%s","has_issues":true,"has_wiki":false,"auto_init":false}' \
    "$REPO_NAME" "$PRIVATE" "$DESCRIPTION")")"
  if [ -z "$(printf '%s' "$CREATED" | json_field full_name)" ]; then
    MSG="$(printf '%s' "$CREATED" | json_field message)"
    echo "Could not create the repository: ${MSG:-unknown error}" >&2
    exit 1
  fi
fi

URL="https://github.com/$LOGIN/$REPO_NAME.git"
if git remote get-url origin >/dev/null 2>&1; then
  git remote set-url origin "$URL"
else
  git remote add origin "$URL"
fi
echo "Remote origin -> $URL"

export GH_PUSH_TOKEN="$TOKEN"
git -c credential.helper= \
    -c credential.helper='!f() { echo "username=x-access-token"; echo "password=$GH_PUSH_TOKEN"; }; f' \
    push -u origin main

if [ -f "$TOKEN_FILE" ] && [ "${FORGET:-0}" = "1" ]; then
  rm -f "$TOKEN_FILE"
  echo "Removed the temporary token file."
elif [ -f "$TOKEN_FILE" ]; then
  echo "Token file kept at $TOKEN_FILE (set FORGET=1 to remove it)."
fi

cat <<EOF

Pushed main to https://github.com/$LOGIN/$REPO_NAME
CI run: https://github.com/$LOGIN/$REPO_NAME/actions
EOF
