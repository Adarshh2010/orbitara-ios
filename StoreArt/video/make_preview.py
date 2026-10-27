#!/usr/bin/env python3
"""The App Store app preview: 886 x 1920, under 30 seconds, nothing but the app.

  python3 StoreArt/video/make_preview.py <recordings_dir>

Apple's rules for previews: 15 to 30 seconds, captured from the app itself, no device frames or
hands, H.264 at no more than 30 fps, stereo AAC. So this is the Simulator recordings full-bleed,
cut together with short dissolves over the score. Output: StoreArt/out/video/orbitara_appstore_preview.mp4
"""
import pathlib
import subprocess
import sys

VIDEO = pathlib.Path(__file__).resolve().parent
ROOT = VIDEO.parent
OUT = ROOT / "out/video"
WORK = OUT / "work"
W, H, FPS = 886, 1920, 30
XF = 0.35

# (recording, seconds into it, seconds of it, speed)
SCENES = [
    ("film", 6.0, 18.0, 2.4),    # the chart worked out: globe, day count, sidereal time, horizon
    ("chart", 10.8, 4.2, 1.0),   # Western wheel, then the Vedic kundali
    ("home", 6.0, 3.8, 1.0),     # the day, then the Moon
    ("ask", 8.4, 4.6, 1.0),      # a question, the reading, the answer
    ("voice", 12.6, 3.0, 1.0),   # asked out loud
    ("orba", 8.0, 11.4, 2.6),    # a worry written down and let go
    ("tarot", 12.4, 3.4, 1.0),   # the card of the day turned over
]


def run(*args):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def main():
    rec = pathlib.Path(sys.argv[1])
    WORK.mkdir(parents=True, exist_ok=True)
    parts, lengths = [], []
    for i, (name, start, length, speed) in enumerate(SCENES):
        out = WORK / f"p{i}.mp4"
        # Recordings hold no frames while the screen is still: pad with the last one, then trim.
        run("-i", str(rec / f"{name}.mp4"),
            "-vf", f"fps={FPS},tpad=stop_mode=clone:stop_duration=30,trim=start={start}:duration={length},"
                   f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale={W}:-2:flags=lanczos,crop={W}:{H},format=yuv420p",
            "-an", "-c:v", "libx264", "-crf", "14", str(out))
        parts.append(out)
        lengths.append(length / speed)
    chain, last, offset = "", "[0:v]", 0.0
    for i in range(1, len(parts)):
        offset += lengths[i - 1] - XF
        chain += f"{last}[{i}:v]xfade=transition=fade:duration={XF}:offset={offset:.3f}[x{i}];"
        last = f"[x{i}]"
    total = round(offset + lengths[-1], 2)
    assert 15 <= total <= 30, f"App previews run 15 to 30 seconds; this one is {total}"
    chain += f"[{len(parts)}:a]atrim=0:{total},afade=t=in:d=0.3,afade=t=out:st={total - 1.8}:d=1.8,aresample=48000,aformat=channel_layouts=stereo[au]"
    final = OUT / "orbitara_appstore_preview.mp4"
    run(*sum([["-i", str(p)] for p in parts], []), "-i", str(VIDEO / "score.m4a"),
        "-filter_complex", chain, "-map", last, "-map", "[au]", "-t", f"{total}", "-r", str(FPS),
        "-c:v", "libx264", "-profile:v", "high", "-level", "4.0", "-crf", "16", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", str(final))
    print(final, f"{total}s")


if __name__ == "__main__":
    main()
