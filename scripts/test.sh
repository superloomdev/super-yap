#!/usr/bin/env bash
# Run all Swift Testing suites. Exits non-zero on failure.
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

BUILD_DIR="${SY_BUILD_DIR:-build}"
APP_NAME="Super Yap.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Source globs resolve at generate time — regenerate so newly added
# module/test files can never be silently skipped.
scripts/generate.sh

xcodebuild test -project SuperYap.xcodeproj -scheme SuperYap \
  -destination 'platform=macOS' \
  -derivedDataPath "$BUILD_DIR/derived"

# The sample shares every UI source — it must keep compiling (it is the
# approval and capture harness, decision 0007).
xcodebuild build -project SuperYap.xcodeproj -scheme SuperYapSample \
  -destination 'platform=macOS' \
  -derivedDataPath "$BUILD_DIR/derived" CODE_SIGNING_ALLOWED=NO -quiet

# Build products never become Finder/Spotlight citizens (pitfall P13).
"$LSREGISTER" -u "$BUILD_DIR/derived/Build/Products/Debug/$APP_NAME" 2>/dev/null || true
