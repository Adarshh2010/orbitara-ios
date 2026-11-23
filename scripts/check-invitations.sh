#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Invite/ReferralStore.swift" "$repo_dir/Orbitara/Invite/ReferralResponse.swift" \
  "$repo_dir/Orbitara/Invite/InvitationStore.swift" "$repo_dir/Orbitara/Invite/InvitePayload.swift" \
  "$repo_dir/Tests/InvitationChecks.swift" -o "$check_dir/check-invites"
"$check_dir/check-invites" "$repo_dir/../Astrology 2/shared/build/invitation-fixtures/cases.json"
