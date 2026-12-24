#!/usr/bin/env bash
# Debug build for the current architecture → build/debug/Super Yap.app
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

BUILD_DIR="${SY_BUILD_DIR:-build}"
DERIVED="$BUILD_DIR/derived"
APP_NAME="Super Yap.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Source globs resolve at generate time — regenerate so newly added
# files are always included.
scripts/generate.sh

xcodebuild -project SuperYap.xcodeproj -scheme SuperYap \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  build

mkdir -p "$BUILD_DIR/debug"
rm -rf "$BUILD_DIR/debug/$APP_NAME"
ditto "$DERIVED/Build/Products/Debug/$APP_NAME" "$BUILD_DIR/debug/$APP_NAME"

# Build products never become Finder/Spotlight citizens (pitfall P13).
"$LSREGISTER" -u "$BUILD_DIR/debug/$APP_NAME" 2>/dev/null || true
"$LSREGISTER" -u "$DERIVED/Build/Products/Debug/$APP_NAME" 2>/dev/null || true

# Guard: the built bundle must carry the `version` file's value (pitfall P1).
VERSION="$(tr -d '[:space:]' < version)"
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$BUILD_DIR/debug/$APP_NAME/Contents/Info.plist" 2>/dev/null || true)"
if [ "$APP_VERSION" != "$VERSION" ]; then
  echo "error: built app reports CFBundleShortVersionString '$APP_VERSION', expected '$VERSION'" >&2
  exit 1
fi
echo "Built $BUILD_DIR/debug/$APP_NAME — version $APP_VERSION"
