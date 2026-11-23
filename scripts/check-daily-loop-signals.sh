#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 -O "$repo_dir/Orbitara/Data/ProfileSession.swift" "$repo_dir/Orbitara/Data/UserProfile.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopPolicy.swift" "$repo_dir/Orbitara/Notifications/DailyLoopContent.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopSignalRecord.swift" "$repo_dir/Orbitara/Notifications/DailyLoopSignalsStore.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopSignalStorage.swift" "$repo_dir/Tests/DailyLoopSignalsChecks.swift" \
  -o "$check_dir/check-daily-loop-signals"
"$check_dir/check-daily-loop-signals"
