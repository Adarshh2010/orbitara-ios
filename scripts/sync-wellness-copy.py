#!/usr/bin/env python3
"""Export Android's UI copy and bundled audio without rewriting its tone descriptions."""
import json
import re
import shutil
from pathlib import Path

root = Path(__file__).resolve().parents[1]
android = root.parent / "Astrology 2/app/src/main"
source = (android / "java/com/orbitara/astrology/ui/explore/SoundSanctuaryScreen.kt").read_text()
literal = r'"(?:[^"\\]|\\.)*"'
tones = []
for block in re.findall(r'    Tone\(\n(.*?)\n    \),', source, re.S):
    tone = {"hz": int(re.search(r'hz = (\d+)', block)[1])}
    for key in ["name", "oneLine", "ritual", "story", "evidenceNote"]:
        tone[key] = json.loads(re.search(rf'{key} = ({literal})', block)[1])
    tone["moments"] = [json.loads(x) for x in re.findall(literal, re.search(r'moments = listOf\((.*?)\)', block)[1])]
    tone["evidence"] = "Early research" if "Evidence.EARLY_RESEARCH" in block else "Tradition, not yet studied"
    tones.append(tone)
assert [t["hz"] for t in tones] == [432, 528, 639, 741, 396, 852, 963]
copy = (android / "java/com/orbitara/astrology/ui/void_/VoidCopy.kt").read_text()
timeline = [{"start": float(a), "end": float(b), "text": json.loads(c)} for a, b, c in re.findall(rf'TimedMessage\(([\d.]+)f, ([\d.]+)f, ({literal})\)', copy)]
assert len(timeline) == 9 and timeline[0]["start"] == 0 and timeline[-1]["end"] == 1
resources = root / "Orbitara/Resources/Wellness"
resources.mkdir(parents=True, exist_ok=True)
(resources / "wellness-copy.json").write_text(json.dumps({"tones": tones, "timeline": timeline}, ensure_ascii=False, indent=2) + "\n")
for name in ["orba_piano"] + [f'freq_{t["hz"]}' for t in tones]:
    shutil.copyfile(android / f"res/raw/{name}.mp3", resources / f"{name}.mp3")
print("Synced seven tone descriptions, nine breathing lines and eight original audio tracks.")
