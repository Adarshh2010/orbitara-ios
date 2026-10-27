#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Invite/EngagementStore.swift" "$repo_dir/Orbitara/Invite/ReviewOpportunity.swift" \
  "$repo_dir/Orbitara/Home/DailyPracticeRecorder.swift" "$repo_dir/Tests/EngagementChecks.swift" -o "$check_dir/check-engagement"
"$check_dir/check-engagement" "$repo_dir/../Astrology 2/shared/build/engagement-fixtures"
