#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/ReadingText.swift" "$repo_dir/Orbitara/Home/ReadingHistory.swift" "$repo_dir/Orbitara/Home/ReadingRecordStorage.swift" \
  "$repo_dir/Orbitara/Home/ReadingRecordStore.swift" "$repo_dir/Orbitara/Home/ReadingTimelineModel.swift" \
  "$repo_dir/Tests/ReadingTimelineChecks.swift" -o "$check_dir/check-history"
"$check_dir/check-history"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/ReadingText.swift" "$repo_dir/Orbitara/Home/ReadingHistory.swift" "$repo_dir/Orbitara/Home/PublishedReadingService.swift" \
  "$repo_dir/Orbitara/Data/DailyHoroscopeService.swift" "$repo_dir/Tests/PublishedReadingChecks.swift" -o "$check_dir/check-published"
"$check_dir/check-published"
