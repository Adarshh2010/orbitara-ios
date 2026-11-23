"""Exercise the production build gate with fake frameworks in a temporary directory only."""
import json
import pathlib
import plistlib
import subprocess
import sys
import tempfile

script = pathlib.Path(__file__).resolve().parents[1] / "scripts/check-core-build.py"


def invoke(arguments, succeeds):
    result = subprocess.run([sys.executable, str(script), *map(str, arguments)], capture_output=True, text=True)
    assert (result.returncode == 0) == succeeds, result.stdout + result.stderr


with tempfile.TemporaryDirectory(prefix="orbitara-core-build-fixture-") as folder:
    directory = pathlib.Path(folder)
    root = directory / "OrbitaraCore.xcframework"
    root.mkdir()
    libraries = []
    for platform in ["device", "simulator"]:
        identifier = "ios-arm64" + ("-simulator" if platform == "simulator" else "")
        framework = root / identifier / "OrbitaraCore.framework"
        framework.mkdir(parents=True)
        (framework / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": "OrbitaraCore"}))
        (framework / "OrbitaraCore").write_bytes(("fake-binary-" + platform).encode())
        entry = {"LibraryIdentifier": identifier, "LibraryPath": "OrbitaraCore.framework",
                 "SupportedPlatform": "ios", "SupportedArchitectures": ["arm64"]}
        if platform == "simulator":
            entry["SupportedPlatformVariant"] = "simulator"
        libraries.append(entry)
    (root / "Info.plist").write_bytes(plistlib.dumps({"AvailableLibraries": libraries}))
    revision = directory / "revision.txt"
    revision.write_text("a" * 64 + "\n")
    invoke([root, "Release", revision], False)  # unstamped copy
    invoke(["--stamp", root, "debug", "a" * 64], True)
    invoke([root, "Debug", revision], True)
    invoke([root, "Release", revision], False)
    invoke(["--stamp", root, "release", "a" * 64], True)
    invoke([root, "Release", revision], True)
    invoke([root, "Debug", revision], True)  # a development build can reuse the optimized core
    revision.write_text("b" * 64)
    invoke([root, "Release", revision], False)
    revision.write_text("a" * 64)
    metadata = root / "OrbitaraBuild.json"
    original = metadata.read_bytes()
    record = json.loads(original)
    record["schema"] = 2
    metadata.write_text(json.dumps(record))
    invoke([root, "Release", revision], False)
    metadata.write_text("x" * 65_537)
    invoke([root, "Release", revision], False)
    metadata.write_bytes(original)
    binary = root / "ios-arm64/OrbitaraCore.framework/OrbitaraCore"
    binary.write_bytes(b"changed-after-stamping")
    invoke([root, "Release", revision], False)
    invoke([root, "Debug", revision], False)
    invoke(["--stamp", root, "release", "a" * 64], True)
    binary.unlink()
    invoke([root, "Release", revision], False)

print("Core build checks passed: missing/debug Release rejection, optimized Debug reuse, revision mismatch, future/oversized metadata and changed/missing binary rejection. Disposable fake frameworks only.")
