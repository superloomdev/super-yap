#!/bin/bash
# Builds + launches the native UI sample (decision 0007) — the approval
# artifact for visual changes. Compiles the real UI against sample
# services: no microphone, Accessibility, network, or model needed.
set -euo pipefail

cd "$(dirname "$0")/.."
./scripts/generate.sh
xcodebuild build \
    -project SuperYap.xcodeproj \
    -scheme SuperYapSample \
    -destination platform=macOS \
    -derivedDataPath build/derived \
    CODE_SIGNING_ALLOWED=NO
APP_PATH="build/derived/Build/Products/Debug/Super Yap Sample.app"
open "$APP_PATH"
echo "Sample app launched: $APP_PATH"
