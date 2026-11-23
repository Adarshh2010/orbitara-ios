#!/usr/bin/env python3
"""Publish one moon horizon catalog to the iOS and Android worktrees.

Pass an unpacked IANA tzdata release directory containing version, zone.tab and
backward. The optional second argument is the Android worktree path.
"""

import re
import sys
from pathlib import Path


def decimal_degrees(value: str, degree_digits: int) -> float:
    degrees = int(value[1:1 + degree_digits])
    remainder = value[1 + degree_digits:]
    minutes = int(remainder[:2])
    seconds = int(remainder[2:] or "0")
    return (1 if value[0] == "+" else -1) * (degrees + minutes / 60 + seconds / 3600)


def catalog(directory: Path) -> str:
    locations = {}
    for row in (directory / "zone.tab").read_text(encoding="utf-8").splitlines():
        if not row or row.startswith("#"):
            continue
        _, coordinates, zone, *_ = row.split("\t")
        latitude, longitude = re.fullmatch(r"([+-]\d{4}(?:\d{2})?)([+-]\d{5}(?:\d{2})?)", coordinates).groups()
        label = zone.split("/")[-1].replace("_", " ")
        locations[zone] = (label, decimal_degrees(latitude, 2), decimal_degrees(longitude, 3))

    aliases = {}
    for row in (directory / "backward").read_text(encoding="utf-8").splitlines():
        columns = row.partition("#")[0].split()
        if len(columns) == 3 and columns[0] == "Link":
            _, target, alias = columns
            if "/" in alias and not alias.startswith("Etc/") and alias not in locations:
                aliases[alias] = target

    remaining = aliases
    while remaining:
        resolved = {alias: locations[target] for alias, target in remaining.items() if target in locations}
        if not resolved:
            break
        locations.update(resolved)
        remaining = {alias: target for alias, target in remaining.items() if alias not in resolved}

    version = (directory / "version").read_text(encoding="utf-8").strip()
    header = f"# IANA tzdb {version} (public domain). Representative coordinates from zone.tab and backward.\n"
    header += "# https://www.iana.org/time-zones\n"
    return header + "".join(
        f"{zone}\t{label}\t{latitude:.6f}\t{longitude:.6f}\n"
        for zone, (label, latitude, longitude) in sorted(locations.items())
    )


if __name__ == "__main__":
    if not 2 <= len(sys.argv) <= 3:
        sys.exit("Usage: update-moon-horizons.py TZDATA_DIRECTORY [ANDROID_WORKTREE]")
    ios = Path(__file__).resolve().parent.parent
    android = Path(sys.argv[2]) if len(sys.argv) > 2 else ios.parent / "Astrology 2"
    if not (android / "app/build.gradle.kts").is_file():
        sys.exit(f"Android worktree not found at {android}")
    data = catalog(Path(sys.argv[1]))
    for target in (
        ios / "Orbitara/Resources/moon_horizons.txt",
        android / "app/src/main/assets/moon_horizons.txt",
    ):
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(data, encoding="utf-8")
