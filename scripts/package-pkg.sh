#!/usr/bin/env bash
# Wrap a verified built app in a .pkg: an unsigned installer preview by
# default, a Developer ID-signed notarized package with --public.
# Payload only: no install scripts in either mode.
set -euo pipefail
PUBLIC=false
if [ "${1:-}" = "--public" ]; then
  PUBLIC=true
  shift
fi
if [ "$#" -ne 1 ]; then
  echo "Usage: $0 [--public] '/path/to/Super Yap.app'" >&2
  exit 2
fi
APP="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done
BUILD_DIR="${SY_BUILD_DIR:-build}"
EXPECTED_VERSION="$(tr -d '[:space:]' < version)"
APP_NAME='Super Yap.app'
PLIST="$APP/Contents/Info.plist"
BIN="$APP/Contents/MacOS/Super Yap"
APP_ID='co.superloom.superyap'
PKG_ID='co.superloom.superyap.pkg'
. scripts/installer-artifacts.sh
read_installer_artifacts "$PLIST" "$PUBLIC"
if $PUBLIC; then
  : "${SY_INSTALLER_IDENTITY:?Set SY_INSTALLER_IDENTITY to the Developer ID Installer identity}"
  : "${SY_NOTARY_PROFILE:?Set SY_NOTARY_PROFILE to a notarytool Keychain profile}"
fi
DIST="$BUILD_DIR/dist"

echo "Verifying $APP ..."
test "$(basename "$APP")" = "$APP_NAME"
test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$PLIST")" = "$APP_ID"
test "$VERSION" = "$EXPECTED_VERSION"
test "$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' "$PLIST")" = '14.0'
test "$(xcrun lipo -archs "$BIN")" = 'arm64'
/usr/bin/codesign --verify --deep --strict "$APP"
APP_ENTITLEMENTS=$(/usr/bin/codesign --display --entitlements - --xml "$APP")
if grep -Eq '<key>(com\.apple\.security\.)?get-task-allow</key>' <<< "$APP_ENTITLEMENTS"; then
  echo 'Build the app without the debugger entitlement (CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO).' >&2
  exit 1
fi
cmp -s resources/NOTICE.txt "$APP/Contents/Resources/NOTICE.txt"
# The distribution links ship inside the bundle — an app built from
# another tree (or the installed copy) fails this byte compare.
cmp -s resources/DistributionLinks.plist "$APP/Contents/Resources/DistributionLinks.plist" || {
  echo "App lacks this tree's DistributionLinks.plist — build the app from this tree first" >&2
  exit 1
}

if $PUBLIC; then
  APP_SIGNATURE=$(/usr/bin/codesign --display --verbose=4 "$APP" 2>&1)
  grep -q '^Authority=Developer ID Application:' <<< "$APP_SIGNATURE" || {
    echo "Public package needs a 'Developer ID Application' signed app:" >&2
    echo "$APP_SIGNATURE" >&2
    exit 1
  }
  grep -q '^Timestamp=' <<< "$APP_SIGNATURE" || {
    echo "Public package needs a signed timestamp on the app" >&2
    exit 1
  }
  grep -Eq 'flags=[^(]*\(([^)]*,)?runtime(,|\))' <<< "$APP_SIGNATURE" || {
    echo "Public package needs the hardened runtime flag on the app" >&2
    exit 1
  }
fi

mkdir -p "$DIST"
if [ -e "$DIST/$PACKAGE" ] || [ -e "$DIST/$PACKAGE.sha256" ] || [ -L "$DIST/$PACKAGE" ] || [ -L "$DIST/$PACKAGE.sha256" ]; then
  echo "Refusing to replace $DIST/$PACKAGE or its checksum" >&2
  exit 1
fi

STAGE=$(mktemp -d "$BUILD_DIR/pkg.XXXXXX")
trap 'rm -rf -- "$STAGE"' EXIT
mkdir "$STAGE/root"
/usr/bin/ditto --noqtn "$APP" "$STAGE/root/$APP_NAME"

# Installer Introduction, with no action other than native navigation.
mkdir "$STAGE/resources"
cat > "$STAGE/resources/Welcome.html" <<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><title>Super Yap</title>
<style>
body { font: 14px/1.45 -apple-system, sans-serif; }
h1 { font-size: 24px; margin: 0 0 0.25em; }
.version { margin: 0 0 1.2em; }
</style>
</head>
<body>
<h1>Install Super Yap</h1>
<p class="version">Version $VERSION (build $BUILD_NUMBER)</p>
<p>This installer will guide you through adding Super Yap to your Applications folder. Click Continue to begin.</p>
<p>Super Yap turns speech into text wherever you can type. Press a shortcut, speak, and your words appear at the cursor. Your audio and text stay on your Mac.</p>
</body>
</html>
HTML

cat > "$STAGE/components.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<array>
  <dict>
    <key>RootRelativeBundlePath</key>
    <string>Super Yap.app</string>
    <key>BundleIsRelocatable</key>
    <false/>
    <key>BundleHasStrictIdentifier</key>
    <true/>
    <key>BundleIsVersionChecked</key>
    <true/>
    <key>BundleOverwriteAction</key>
    <string>upgrade</string>
  </dict>
</array>
</plist>
PLIST

cat > "$STAGE/requirements.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>os</key>
  <array><string>14.0</string></array>
  <key>arch</key>
  <array><string>arm64</string></array>
  <key>home</key>
  <false/>
</dict>
</plist>
PLIST

echo "Building component package ..."
/usr/bin/pkgbuild \
  --root "$STAGE/root" \
  --component-plist "$STAGE/components.plist" \
  --install-location /Applications \
  --identifier "$PKG_ID" \
  --version "$VERSION" \
  --min-os-version 14.0 \
  "$STAGE/SuperYapComponent.pkg"

echo "Wrapping the distribution package ..."
/usr/bin/productbuild --synthesize \
  --product "$STAGE/requirements.plist" \
  --package "$STAGE/SuperYapComponent.pkg" \
  "$STAGE/Distribution"

# Require the running app to quit before the atomic bundle upgrade —
# declared in the Distribution, honored by Installer, no scripts.
cat > "$STAGE/require-quit.xsl" <<'XSL'
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:param name="package-id"/>
  <xsl:param name="app-id"/>
  <xsl:template match="@*|node()">
    <xsl:copy><xsl:apply-templates select="@*|node()"/></xsl:copy>
  </xsl:template>
  <xsl:template match="installer-gui-script">
    <xsl:copy>
      <xsl:apply-templates select="@*"/>
      <title>Super Yap</title>
      <welcome file="Welcome.html" mime-type="text/html"/>
      <xsl:apply-templates select="node()[not(self::title)]"/>
    </xsl:copy>
  </xsl:template>
  <xsl:template match="installer-gui-script/pkg-ref[text()]">
    <xsl:copy>
      <xsl:apply-templates select="@*|node()"/>
      <xsl:if test="@id = $package-id">
        <must-close><app id="{$app-id}"/></must-close>
      </xsl:if>
    </xsl:copy>
  </xsl:template>
</xsl:stylesheet>
XSL
/usr/bin/xsltproc --nonet \
  --stringparam package-id "$PKG_ID" \
  --stringparam app-id "$APP_ID" \
  "$STAGE/require-quit.xsl" "$STAGE/Distribution" > "$STAGE/DistributionWithQuit"
test "$(/usr/bin/xmllint --xpath \
  "count(/installer-gui-script/pkg-ref[@id='$PKG_ID']/must-close/app[@id='$APP_ID'])" \
  "$STAGE/DistributionWithQuit")" = 1 || {
  echo "must-close injection failed in $STAGE/DistributionWithQuit" >&2
  exit 1
}
test "$(/usr/bin/xmllint --xpath \
  "count(/installer-gui-script/welcome[@file='Welcome.html'])" \
  "$STAGE/DistributionWithQuit")" = 1 || {
  echo "welcome injection failed in $STAGE/DistributionWithQuit" >&2
  exit 1
}

BUILD_ARGS=(
  --distribution "$STAGE/DistributionWithQuit"
  --package-path "$STAGE"
  --resources "$STAGE/resources"
  --identifier "$PKG_ID"
  --version "$VERSION"
)
if $PUBLIC; then
  BUILD_ARGS+=(--sign "$SY_INSTALLER_IDENTITY" --timestamp)
fi
/usr/bin/productbuild "${BUILD_ARGS[@]}" "$STAGE/$PACKAGE"

if $PUBLIC; then
  PACKAGE_SIGNATURE=$(/usr/sbin/pkgutil --check-signature "$STAGE/$PACKAGE")
  grep -q 'Developer ID Installer:' <<< "$PACKAGE_SIGNATURE" || {
    echo "Public package needs a 'Developer ID Installer' signature" >&2
    exit 1
  }
  if ! xcrun notarytool submit "$STAGE/$PACKAGE" \
    --keychain-profile "$SY_NOTARY_PROFILE" \
    --wait --output-format json > "$STAGE/notary.json" ||
    [ "$(/usr/bin/plutil -extract status raw -o - "$STAGE/notary.json")" != "Accepted" ]; then
    echo "Notarization did not return Accepted:" >&2
    cat "$STAGE/notary.json" >&2
    exit 1
  fi
  xcrun stapler staple "$STAGE/$PACKAGE"
  xcrun stapler validate "$STAGE/$PACKAGE"
  /usr/sbin/spctl --assess --type install --verbose=2 "$STAGE/$PACKAGE"
fi

mv -n "$STAGE/$PACKAGE" "$DIST/$PACKAGE"
test ! -e "$STAGE/$PACKAGE" || { echo "Package move failed" >&2; exit 1; }
(cd "$DIST" && shasum -a 256 "$PACKAGE" > "$PACKAGE.sha256")
if $PUBLIC; then
  printf 'Signed notarized public installer: %s\n' "$DIST/$PACKAGE"
else
  printf 'Unsigned installer preview: %s\n' "$DIST/$PACKAGE"
fi
