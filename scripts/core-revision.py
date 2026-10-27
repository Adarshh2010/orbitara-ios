#!/usr/bin/env python3
"""Deterministic revision of shared engine, authored content and build dependencies."""
import hashlib
import pathlib
import sys

root = pathlib.Path(sys.argv[1]).resolve()
files = []
for directory in ("shared/src/commonMain", "shared/src/iosMain"):
    files.extend(path for path in (root / directory).rglob("*") if path.is_file())
for name in ("shared/build.gradle.kts", "shared/gradle.properties", "shared/settings.gradle.kts",
             "gradle/libs.versions.toml", "gradle/wrapper/gradle-wrapper.properties"):
    path = root / name
    if path.is_file():
        files.append(path)
digest = hashlib.sha256()
for path in sorted(files, key=lambda path: path.relative_to(root).as_posix()):
    digest.update(path.relative_to(root).as_posix().encode() + b"\0")
    digest.update(path.read_bytes() + b"\0")
print(digest.hexdigest())
