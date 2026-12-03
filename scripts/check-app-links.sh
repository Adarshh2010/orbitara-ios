#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/App/AppLink.swift" "$repo_dir/Tests/AppLinkChecks.swift" -o "$check_dir/check-app-links"
"$check_dir/check-app-links"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/App/AppLink.swift" "$repo_dir/Orbitara/App/AppRouter.swift" \
  "$repo_dir/Orbitara/Data/ProfileSession.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopPolicy.swift" "$repo_dir/Orbitara/Notifications/DailyLoopContent.swift" \
  "$repo_dir/Tests/AppRouterChecks.swift" -o "$check_dir/check-app-router"
"$check_dir/check-app-router"
