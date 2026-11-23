#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixtures="$repo_dir/../Astrology 2/shared/build/natal-fixtures"
check_dir="${ORBITARA_STUDIO_CHECK_DIR:-$(mktemp -d)}"
if [ -z "${ORBITARA_STUDIO_CHECK_DIR:-}" ]; then trap 'rm -rf "$check_dir"' EXIT; fi
mkdir -p "$check_dir"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/Premium/OneTimeProduct.swift" "$repo_dir/Orbitara/Reports/ReportDocument.swift" \
  "$repo_dir/Orbitara/Reports/ReportPDFWriter.swift" "$repo_dir/Orbitara/Chart/WheelLayout.swift" \
  "$repo_dir/Orbitara/Chart/NatalGlyphs.swift" "$repo_dir/Orbitara/Chart/ChartSnapshot.swift" \
  "$repo_dir/Orbitara/Chart/WheelAspectFacts.swift" \
  "$repo_dir/Orbitara/Sharing/ArtifactColor.swift" "$repo_dir/Orbitara/Chart/Studio/ChartStudioData.swift" "$repo_dir/Orbitara/Chart/Studio/VectorNatalWheel.swift" \
  "$repo_dir/Orbitara/Chart/Studio/ChartPosterWriter.swift" "$repo_dir/Tests/ChartStudioChecks.swift" -o "$check_dir/check-poster"
"$check_dir/check-poster" "$fixtures" "$check_dir/proofs" "$repo_dir/Orbitara/Resources/Fonts"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Chart/Studio/ChartArtifactModel.swift" "$repo_dir/Tests/ChartArtifactChecks.swift" -o "$check_dir/check-artifacts"
"$check_dir/check-artifacts"
