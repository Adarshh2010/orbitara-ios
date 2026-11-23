#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcrun swiftc -swift-version 6 "$repo_dir/Orbitara/Data/ProfileSession.swift" "$repo_dir/Orbitara/Data/UserProfile.swift" "$repo_dir/Orbitara/Data/ProfileStore.swift" \
  "$repo_dir/Tests/ProfilePortraitChecks.swift" -o "$check_dir/check-portraits"
"$check_dir/check-portraits"
python3 - "$repo_dir" <<'PY'
import json, pathlib, re, struct, sys
root = pathlib.Path(sys.argv[1])
source = (root / '../Astrology 2/app/src/main/java/com/orbitara/astrology/data/AvatarCatalog.kt').read_text()
ids = re.findall(r'AvatarItem\("([^"]+)"', source)
assert len(ids) == 14 and len(set(ids)) == 14
for name in ids:
    asset = root / 'Orbitara/Assets.xcassets' / (name + '.imageset')
    contents = json.loads((asset / 'Contents.json').read_text())
    data = (asset / contents['images'][0]['filename']).read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    width, height = struct.unpack('>II', data[16:24])
    assert width >= 192 and height >= 192 and max(width, height) <= 256, (name, width, height)
print('Portrait assets checked: all 14 Android IDs resolve to bundled PNGs sized for the native picker/profile.')
PY
