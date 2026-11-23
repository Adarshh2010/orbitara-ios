#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Home/DailyReadingChoice.swift" \
  "$repo_dir/Tests/DailyReadingChoiceChecks.swift" -o "$check_dir/check-choice"
"$check_dir/check-choice" "$repo_dir/../Astrology 2/shared/build/daily-reading-choice-fixtures/cases.json" "$repo_dir/../Astrology 2/shared/build/basis-guide-fixtures/cases.json"
