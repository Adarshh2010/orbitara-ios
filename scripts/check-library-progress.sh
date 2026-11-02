#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Explore/LibraryProgressStore.swift" \
  "$repo_dir/Orbitara/Explore/LibraryProgressStorage.swift" "$repo_dir/Tests/LibraryProgressChecks.swift" -o "$check_dir/check-library"
"$check_dir/check-library"
