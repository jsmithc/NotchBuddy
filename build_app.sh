#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="NotchBuddy"
APP_VERSION="${VERSION:-1.5.0}"
APP_BUNDLE="${PROJECT_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"
ICON_PATH="${PROJECT_DIR}/Resources/AppIcon.icns"

cd "${PROJECT_DIR}"

if [[ ! -f "${ICON_PATH}" ]]; then
  echo "Generating AppIcon.icns..."
  swift "${PROJECT_DIR}/scripts/generate_icon.swift" "${ICON_PATH}"
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  echo "Building ${APP_NAME} (universal: arm64 + x86_64)..."
  swift build -c release --arch arm64
  swift build -c release --arch x86_64
  ARM_BIN="$(swift build -c release --arch arm64 --show-bin-path)/${APP_NAME}"
  X64_BIN="$(swift build -c release --arch x86_64 --show-bin-path)/${APP_NAME}"
  lipo -create -output "${MACOS_DIR}/${APP_NAME}" "${ARM_BIN}" "${X64_BIN}"
else
  echo "Building ${APP_NAME} (release)..."
  swift build -c release
  BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"
  cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
fi

chmod +x "${MACOS_DIR}/${APP_NAME}"
cp "${ICON_PATH}" "${RESOURCES_DIR}/AppIcon.icns"

cat > "${CONTENTS}/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>NotchBuddy</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.notchbuddy.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>NotchBuddy</string>
    <key>CFBundleDisplayName</key>
    <string>NotchBuddy</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSCameraUsageDescription</key>
    <string>NotchBuddy uses the camera only when you open the Quick Mirror tool.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>NotchBuddy controls playback for Music/Spotify, browser media, dark mode, and system audio.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "${APP_BUNDLE}" >/dev/null 2>&1 || true
echo "Built ${APP_BUNDLE}"

if [[ "${BUILD_DMG:-0}" == "1" ]]; then
  DMG_PATH="${PROJECT_DIR}/${APP_NAME}-macOS.dmg"
  DMG_STAGE="$(mktemp -d)"
  trap 'rm -rf "${DMG_STAGE}"' EXIT
  cp -R "${APP_BUNDLE}" "${DMG_STAGE}/"
  ln -s /Applications "${DMG_STAGE}/Applications"
  rm -f "${DMG_PATH}"
  hdiutil create -volname "${APP_NAME}" -srcfolder "${DMG_STAGE}" -ov -format UDZO "${DMG_PATH}" >/dev/null
  echo "Built ${DMG_PATH}"
fi
