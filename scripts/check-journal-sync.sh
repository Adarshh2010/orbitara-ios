#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/JournalSyncState.swift" \
  "$repo_dir/Orbitara/Data/JournalStore.swift" "$repo_dir/Orbitara/Data/JournalSyncCoordinator.swift" \
  "$repo_dir/Tests/JournalSyncChecks.swift" -o "$check_dir/check-journal-sync"
"$check_dir/check-journal-sync" "$check_dir/wire.json"
node "$repo_dir/scripts/check-journal-wire.cjs" "$check_dir/wire.json" "$repo_dir/../Astrology 2/backend/functions"
