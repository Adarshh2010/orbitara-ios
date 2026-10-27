#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Explore/TarotDailyStore.swift" "$repo_dir/Orbitara/Explore/TarotSessionModel.swift" \
  "$repo_dir/Tests/TarotSessionChecks.swift" -o "$check_dir/check-tarot"
"$check_dir/check-tarot" "$repo_dir/../Astrology 2/shared/build/tarot-session-fixtures/cases.json"
