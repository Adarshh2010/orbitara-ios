#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
for mode in release debug; do
  launch_flags=(-swift-version 6 -default-isolation MainActor)
  if [ "$mode" = debug ]; then launch_flags+=(-D DEBUG); fi
  xcrun swiftc "${launch_flags[@]}" \
    "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Orbitara/App/DebugLaunch.swift" \
    "$repo_dir/Tests/ReleaseLaunchChecks.swift" -o "$check_dir/check-$mode"
  "$check_dir/check-$mode"
done
