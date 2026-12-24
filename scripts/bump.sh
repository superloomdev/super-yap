#!/usr/bin/env bash
# Bump `version` (major|minor) and commit. PATCH is bumped by release.sh only.
set -euo pipefail
cd "$(dirname "$0")/.."

PART="${1:-}"
case "$PART" in
  major|minor) ;;
  *) echo "usage: scripts/bump.sh major|minor" >&2; exit 1 ;;
esac

IFS=. read -r MAJOR MINOR PATCH < version
case "$PART" in
  major) MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0 ;;
  minor) MINOR=$((MINOR + 1)); PATCH=0 ;;
esac
NEW="$MAJOR.$MINOR.$PATCH"
echo "$NEW" > version
git add version
git commit -m "chore: bump version to $NEW"
echo "Bumped to $NEW"
