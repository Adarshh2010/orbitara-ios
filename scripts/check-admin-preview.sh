#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/AccountState.swift" \
  "$repo_dir/Orbitara/Profile/AdminAccess.swift" "$repo_dir/Orbitara/Profile/AdminPreviewStore.swift" \
  "$repo_dir/Tests/AdminPreviewChecks.swift" -o "$check_dir/check-admin"
"$check_dir/check-admin"
