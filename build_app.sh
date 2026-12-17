#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="NotchBuddy"
APP_VERSION="${VERSION:-2.3.10}"
APP_BUNDLE="${PROJECT_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"
ICON_PATH="${PROJECT_DIR}/Resources/AppIcon.icns"

cd "$PROJECT_DIR"
SWIFT_FLAGS=(--jobs 2)
if [[ -n "${BUILD_SCRATCH_PATH:-}" ]]; then
  SWIFT_FLAGS+=(--scratch-path "${BUILD_SCRATCH_PATH:-}")
fi
if [[ "${BUILD_NO_DEBUG_INFO:-0}" == "1" ]]; then
  SWIFT_FLAGS+=(-Xswiftc -gnone)
fi

if [[ ! -f "${ICON_PATH}" ]]; then
  echo "Generating AppIcon.icns..."
  swift "${PROJECT_DIR}/scripts/generate_icon.swift" "${ICON_PATH}"
fi

rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  echo "Building ${APP_NAME} (universal: arm64 + x86_64)..."
  swift build "${SWIFT_FLAGS[@]}" -c release --arch arm64
  swift build "${SWIFT_FLAGS[@]}" -c release --arch x86_64
  ARM_BIN="$(swift build "${SWIFT_FLAGS[@]}" -c release --arch arm64 --show-bin-path)/${APP_NAME}"
  X64_BIN="$(swift build "${SWIFT_FLAGS[@]}" -c release --arch x86_64 --show-bin-path)/${APP_NAME}"
  lipo -create -output "${MACOS_DIR}/${APP_NAME}" "${ARM_BIN}" "${X64_BIN}"
else
  echo "Building ${APP_NAME} (release)..."
  swift build "${SWIFT_FLAGS[@]}" -c release
  BIN_PATH="$(swift build "${SWIFT_FLAGS[@]}" -c release --show-bin-path)/${APP_NAME}"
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
    <key>NSMicrophoneUsageDescription</key>
    <string>NotchBuddy uses the microphone only while you hold the Microphone key (F5) or press the voice button to talk to Buddy.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>NotchBuddy transcribes your speech when you use Push-to-Talk voice chat with Buddy.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>NotchBuddy reads upcoming events locally to show a Next-Up meeting countdown and 1-click Join in your notch wing.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>NotchBuddy reads upcoming events locally to show a Next-Up meeting countdown and 1-click Join in your notch wing.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>NotchBuddy syncs your Apple Reminders locally to show live Home tile tasks, quick check-off, and Morning Brief summaries.</string>
    <key>NSRemindersUsageDescription</key>
    <string>NotchBuddy syncs your Apple Reminders locally to show live Home tile tasks, quick check-off, and Morning Brief summaries.</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>local.notchbuddy.url</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>notchbuddy</string>
            </array>
        </dict>
    </array>
    <key>NSAudioCaptureUsageDescription</key>
    <string>NotchBuddy checks system sound levels to distinguish actual audio from silent apps. Audio is never saved or transmitted.</string>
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

SIGNING_IDENTITY="${CODE_SIGN_IDENTITY:-}"
if [[ -z "$SIGNING_IDENTITY" ]]; then
  SIGNING_IDENTITY="$(security find-identity -v -p codesigning | awk '/"Apple Development:|"Developer ID Application:/ {print $2; exit}')"
fi
if [[ -n "$SIGNING_IDENTITY" ]]; then
  codesign --force --deep --sign "$SIGNING_IDENTITY" --timestamp=none "${APP_BUNDLE}"
else
  echo "No signing identity available. Ad-hoc builds may require permission reauthorization after updates."
  codesign --force --deep --sign - "${APP_BUNDLE}"
fi
codesign --verify --deep --strict "${APP_BUNDLE}"
echo "Built ${APP_BUNDLE}"

if [[ "${INSTALL:-0}" == "1" ]]; then
  ditto "${APP_BUNDLE}" "/Applications/${APP_NAME}.app"
  codesign --verify --deep --strict "/Applications/${APP_NAME}.app"
  echo "Installed /Applications/${APP_NAME}.app"
fi

if [[ "${BUILD_DMG:-0}" == "1" ]]; then
  DMG_PATH="${PROJECT_DIR}/${APP_NAME}-macOS.dmg"
  DMG_STAGE="$(mktemp -d)"
  trap 'rm -rf "${DMG_STAGE}"' EXIT
  cp -R "${APP_BUNDLE}" "${DMG_STAGE}/"
  ln -s /Applications "${DMG_STAGE}/Applications"
  cat > "${DMG_STAGE}/Start Here.txt" <<TXT
NotchBuddy ${APP_VERSION} for Apple Silicon Macs (macOS 14 Sonoma or later)

1. Drag NotchBuddy.app into your Applications folder.
2. Open NotchBuddy from Applications.
3. If macOS says the developer cannot be verified, open Terminal and run:
   xattr -dr com.apple.quarantine /Applications/NotchBuddy.app
   Then open NotchBuddy again.
4. Connect your Lapis account: open Customize (slider icon) > Accounts > Connect account,
   then approve in your browser. Lapis API desktop models need Lapis Ultra.
   Crew API hosted models need Lapis Plus, Pro, or Ultra.
5. Slide your cursor behind the notch, or press Option+Space, to open NotchBuddy.
TXT
  rm -f "${DMG_PATH}"
  hdiutil create -volname "${APP_NAME}" -srcfolder "${DMG_STAGE}" -ov -format UDZO "${DMG_PATH}" >/dev/null
  echo "Built ${DMG_PATH}"
fi
