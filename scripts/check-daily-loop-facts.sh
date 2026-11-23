#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 -O "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Orbitara/Data/ProfileSession.swift" \
  "$repo_dir/Orbitara/Chart/ChartSnapshot.swift" "$repo_dir/Orbitara/Data/DailyHoroscopeService.swift" "$repo_dir/Orbitara/Data/ReadingText.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopPolicy.swift" "$repo_dir/Orbitara/Notifications/DailyLoopContent.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopSignalRecord.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopFactsProvider.swift" "$repo_dir/Tests/DailyLoopFactsChecks.swift" \
  -o "$check_dir/check-daily-loop-facts"
"$check_dir/check-daily-loop-facts"
