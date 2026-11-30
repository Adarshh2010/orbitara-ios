#!/bin/bash
# The weekly Moon plan: local-noon samples, clock changes, unknown birth time and the Ask questions
# it hands over (Android: WeeklyMoonPlanTest.kt).
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
xcrun swiftc -swift-version 6 -default-isolation MainActor \
    "$repo_dir/Orbitara/Sky/WeeklyMoonPlan.swift" "$repo_dir/Tests/WeeklyMoonChecks.swift" -o "$check_dir/check"
"$check_dir/check"
