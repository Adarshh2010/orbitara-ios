#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/JournalSyncState.swift" "$repo_dir/Orbitara/Data/JournalStore.swift" \
  "$repo_dir/Orbitara/Journal/JournalPagePolicy.swift" "$repo_dir/Tests/JournalDraftChecks.swift" -o "$check_dir/check-journal"
"$check_dir/check-journal"
