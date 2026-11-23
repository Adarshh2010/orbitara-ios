#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Premium/QuestionPack.swift" \
  "$repo_dir/Orbitara/Data/QuestionCheckout.swift" "$repo_dir/Orbitara/Data/QuestionCheckoutStorage.swift" \
  "$repo_dir/Tests/QuestionCheckoutChecks.swift" -o "$check_dir/check-checkout"
"$check_dir/check-checkout"
