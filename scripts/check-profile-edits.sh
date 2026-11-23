#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/ProfileSession.swift" "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Orbitara/Data/ProfileStore.swift" \
  "$repo_dir/Tests/ProfileEditChecks.swift" -o "$check_dir/check-profile-edits"
"$check_dir/check-profile-edits"
