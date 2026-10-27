#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Home/DailyPracticeStore.swift" "$repo_dir/Orbitara/Home/DailyPracticeRecorder.swift" \
  "$repo_dir/Tests/DailyPracticeChecks.swift" -o "$check_dir/check-practice"
"$check_dir/check-practice" "$repo_dir/../Astrology 2/shared/build/practice-fixtures/cases.json"
