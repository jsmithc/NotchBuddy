#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <version>   (example: $0 1.1.0)"
  exit 1
fi

RAW_VER="$1"
VERSION="${RAW_VER#v}"
TAG="v${VERSION}"
REPO="jsmithc/NotchBuddy"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "${PROJECT_DIR}"

echo "Building NotchBuddy ${TAG} (universal + DMG)..."
VERSION="${VERSION}" UNIVERSAL=1 BUILD_DMG=1 ./build_app.sh

ZIP_NAME="NotchBuddy-macOS.zip"
DMG_NAME="NotchBuddy-macOS.dmg"
SHA_NAME="NotchBuddy-checksums.sha256"
rm -f "${ZIP_NAME}" "${SHA_NAME}"
ditto -c -k --sequesterRsrc --keepParent NotchBuddy.app "${ZIP_NAME}"
shasum -a 256 "${ZIP_NAME}" "${DMG_NAME}" > "${SHA_NAME}"

ZIP_SHA="$(shasum -a 256 "${ZIP_NAME}" | awk '{print $1}')"

# Keep Homebrew Cask in sync
mkdir -p "${PROJECT_DIR}/Casks"
cat > "${PROJECT_DIR}/Casks/notchbuddy.rb" <<CASK
cask "notchbuddy" do
  version "${VERSION}"
  sha256 "${ZIP_SHA}"

  url "https://github.com/${REPO}/releases/download/v#{version}/NotchBuddy-macOS.zip"
  name "NotchBuddy"
  desc "Customizable Dynamic Island workspace for notched MacBooks"
  homepage "https://github.com/${REPO}"

  depends_on macos: ">= :sonoma"

  app "NotchBuddy.app"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/NotchBuddy.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Preferences/local.notchbuddy.app.plist",
  ]
end
CASK

TOKEN="${GITHUB_TOKEN:-$(printf "protocol=https\nhost=github.com\n\n" | git credential-osxkeychain get | awk -F= '/^password=/{print $2}')}"
if [[ -z "${TOKEN}" ]]; then
  echo "Error: No GitHub token found. Set GITHUB_TOKEN or sign in with git."
  exit 1
fi

if ! git diff --quiet Casks/notchbuddy.rb 2>/dev/null; then
  git add Casks/notchbuddy.rb
  git commit -m "Update Homebrew Cask for ${TAG}" || true
  git push origin main
fi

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

upload_asset() {
  local file="$1"
  local mime="$2"
  echo "Uploading ${file}..."
  curl -fsSL --retry 3 --retry-delay 2 --http1.1 -X POST \
    -H "Accept: application/vnd.github+json" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H "Content-Type: ${mime}" \
    --data-binary @"${file}" \
    "${UPLOAD_URL}?name=${file}" >/dev/null
}

upload_asset "${ZIP_NAME}" "application/zip"
upload_asset "${DMG_NAME}" "application/x-apple-diskimage"
upload_asset "${SHA_NAME}" "text/plain"

rm -f "${ZIP_NAME}" "${DMG_NAME}" "${SHA_NAME}"
echo "Published https://github.com/${REPO}/releases/tag/${TAG}"
