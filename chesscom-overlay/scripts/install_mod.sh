#!/usr/bin/env bash
# Side-loads the companion overlay. The chess.com APK is not touched.
set -euo pipefail

APK="${1:-app/build/outputs/apk/debug/app-debug.apk}"

if [[ ! -f "$APK" ]]; then
  echo "APK not found: $APK" >&2
  echo "Download the chesscom-overlay-debug-apk artifact from GitHub Actions first." >&2
  exit 1
fi

adb install -r "$APK"
adb shell am start -n com.chesscom.overlay/.MainActivity
echo "Installed. Grant draw-over-apps, then start capture."
