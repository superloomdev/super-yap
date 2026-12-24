#!/usr/bin/env bash
# Release build: lint → test → bump PATCH → arm64 build → sign → DMG +
# SHA256SUMS → changelog roll → release commit → annotated tag. Never pushes.
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

BUILD_DIR="${SY_BUILD_DIR:-build}"
DERIVED="$BUILD_DIR/derived"
APP_NAME="Super Yap.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
IDENTITY="${SY_SIGN_IDENTITY:--}"
NOTARY_PROFILE="${SY_NOTARY_PROFILE:-}"

scripts/lint.sh
scripts/test.sh

# Bump PATCH in `version` — unless it was never released (no tag yet), in
# which case `version` already names the release about to happen (the first
# release ships the seed 1.0.0, not 1.0.1).
IFS=. read -r MAJOR MINOR PATCH < version
if git tag -l "v$MAJOR.$MINOR.$PATCH" | grep -q .; then
  VERSION="$MAJOR.$MINOR.$((PATCH + 1))"
else
  VERSION="$MAJOR.$MINOR.$PATCH"
fi
echo "$VERSION" > version
echo "Releasing $VERSION"

scripts/generate.sh

# arm64 release build (decision 0005).
xcodebuild -project SuperYap.xcodeproj -scheme SuperYap \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" \
  build

mkdir -p "$BUILD_DIR/release" "$BUILD_DIR/dist"
rm -rf "$BUILD_DIR/release/$APP_NAME"
ditto "$DERIVED/Build/Products/Release/$APP_NAME" "$BUILD_DIR/release/$APP_NAME"

# Build products never become Finder/Spotlight citizens (pitfall P13).
"$LSREGISTER" -u "$BUILD_DIR/release/$APP_NAME" 2>/dev/null || true

# Guard: the built bundle must carry the `version` file's value (pitfall P1).
APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$BUILD_DIR/release/$APP_NAME/Contents/Info.plist" 2>/dev/null || true)"
if [ "$APP_VERSION" != "$VERSION" ]; then
  echo "error: built app reports CFBundleShortVersionString '$APP_VERSION', expected '$VERSION'" >&2
  exit 1
fi

# Guard: the asset catalogs compiled (menu bar icons + app icon). A
# folder-copied `resources` ships without them and nothing else fails.
RESOURCES="$BUILD_DIR/release/$APP_NAME/Contents/Resources"
ICON_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconName' \
  "$BUILD_DIR/release/$APP_NAME/Contents/Info.plist" 2>/dev/null || true)"
if [ ! -f "$RESOURCES/Assets.car" ] || [ -z "$ICON_NAME" ]; then
  echo "error: asset catalogs did not compile into the app (no Assets.car or CFBundleIconName); check project.yml resources entries" >&2
  exit 1
fi

# Guard: the open-source notices shipped verbatim — attribution is a
# license condition for the bundled libraries and the model claim.
if [ ! -s "$RESOURCES/NOTICE.txt" ]; then
  echo "error: open-source notices are missing from the app bundle" >&2
  exit 1
fi
if ! cmp -s resources/NOTICE.txt "$RESOURCES/NOTICE.txt"; then
  echo "error: bundled NOTICE.txt differs from resources/NOTICE.txt" >&2
  exit 1
fi

# Sign: Developer ID when SY_SIGN_IDENTITY is set, else ad-hoc.
if [ "$IDENTITY" = "-" ]; then
  echo "Signing ad-hoc (set SY_SIGN_IDENTITY in __dev__/release.env for Developer ID)"
fi
# `--entitlements` is mandatory on the re-sign: codesign without it drops
# the Xcode-embedded entitlements, and hardened runtime then silently
# denies the microphone request — no prompt, no TCC entry.
codesign --force --deep --sign "$IDENTITY" --options runtime \
  --entitlements resources/SuperYap.entitlements \
  "$BUILD_DIR/release/$APP_NAME"
codesign --verify --deep --strict "$BUILD_DIR/release/$APP_NAME"

# Notarize only when a notarytool profile is configured.
if [ -n "$NOTARY_PROFILE" ] && [ "$IDENTITY" != "-" ]; then
  echo "Notarizing with profile $NOTARY_PROFILE"
  xcrun notarytool submit "$BUILD_DIR/release/$APP_NAME" \
    --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$BUILD_DIR/release/$APP_NAME"
fi

# DMG with the classic drag-to-Applications layout: stage the app beside an
# /Applications symlink plus the branded .background artwork, build a
# read-write image, position the icons via Finder, then compress to
# read-only. A failed osascript fails the release — the DMG is the
# user-facing install surface and a broken layout must not ship silently.
APP="$BUILD_DIR/release/$APP_NAME"
DMG="$BUILD_DIR/dist/super-yap-$VERSION-arm64.dmg"
STAGE="$BUILD_DIR/dmg-staging"
RW_DMG="$BUILD_DIR/dist/super-yap-$VERSION-rw.dmg"
# Unique mountpoint under /Volumes — `tell disk` resolves unambiguously
# and a stale same-named mount can't shadow us.
VOLUME="Super Yap $VERSION"
MOUNT="/Volumes/$VOLUME"
rm -f "$DMG" "$RW_DMG"
rm -rf "$STAGE"
mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/$APP_NAME"
ln -s /Applications "$STAGE/Applications"
cp resources/dmg/background.png resources/dmg/background@2x.png "$STAGE/.background/"

# Eject earlier Super Yap mounts (release reruns, mounted installs).
for mounted in /Volumes/Super\ Yap*; do
  [ -d "$mounted" ] || continue
  hdiutil detach "$mounted" -force -quiet || true
done
rmdir "$MOUNT" 2>/dev/null || true

hdiutil create -volname "Super Yap" -srcfolder "$STAGE" -ov -format UDRW "$RW_DMG"
hdiutil attach -readwrite -noverify -mountpoint "$MOUNT" "$RW_DMG"

# Finder registers a fresh mount asynchronously; asking for the disk too
# early fails with -1728. Wait (bounded) until Finder can see it.
for _ in $(seq 1 30); do
  if osascript -e "tell application \"Finder\" to exists disk \"$VOLUME\"" 2>/dev/null | grep -q true; then
    break
  fi
  sleep 0.5
done

# Finder layout — any failure aborts the release (set -e).
osascript <<OSA
tell application "Finder"
  tell disk "$VOLUME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {400, 100, 1000, 500}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 96
    set background picture of viewOptions to file ".background:background.png"
    set position of item "Super Yap.app" of container window to {150, 190}
    set position of item "Applications" of container window to {450, 190}
    close
    open
    update without registering applications
    delay 1
  end tell
end tell
OSA

# Convert fails while the image is attached — detach, retrying once
# forced if Finder still holds a handle.
hdiutil detach "$MOUNT" -quiet || { sleep 2; hdiutil detach "$MOUNT" -force -quiet; }
hdiutil convert "$RW_DMG" -format UDZO -o "$DMG" -ov
rm -f "$RW_DMG"
rm -rf "$STAGE"

# Only the release just built stays in dist/ — stale versions go.
find "$BUILD_DIR/dist" -name 'super-yap-*' ! -name "*-$VERSION-*" -delete
( cd "$BUILD_DIR/dist" && shasum -a 256 "super-yap-$VERSION-arm64.dmg" > SHA256SUMS )

# Changelog roll: [Unreleased] → [X.Y.Z] - date, fresh Unreleased on top.
DATE="$(date +%F)"
python3 - "$VERSION" "$DATE" <<'PY'
import re, sys
version, date = sys.argv[1], sys.argv[2]
path = "CHANGELOG.md"
text = open(path).read()
released = f"## [{version}] - {date}"
fresh = ("## [Unreleased]\n### Added\n\n### Changed\n\n### Fixed\n\n### Removed\n\n")
text = text.replace("## [Unreleased]", fresh + released, 1)
open(path, "w").write(text)
PY

git add version CHANGELOG.md
git commit -m "chore(release): v$VERSION"
git tag -a "v$VERSION" -m "Super Yap $VERSION"
echo "Release $VERSION complete — artifacts in $BUILD_DIR/dist/. Publish manually: gh release create v$VERSION $BUILD_DIR/dist/*"
open "$BUILD_DIR/dist"
