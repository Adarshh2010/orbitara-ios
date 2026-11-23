#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
catalog="$repo_dir/Orbitara/Resources/moon_horizons.txt"
cp "$catalog" "$check_dir"
xcrun swiftc -swift-version 6 -default-isolation MainActor \
    "$repo_dir/Orbitara/Data/SkyHorizon.swift" "$repo_dir/Orbitara/Home/TodayMoonPlan.swift" \
    "$repo_dir/Tests/TodayMoonPlanChecks.swift" -o "$check_dir/check"
"$check_dir/check" "$catalog"
