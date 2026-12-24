#!/usr/bin/env bash
# Lint gate: SwiftFormat + SwiftLint --strict. `--fix` applies formatting.
set -euo pipefail
cd "$(dirname "$0")/.."
for env in __dev__/*.env; do [ -f "$env" ] && . "$env"; done

SWIFTFORMAT="${SY_SWIFTFORMAT:-swiftformat}"
SWIFTLINT="${SY_SWIFTLINT:-swiftlint}"

if [ "${1:-}" = "--fix" ]; then
  "$SWIFTFORMAT" sources tests
  "$SWIFTLINT" lint --fix --strict
else
  "$SWIFTFORMAT" sources tests --lint
  "$SWIFTLINT" lint --strict
fi
echo "Lint clean."
