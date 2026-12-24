#!/usr/bin/env bash
# Delete build/ outputs.
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD_DIR="${SY_BUILD_DIR:-build}"
rm -rf "$BUILD_DIR"
echo "Removed $BUILD_DIR/"
