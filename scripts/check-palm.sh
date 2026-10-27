#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$repo_dir/../Astrology 2/shared/build/palm-fixtures/reading.json"
if [ ! -f "$fixture" ]; then echo "Run the shared JVM palm tests first." >&2; exit 1; fi
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/Palm/PalmReading.swift" "$repo_dir/Orbitara/Palm/PalmPhotoEncoder.swift" "$repo_dir/Orbitara/Palm/PalmSessionStore.swift" \
  "$repo_dir/Tests/PalmPhotoChecks.swift" -o "$check_dir/check-photo"
"$check_dir/check-photo"
xcrun swiftc "$repo_dir/Orbitara/Palm/PalmReading.swift" "$repo_dir/Orbitara/Palm/PalmModel.swift" \
  "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Tests/PalmModelChecks.swift" -o "$check_dir/check-model"
"$check_dir/check-model" "$fixture"
xcrun swiftc "$repo_dir/Orbitara/Data/AccountDeletionFlow.swift" "$repo_dir/Orbitara/Data/BackendClient.swift" "$repo_dir/Tests/BackendIdentityChecks.swift" -o "$check_dir/check-identity"
"$check_dir/check-identity"
