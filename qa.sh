#!/bin/bash
# Each step is mandatory. Use a fresh directory for all build artifacts.
set -euo pipefail
cd "$(dirname "$0")"
unset PYTHONOPTIMIZE
export PYTHONDONTWRITEBYTECODE=1
export TMPDIR="${TMPDIR:-/tmp}"
dir=$(mktemp -d "$TMPDIR/pulse-qa.XXXXXX")
trap 'rm -rf -- "$dir"' EXIT
python3 -IB public-check.py .
python3 -B verify.py
swiftc -module-cache-path "$TMPDIR/pulse-swift-cache" Dock.swift Quota.swift LayoutTests.swift -o "$dir/LayoutTests"
"$dir/LayoutTests"
python3 -B test.py
bash native-test.sh
bash build.sh "$dir/Token Pulse.app"
codesign --verify --strict "$dir/Token Pulse.app"
echo 'PASS offline release checks'
