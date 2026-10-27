#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixtures="$repo_dir/../Astrology 2/shared/build/sky-live-fixtures"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
proof_dir="${ORBITARA_SKY_PROOF_DIR:-$check_dir/proofs}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Shared/SkyLiveSnapshot.swift" "$repo_dir/OrbitaraWidgets/WidgetPalette.swift" \
  "$repo_dir/OrbitaraWidgets/SkyActivityCard.swift" "$repo_dir/Tests/SkyActivityRenderChecks.swift" -o "$check_dir/render-sky"
"$check_dir/render-sky" "$fixtures" "$proof_dir"
