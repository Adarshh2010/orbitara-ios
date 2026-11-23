#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Premium/QuestionPack.swift" \
  "$repo_dir/Orbitara/Premium/QuestionPackPricing.swift" "$repo_dir/Tests/QuestionPackPricingChecks.swift" \
  -o "$check_dir/check-question-pack-pricing"
"$check_dir/check-question-pack-pricing"
