#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
node - "$repo_dir" > "$check_dir/campaigns.json" <<'JS'
const path = require('node:path');
const service = require(path.resolve(process.argv[2], '../Astrology 2/backend/functions/src/services/notificationService.js'));
process.stdout.write(JSON.stringify(service.DEFAULT_TEMPLATES.map(({ key, deepLink }) => ({ key, deepLink }))));
JS
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/App/AppLink.swift" "$repo_dir/Orbitara/App/AppRouter.swift" \
  "$repo_dir/Orbitara/Notifications/DailyLoopPolicy.swift" "$repo_dir/Orbitara/Notifications/DailyLoopContent.swift" \
  "$repo_dir/Orbitara/App/PushPayload.swift" "$repo_dir/Orbitara/Data/PushRegistrationStore.swift" \
  "$repo_dir/Tests/PushChecks.swift" -o "$check_dir/check-push"
"$check_dir/check-push" "$check_dir/campaigns.json"
