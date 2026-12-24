#!/usr/bin/env bash
# Generate SuperYap.xcodeproj from project.yml via XcodeGen.
# Injects MARKETING_VERSION from `version`, CURRENT_PROJECT_VERSION from
# the build number offset plus commit count, and CODE_SIGN_IDENTITY from
# SY_SIGN_IDENTITY (default `-`, ad-hoc, per decision 0005 §1).
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

XCODEGEN="${SY_XCODEGEN:-xcodegen}"
VERSION="$(tr -d '[:space:]' < version)"
# Keep the first build above the highest previously distributed build.
BUILD_NUMBER_OFFSET=7
COMMIT_COUNT="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
BUILD_NUMBER="$((BUILD_NUMBER_OFFSET + COMMIT_COUNT))"
IDENTITY="${SY_SIGN_IDENTITY:--}"

export SY_MARKETING_VERSION="$VERSION" SY_BUILD_NUMBER="$BUILD_NUMBER" \
  SY_SIGN_IDENTITY="$IDENTITY"
"$XCODEGEN" generate

# Guard: ${VAR} must have been expanded at generate time. If XcodeGen left
# the literal (or an empty value) the built app would lose its version —
# fail loudly instead of shipping "0.0.0" (pitfall P1).
if ! grep -q "MARKETING_VERSION = $VERSION;" SuperYap.xcodeproj/project.pbxproj; then
  echo "error: MARKETING_VERSION was not baked into project.pbxproj — check SY_MARKETING_VERSION expansion" >&2
  exit 1
fi
if ! grep -q "CURRENT_PROJECT_VERSION = $BUILD_NUMBER;" SuperYap.xcodeproj/project.pbxproj; then
  echo "error: CURRENT_PROJECT_VERSION was not baked into project.pbxproj — check SY_BUILD_NUMBER expansion" >&2
  exit 1
fi
if grep -q 'SY_SIGN_IDENTITY' SuperYap.xcodeproj/project.pbxproj; then
  echo "error: CODE_SIGN_IDENTITY was not baked into project.pbxproj — check SY_SIGN_IDENTITY expansion" >&2
  exit 1
fi

# Keep build products out of Spotlight/Finder searches (pitfall P13).
mkdir -p "${SY_BUILD_DIR:-build}"
touch "${SY_BUILD_DIR:-build}/.metadata_never_index"

echo "Generated SuperYap.xcodeproj — version $VERSION (build $BUILD_NUMBER), signing identity: $IDENTITY"
if [ "$IDENTITY" = "-" ]; then
  echo "ad-hoc build: delete the previous app (or run scripts/dev-reset.sh) and re-grant Microphone and Accessibility after installing this one (decision 0005)"
fi
