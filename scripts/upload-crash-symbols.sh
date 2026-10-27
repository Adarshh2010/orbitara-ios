#!/bin/bash
# Called by the archive-only Xcode phase. Explicit release opt-in, never a normal build upload.
set -euo pipefail
if [ "${ORBITARA_UPLOAD_CRASH_SYMBOLS:-NO}" != YES ] || [ "${CONFIGURATION:-}" != Release ] || [ "${PLATFORM_NAME:-}" != iphoneos ]; then
  echo "Crash symbol upload skipped. Enable ORBITARA_UPLOAD_CRASH_SYMBOLS for a signed Release archive."
  exit 0
fi
firebase_run="${BUILD_DIR%/Build/*}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"
if [ ! -x "$firebase_run" ]; then echo "Firebase Crashlytics run script was not found in SourcePackages." >&2; exit 1; fi
"$firebase_run"
