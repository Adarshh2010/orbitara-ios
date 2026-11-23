#!/usr/bin/env python3
"""Check the configuration/revision of the exact prebuilt Kotlin binaries used by Xcode."""
import hashlib
import json
import pathlib
import plistlib
import re
import sys
import tempfile


def binary_hashes(root):
    info = plistlib.loads((root / "Info.plist").read_bytes())
    result = {}
    platforms = set()
    for library in info["AvailableLibraries"]:
        identifier = library["LibraryIdentifier"]
        folder = library["LibraryPath"]
        if any(not isinstance(value, str) or pathlib.PurePath(value).name != value or value in (".", "..")
               for value in (identifier, folder)):
            raise ValueError("invalid framework layout")
        framework = root / identifier / folder
        executable = plistlib.loads((framework / "Info.plist").read_bytes())["CFBundleExecutable"]
        if not isinstance(executable, str) or pathlib.PurePath(executable).name != executable:
            raise ValueError("invalid framework executable")
        binary = framework / executable
        if not binary.resolve().is_relative_to(root.resolve()):
            raise ValueError("framework binary is outside its package")
        digest = hashlib.sha256()
        with binary.open("rb") as source:
            for block in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(block)
        result[binary.relative_to(root).as_posix()] = digest.hexdigest()
        if library["SupportedPlatform"] == "ios" and "arm64" in library["SupportedArchitectures"]:
            platforms.add(library.get("SupportedPlatformVariant", "device"))
    if not {"device", "simulator"}.issubset(platforms):
        raise ValueError("the shared core needs both iPhone and Apple-silicon simulator libraries")
    return result


def configuration(value):
    if not isinstance(value, str):
        raise ValueError("invalid build configuration")
    value = value.lower()
    if value not in ("debug", "release"):
        raise ValueError("unknown build configuration")
    return value


def revision(value):
    if re.fullmatch(r"[0-9a-f]{64}", value) is None:
        raise ValueError("invalid shared-source revision")
    return value


def stamp(root, mode, source_revision):
    record = {"schema": 1, "configuration": configuration(mode),
              "sourceRevision": revision(source_revision), "binaries": binary_hashes(root)}
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=root, delete=False) as output:
        temporary = pathlib.Path(output.name)
        json.dump(record, output, sort_keys=True)
        output.write("\n")
    temporary.replace(root / "OrbitaraBuild.json")


def check(root, mode, expected_revision):
    mode = configuration(mode)
    metadata = root / "OrbitaraBuild.json"
    if not metadata.is_file() or metadata.stat().st_size > 65_536:
        raise ValueError("the shared core has no valid build record")
    record = json.loads(metadata.read_text())
    if type(record["schema"]) is not int or record["schema"] != 1:
        raise ValueError("unknown shared-core build-record version")
    built = configuration(record["configuration"])
    if mode == "release" and built != "release":
        raise ValueError("Release requires the optimized shared core; the current one is Debug")
    if revision(record["sourceRevision"]) != revision(expected_revision):
        raise ValueError("the shared core and bundled source revision differ")
    if record["binaries"] != binary_hashes(root):
        raise ValueError("the shared-core binaries changed after their build was recorded")


if __name__ == "__main__":
    try:
        if len(sys.argv) == 5 and sys.argv[1] == "--stamp":
            # Reserved for build-core.sh after its named Gradle configuration and source checks.
            stamp(pathlib.Path(sys.argv[2]), sys.argv[3], sys.argv[4])
        elif len(sys.argv) == 4:
            check(pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3]).read_text().strip())
            print("Shared core configuration, source revision and binary hashes verified.")
        else:
            raise ValueError("usage: check-core-build.py FRAMEWORK CONFIGURATION REVISION_FILE")
    except (OSError, ValueError, KeyError, TypeError, plistlib.InvalidFileException) as error:
        print(f"Shared core check failed: {error}. Run scripts/build-core.sh release before archiving.", file=sys.stderr)
        sys.exit(1)
