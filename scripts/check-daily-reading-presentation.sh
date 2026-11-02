#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Home/DailyReadingPresentation.swift" \
  "$repo_dir/Tests/DailyReadingPresentationChecks.swift" -o "$check_dir/check-today"
"$check_dir/check-today" "$repo_dir/../Astrology 2/shared/build/daily-reading-fixtures/cases.json"
