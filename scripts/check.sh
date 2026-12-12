#!/usr/bin/env bash
# Everything CI checks, in one command. Run before pushing.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Build (warnings are errors)"
swift build --build-tests -Xswiftc -warnings-as-errors
echo "==> Test"
swift test --skip-build
echo "==> Lint"
scripts/lint.sh
echo "All checks passed."
