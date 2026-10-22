#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc "$repo_dir/Orbitara/Ask/AskAnswer.swift" "$repo_dir/Tests/AskAnswerChecks.swift" -o "$check_dir/check-ask-answer"
"$check_dir/check-ask-answer"
