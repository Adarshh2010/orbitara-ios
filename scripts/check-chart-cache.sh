#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$repo_dir/../Astrology 2/shared/build/chart-cache-fixtures/cases.json"
if [ ! -f "$fixture" ]; then echo "Run the shared JVM chart cache tests first." >&2; exit 1; fi
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Chart/ChartBirthInput.swift" \
  "$repo_dir/Orbitara/Chart/ChartSnapshot.swift" "$repo_dir/Orbitara/Chart/ChartCacheStorage.swift" \
  "$repo_dir/Orbitara/Chart/ChartCache.swift" "$repo_dir/Tests/ChartCacheChecks.swift" -o "$check_dir/check-chart-cache"
"$check_dir/check-chart-cache" "$fixture"
