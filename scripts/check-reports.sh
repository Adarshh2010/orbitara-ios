#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
fixture="$repo_dir/../Astrology 2/shared/build/report-fixtures/compatibility.json"
if [ ! -f "$fixture" ]; then
  echo "Run the shared JVM report tests first to generate the fixture." >&2
  exit 1
fi
check_dir="${ORBITARA_REPORT_CHECK_DIR:-$(mktemp -d)}"
if [ -z "${ORBITARA_REPORT_CHECK_DIR:-}" ]; then trap 'rm -rf "$check_dir"' EXIT; fi
mkdir -p "$check_dir"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/Premium/OneTimeProduct.swift" "$repo_dir/Orbitara/Reports/ReportDocument.swift" "$repo_dir/Orbitara/Reports/ReportPDFWriter.swift" \
  "$repo_dir/Tests/ReportChecks.swift" -o "$check_dir/check-reports"
"$check_dir/check-reports" "$fixture" "$check_dir/compatibility.pdf" "$repo_dir/Orbitara/Resources/Fonts"
xcrun swiftc "$repo_dir/Orbitara/Premium/OneTimeProduct.swift" "$repo_dir/Orbitara/Reports/ReportDocument.swift" "$repo_dir/Orbitara/Reports/WrittenReportModel.swift" \
  "$repo_dir/Tests/ReportModelChecks.swift" -o "$check_dir/check-report-model"
"$check_dir/check-report-model" "$fixture"
if [ -n "${ORBITARA_REPORT_CHECK_DIR:-}" ]; then echo "PDF fixtures: $check_dir"; fi
