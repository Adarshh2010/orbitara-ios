#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="${ORBITARA_SHARE_CHECK_DIR:-$(mktemp -d)}"
if [ -z "${ORBITARA_SHARE_CHECK_DIR:-}" ]; then trap 'rm -rf "$check_dir"' EXIT; fi
mkdir -p "$check_dir"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Home/DailyReadingPresentation.swift" "$repo_dir/Orbitara/Sharing/ArtifactColor.swift" "$repo_dir/Orbitara/Sharing/ShareCardData.swift" \
  "$repo_dir/Orbitara/Sharing/ShareCardRenderer.swift" "$repo_dir/Orbitara/Sharing/ShareImageModel.swift" \
  "$repo_dir/Tests/ShareCardChecks.swift" -o "$check_dir/check-share-cards"
"$check_dir/check-share-cards" "$repo_dir/../Astrology 2/shared/build/share-card-fixtures" "$check_dir/proofs" "$repo_dir/Orbitara/Resources"
