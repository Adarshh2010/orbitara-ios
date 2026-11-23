#!/bin/bash
# Builds the shared Kotlin core (chart engine, Moon, chart types) from the Android repo and puts
# OrbitaraCore.xcframework in Frameworks/. Run it after cloning, and after any change to shared/.
#
#   scripts/build-core.sh            debug build, faster
#   scripts/build-core.sh release    optimised, for TestFlight and the App Store
#
# The Android repo is expected beside this one, at ../Astrology 2. Set ORBITARA_ANDROID_DIR to
# use another checkout.
set -euo pipefail

IOS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ANDROID_DIR="${ORBITARA_ANDROID_DIR:-$IOS_DIR/../Astrology 2}"
CONFIG="${1:-debug}"
case "$CONFIG" in
  debug) TASK=assembleOrbitaraCoreDebugXCFramework ;;
  release) TASK=assembleOrbitaraCoreReleaseXCFramework ;;
  *) echo "usage: $0 [debug|release]" >&2; exit 2 ;;
esac

if [ -z "${JAVA_HOME:-}" ]; then
  for candidate in \
    /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
    if [ -d "$candidate" ]; then export JAVA_HOME="$candidate"; break; fi
  done
fi

# Kotlin/Native links with Xcode's tools. Use Xcode even when xcode-select still points at the
# standalone Command Line Tools.
if [ -z "${DEVELOPER_DIR:-}" ] && [[ "$(xcode-select -p 2>/dev/null)" != *Xcode*.app* ]] \
  && [ -d /Applications/Xcode.app/Contents/Developer ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

CORE_REVISION="$(python3 "$IOS_DIR/scripts/core-revision.py" "$ANDROID_DIR")"
"$ANDROID_DIR/gradlew" -p "$ANDROID_DIR/shared" "$TASK" --console=plain
if [ "$CORE_REVISION" != "$(python3 "$IOS_DIR/scripts/core-revision.py" "$ANDROID_DIR")" ]; then
  echo "Shared sources changed during the build. Run build-core.sh again before using this framework." >&2
  exit 1
fi

mkdir -p "$IOS_DIR/Frameworks"
CORE_STAGE="$(mktemp -d "$IOS_DIR/Frameworks/.orbitara-core.XXXXXX")"
trap 'rm -rf "$CORE_STAGE"' EXIT
cp -R "$ANDROID_DIR/shared/build/XCFrameworks/$CONFIG/OrbitaraCore.xcframework" "$CORE_STAGE/"
python3 "$IOS_DIR/scripts/check-core-build.py" --stamp "$CORE_STAGE/OrbitaraCore.xcframework" "$CONFIG" "$CORE_REVISION"
printf '%s\n' "$CORE_REVISION" > "$CORE_STAGE/source-revision.txt"
python3 "$IOS_DIR/scripts/check-core-build.py" "$CORE_STAGE/OrbitaraCore.xcframework" "$CONFIG" "$CORE_STAGE/source-revision.txt"
# Replace the old generated framework only after the entire new copy has been validated.
rm -rf "$IOS_DIR/Frameworks/OrbitaraCore.xcframework"
mv "$CORE_STAGE/OrbitaraCore.xcframework" "$IOS_DIR/Frameworks/"
mv "$CORE_STAGE/source-revision.txt" "$IOS_DIR/Orbitara/Resources/core_content_revision.txt"
echo "Frameworks/OrbitaraCore.xcframework ($CONFIG) is ready."
