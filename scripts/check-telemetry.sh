#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Telemetry/ProductEvent.swift" \
  "$repo_dir/Orbitara/Telemetry/NotificationAttribution.swift" \
  "$repo_dir/Orbitara/Telemetry/TelemetryQueue.swift" "$repo_dir/Orbitara/Telemetry/TelemetryStore.swift" \
  "$repo_dir/Tests/TelemetryChecks.swift" -o "$check_dir/check-telemetry"
"$check_dir/check-telemetry" "$check_dir/batches.json"
node "$repo_dir/scripts/check-telemetry-contract.cjs" "$check_dir/batches.json" "$repo_dir/../Astrology 2/backend/functions"
python3 "$repo_dir/scripts/check-crash-symbols.py"
