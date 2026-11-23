#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Ask/AskModel.swift" "$repo_dir/Orbitara/Ask/AskAnswer.swift" \
  "$repo_dir/Orbitara/Ask/AnswerReport.swift" \
  "$repo_dir/Orbitara/Ask/AskRecovery.swift" "$repo_dir/Orbitara/Data/QuestionCheckoutStorage.swift" \
  "$repo_dir/Orbitara/Data/QuestionCheckout.swift" "$repo_dir/Orbitara/Premium/QuestionPack.swift" \
  "$repo_dir/Orbitara/Premium/ProBenefits.swift" \
  "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Orbitara/Data/ProfileSession.swift" "$repo_dir/Tests/AskModelChecks.swift" -o "$check_dir/check-ask-model"
"$check_dir/check-ask-model"
