#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Explore/PublishedLibraryStore.swift" \
  "$repo_dir/Orbitara/Explore/PublishedLibraryCache.swift" "$repo_dir/Tests/PublishedLibraryChecks.swift" -o "$check_dir/check-feed"
"$check_dir/check-feed"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Explore/PublicLibraryTransport.swift" \
  "$repo_dir/Tests/PublicLibraryTransportChecks.swift" -o "$check_dir/check-transport"
"$check_dir/check-transport"
