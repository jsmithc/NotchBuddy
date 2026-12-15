#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <version>   (example: $0 1.0.1)"
  exit 1
fi

RAW_VER="$1"
VERSION="${RAW_VER#v}"
TAG="v${VERSION}"
REPO="jsmithc/NotchBuddy"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "${PROJECT_DIR}"

echo "Building NotchBuddy ${TAG}..."
VERSION="${VERSION}" ./build_app.sh

ZIP_NAME="NotchBuddy-macOS.zip"
SHA_NAME="${ZIP_NAME}.sha256"
rm -f "${ZIP_NAME}" "${SHA_NAME}"
ditto -c -k --sequesterRsrc --keepParent NotchBuddy.app "${ZIP_NAME}"
shasum -a 256 "${ZIP_NAME}" > "${SHA_NAME}"

# Read GitHub token from macOS Keychain (configured via git credential-osxkeychain)
TOKEN="${GITHUB_TOKEN:-$(printf "protocol=https\nhost=github.com\n\n" | git credential-osxkeychain get | awk -F= '/^password=/{print $2}')}"
if [[ -z "${TOKEN}" ]]; then
  echo "Error: No GitHub token found. Set GITHUB_TOKEN or sign in with git."
  exit 1
fi

# Tag & push if tag doesn't exist yet
if ! git rev-parse "${TAG}" >/dev/null 2>&1; then
  git tag -a "${TAG}" -m "NotchBuddy ${TAG}"
fi
git push origin "${TAG}"

echo "Creating GitHub Release ${TAG}..."
CREATE_RESP="$(curl -fsSL -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer ${TOKEN}" \
  "https://api.github.com/repos/${REPO}/releases" \
  -d "{\"tag_name\":\"${TAG}\",\"name\":\"NotchBuddy ${TAG}\",\"generate_release_notes\":true}")"

UPLOAD_URL="$(printf '%s' "${CREATE_RESP}" | python3 -c 'import sys,json; print(json.load(sys.stdin)["upload_url"].split("{")[0])')"

echo "Uploading ${ZIP_NAME}..."
curl -fsSL -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/zip" \
  --data-binary @"${ZIP_NAME}" \
  "${UPLOAD_URL}?name=${ZIP_NAME}" >/dev/null

echo "Uploading ${SHA_NAME}..."
curl -fsSL -X POST \
  -H "Accept: application/vnd.github+json" \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: text/plain" \
  --data-binary @"${SHA_NAME}" \
  "${UPLOAD_URL}?name=${SHA_NAME}" >/dev/null

rm -f "${ZIP_NAME}" "${SHA_NAME}"
echo "Published https://github.com/${REPO}/releases/tag/${TAG}"
