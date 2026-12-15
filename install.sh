#!/usr/bin/env bash
set -euo pipefail

REPO="jsmithc/NotchBuddy"
APP_NAME="NotchBuddy.app"
DEST="/Applications/${APP_NAME}"

echo "Fetching latest NotchBuddy release..."
DOWNLOAD_URL="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" \
  | grep -oE '"browser_download_url":\s*"[^"]*\.zip"' \
  | head -n 1 \
  | sed -E 's/.*"([^"]+)"/\1/')"

if [[ -z "${DOWNLOAD_URL}" ]]; then
  echo "Could not find a release zip at https://github.com/${REPO}/releases"
  exit 1
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "Downloading ${DOWNLOAD_URL}..."
curl -fsSL "${DOWNLOAD_URL}" -o "${TMP_DIR}/NotchBuddy.zip"

echo "Extracting..."
ditto -xk "${TMP_DIR}/NotchBuddy.zip" "${TMP_DIR}/out"

if [[ ! -d "${TMP_DIR}/out/${APP_NAME}" ]]; then
  echo "Error: ${APP_NAME} not found inside archive."
  exit 1
fi

pkill -x NotchBuddy 2>/dev/null || true
rm -rf "${DEST}"
mv "${TMP_DIR}/out/${APP_NAME}" "${DEST}"
xattr -dr com.apple.quarantine "${DEST}" 2>/dev/null || true

echo "Installed to ${DEST}. Launching NotchBuddy..."
open "${DEST}"
