#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$repo_dir/../Astrology 2/shared/build/wheel-aspect-fixtures/chart.json"
if [ ! -f "$fixture" ]; then echo "Run shared WheelAspectsTest first." >&2; exit 1; fi
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Chart/WheelLayout.swift" \
  "$repo_dir/Orbitara/Chart/ChartSnapshot.swift" "$repo_dir/Orbitara/Chart/WheelAspectFacts.swift" \
  "$repo_dir/Orbitara/Chart/CastChart.swift" "$repo_dir/Tests/WheelAspectChecks.swift" -o "$check_dir/check-wheel-aspects"
"$check_dir/check-wheel-aspects" "$fixture"
