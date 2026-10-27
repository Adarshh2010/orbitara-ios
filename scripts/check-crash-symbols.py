#!/usr/bin/env python3
"""Verify symbol-upload guards using a fake SDK, without any Firebase upload."""
import os
import pathlib
import subprocess
import tempfile

script = pathlib.Path(__file__).resolve().with_name("upload-crash-symbols.sh")
with tempfile.TemporaryDirectory() as folder:
    root = pathlib.Path(folder)
    fake = root / "SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"
    fake.parent.mkdir(parents=True)
    marker = root / "upload-called"
    fake.write_text('#!/bin/bash\nprintf invoked > "$ORBITARA_TEST_RECEIPT"\n')
    fake.chmod(0o755)
    base = {**os.environ, "BUILD_DIR": str(root / "Build/Products"), "ORBITARA_TEST_RECEIPT": str(marker)}
    base.pop("ORBITARA_UPLOAD_CRASH_SYMBOLS", None)
    cases = [(None, "Release", "iphoneos", False), ("NO", "Release", "iphoneos", False),
             ("YES", "Debug", "iphoneos", False), ("YES", "Release", "iphonesimulator", False),
             ("YES", "Release", "iphoneos", True)]
    for enabled, config, platform, expected in cases:
        marker.unlink(missing_ok=True)
        env = {**base, "CONFIGURATION": config, "PLATFORM_NAME": platform}
        if enabled is not None:
            env["ORBITARA_UPLOAD_CRASH_SYMBOLS"] = enabled
        subprocess.run(["bash", str(script)], env=env, check=True, stdout=subprocess.DEVNULL)
        assert marker.exists() == expected, (enabled, config, platform)
print("Archive upload guards passed against a fake SDK; no Firebase upload executed.")
