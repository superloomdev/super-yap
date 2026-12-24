#!/usr/bin/env bash
# Build a Release app and its standalone installer without installing or tagging it.
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

PUBLIC=false
case "$#:${1:-}" in
  0:) ;;
  1:--public) PUBLIC=true ;;
  *) echo "Usage: $0 [--public]" >&2; exit 2 ;;
esac

if $PUBLIC; then
  : "${SY_SIGN_IDENTITY:?Set SY_SIGN_IDENTITY to the full Developer ID Application identity}"
  : "${SY_INSTALLER_IDENTITY:?Set SY_INSTALLER_IDENTITY to the full Developer ID Installer identity}"
  : "${SY_NOTARY_PROFILE:?Set SY_NOTARY_PROFILE to a notarytool Keychain profile}"
  TEAM_SUFFIX='^Developer ID Application: .+ \(([A-Z0-9]{10})\)$'
  if [[ ! "$SY_SIGN_IDENTITY" =~ $TEAM_SUFFIX ]]; then
    echo 'Use the full Developer ID Application identity, including (TEAMID).' >&2
    exit 1
  fi
  TEAM_ID="${BASH_REMATCH[1]}"
  if [[ "$SY_INSTALLER_IDENTITY" != "Developer ID Installer: "*" ($TEAM_ID)" ]]; then
    echo 'Use the full Developer ID Installer identity from the same team.' >&2
    exit 1
  fi
  APP_IDENTITIES="$(/usr/bin/security find-identity -v -p codesigning)"
  INSTALLER_IDENTITIES="$(/usr/bin/security find-identity -v -p basic)"
  if ! grep -Fq "\"$SY_SIGN_IDENTITY\"" <<< "$APP_IDENTITIES" ||
     ! grep -Fq "\"$SY_INSTALLER_IDENTITY\"" <<< "$INSTALLER_IDENTITIES"; then
    echo 'Install both Developer ID certificates with their private keys in Keychain Access.' >&2
    exit 1
  fi
  set -- CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$SY_SIGN_IDENTITY" \
    "DEVELOPMENT_TEAM=$TEAM_ID" OTHER_CODE_SIGN_FLAGS=--timestamp
else
  set -- CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=-
fi

BUILD_DIR="${SY_BUILD_DIR:-build}"
DERIVED="$BUILD_DIR/installer-derived"
APP="$DERIVED/Build/Products/Release/Super Yap.app"
DIST="$BUILD_DIR/dist"
LSREGISTER='/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'

scripts/generate.sh
xcodebuild -project SuperYap.xcodeproj -scheme SuperYap \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO "$@" build
"$LSREGISTER" -u "$APP" 2>/dev/null || true

. scripts/installer-artifacts.sh
read_installer_artifacts "$APP/Contents/Info.plist" "$PUBLIC"
CAPTURES="$ARTIFACT_STEM-captures"

if [ -e "$DIST/$CAPTURES" ] || [ -L "$DIST/$CAPTURES" ]; then
  printf 'Refusing to replace %s; use another SY_BUILD_DIR.\n' "$DIST/$CAPTURES" >&2
  exit 1
fi
if [ -e "$DIST/$PACKAGE" ] || [ -e "$DIST/$PACKAGE.sha256" ] || [ -L "$DIST/$PACKAGE" ] || [ -L "$DIST/$PACKAGE.sha256" ]; then
  printf 'Refusing to replace %s; use another SY_BUILD_DIR.\n' "$DIST/$PACKAGE" >&2
  exit 1
fi

mkdir -p "$DIST"
STAGE="$(mktemp -d "$DIST/.super-yap-captures.XXXXXX")"
trap 'rm -rf -- "$STAGE"' EXIT
scripts/capture-ui.sh --release-output "$STAGE/$CAPTURES" --match-app "$APP"

if $PUBLIC; then
  scripts/package-pkg.sh --public "$APP"
else
  scripts/package-pkg.sh "$APP"
fi

mv -n "$STAGE/$CAPTURES" "$DIST/"
test ! -e "$STAGE/$CAPTURES"
printf 'Website captures: %s\n' "$DIST/$CAPTURES"
