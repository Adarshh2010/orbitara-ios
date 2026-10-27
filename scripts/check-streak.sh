#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/Data/StreakStore.swift" "$repo_dir/Tests/StreakChecks.swift" -o "$check_dir/check-streak"
"$check_dir/check-streak"
