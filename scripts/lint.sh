#!/usr/bin/env bash
# Runs SwiftLint at a pinned version, verified by checksum, so CI and every
# contributor lint with exactly the same binary. Nothing is installed globally:
# the tool is cached in .build/tools.
set -euo pipefail

SWIFTLINT_VERSION="0.65.1"
SWIFTLINT_SHA256="c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0"  # portable_swiftlint.zip

cd "$(dirname "$0")/.."
TOOLS=".build/tools/swiftlint-$SWIFTLINT_VERSION"
BIN="$TOOLS/swiftlint"

if [[ ! -x "$BIN" ]]; then
  mkdir -p "$TOOLS"
  ZIP="$TOOLS/portable_swiftlint.zip"
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
    -o "$ZIP" "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/portable_swiftlint.zip"
  echo "$SWIFTLINT_SHA256  $ZIP" | shasum -a 256 --check --quiet
  unzip -q -o "$ZIP" swiftlint -d "$TOOLS"
  rm "$ZIP"
fi

"$BIN" lint --strict --quiet "$@"
