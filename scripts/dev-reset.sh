#!/usr/bin/env bash
# Reset local Super Yap state so the next run behaves like a clean first
# install (pitfalls P12/P13): unregister every app copy outside
# /Applications from LaunchServices, reset TCC grants for the bundle id,
# delete build/. `--data` also deletes the app-data folder and user
# defaults — a complete factory reset.
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

BUNDLE_ID="co.superloom.superyap"
BUILD_DIR="${SY_BUILD_DIR:-build}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
WITH_DATA=0
[ "${1:-}" = "--data" ] && WITH_DATA=1

# Unregister stale copies (build/, derived data, Downloads…) so Finder,
# Spotlight and System Settings stop listing duplicates. /Applications is
# the real install — never touch it.
echo "== Unregistering app copies outside /Applications"
found=0
while IFS= read -r path; do
  case "$path" in
    /Applications/*) echo "  keep      $path" ;;
    *) found=1; echo "  unregister $path"; "$LSREGISTER" -u "$path" 2>/dev/null || true ;;
  esac
done < <(mdfind "kMDItemCFBundleIdentifier == '$BUNDLE_ID'" 2>/dev/null || true)
[ "$found" = 0 ] && echo "  none found"

echo "== Resetting TCC grants for $BUNDLE_ID"
tccutil reset Microphone "$BUNDLE_ID" || true
tccutil reset Accessibility "$BUNDLE_ID" || true

echo "== Deleting $BUILD_DIR/"
rm -rf "$BUILD_DIR"

if [ "$WITH_DATA" = 1 ]; then
  echo "== Deleting app data (settings, stats, models)"
  rm -rf "$HOME/Library/Application Support/SuperYap"
  defaults delete "$BUNDLE_ID" 2>/dev/null || true
fi

echo "Done. Next launch is a clean first run$([ "$WITH_DATA" = 1 ] && echo " (app data removed)")."
