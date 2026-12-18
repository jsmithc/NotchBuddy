#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BIN="${PROJECT_DIR}/NotchBuddy.app/Contents/MacOS/NotchBuddy"

if [[ ! -x "${APP_BIN}" ]]; then
  echo "NotchBuddy.app is not built yet. Run ./build_app.sh first." >&2
  exit 1
fi

for mode in --verify-core --verify-refinements --verify-audio --verify-routing --verify-gmail; do
  echo "== ${mode} =="
  "${APP_BIN}" "${mode}"
done

echo "Smoke tests passed."
