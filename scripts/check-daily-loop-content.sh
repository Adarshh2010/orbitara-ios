#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
python3 "$repo_dir/scripts/daily-loop-content-fixtures.py" "$check_dir/fixtures.json"
xcrun swiftc -swift-version 6 -O "$repo_dir/Orbitara/Notifications/DailyLoopPolicy.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopContent.swift" "$repo_dir/Tests/DailyLoopContentChecks.swift" \
  -o "$check_dir/check-daily-loop-content"
"$check_dir/check-daily-loop-content" "$check_dir/fixtures.json"
