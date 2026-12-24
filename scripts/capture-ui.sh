#!/bin/bash
# Records ground-truth captures of the REAL indicator from the sample's
# capture mode (decision 0007).
# Writes native UI stills to build/ui-captures/ and Style-card clips
# to resources/indicator-previews/.
# --release-output DIR --match-app APP writes the versioned website
# capture set instead (docs/release-process.md "Website capture handoff").
# Needs Screen Recording permission for the terminal and ffmpeg.
set -euo pipefail

cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done
BUILD_DIR="${SY_BUILD_DIR:-build}"
export SY_CAPTURE_SHOTS="$BUILD_DIR/ui-captures"
./scripts/generate.sh >/dev/null
xcodebuild build \
    -project SuperYap.xcodeproj \
    -scheme SuperYapSample \
    -destination platform=macOS \
    -derivedDataPath "$BUILD_DIR/derived" CODE_SIGNING_ALLOWED=NO -quiet
SAMPLE_APP="$BUILD_DIR/derived/Build/Products/Debug/Super Yap Sample.app"
export SY_SAMPLE_BIN="$SAMPLE_APP/Contents/MacOS/Super Yap Sample"
LSREGISTER='/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
trap '"$LSREGISTER" -u "$SAMPLE_APP" 2>/dev/null || true' EXIT
python3 scripts/capture_ui.py "$@"
