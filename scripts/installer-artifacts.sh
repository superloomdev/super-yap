#!/usr/bin/env bash
# Read artifact identifiers from the exact app payload, not from Git history.
read_installer_artifacts() {
  local plist="$1" public="$2"
  VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$plist")" || return 1
  BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$plist")" || return 1
  if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
    printf 'Invalid installer version or build in %s\n' "$plist" >&2
    return 1
  fi
  ARTIFACT_STEM="super-yap-$VERSION-build-$BUILD_NUMBER"
  if [[ "$public" == true ]]; then
    PACKAGE="$ARTIFACT_STEM-arm64.pkg"
  else
    PACKAGE="$ARTIFACT_STEM-arm64-installer-preview.pkg"
  fi
}
