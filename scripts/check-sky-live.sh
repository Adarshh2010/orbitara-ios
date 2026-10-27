#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixtures="$repo_dir/../Astrology 2/shared/build/sky-live-fixtures"
if [ ! -f "$fixtures/moon.json" ]; then echo "Run shared JVM sky-live tests first." >&2; exit 1; fi
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/App/AppLink.swift" "$repo_dir/Shared/SkyLiveSnapshot.swift" "$repo_dir/Shared/SkyActivityAttributes.swift" \
  "$repo_dir/Orbitara/LiveActivities/SkyLiveStore.swift" "$repo_dir/Tests/SkyLiveChecks.swift" -o "$check_dir/check-sky-live"
"$check_dir/check-sky-live" "$fixtures"
