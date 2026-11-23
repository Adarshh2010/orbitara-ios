#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
proof_dir="${ORBITARA_TYPEFACE_PROOF_DIR:-$check_dir/proofs}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Theme/SerifTypeface.swift" \
  "$repo_dir/Tests/SerifTypefaceChecks.swift" -o "$check_dir/check-serif"
"$check_dir/check-serif" "$repo_dir/Orbitara/Resources/Fonts" "$proof_dir"
