#!/usr/bin/env python3
"""Orbitara's Instagram reels: 1080 x 1920, 30 fps, each about 15 to 20 seconds.

  python3 StoreArt/reels/make_reels.py <recordings_dir> [reel ...]

<recordings_dir> holds Simulator recordings (`xcrun simctl io <device> recordVideo`) named after
each reel. A reel is cut the way a person posts their own screen recording: the app fills the
frame (the status bar cropped off, as Instagram crops a tall recording), hard cuts, and words in
Instagram's own white text boxes. No phone, no backdrop and no music: the sound is added inside
Instagram (a trending sound, or the poster's own voiceover from captions.md).

Output: StoreArt/out/reels/<name>.mp4
"""
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
OUT = ROOT / "out/reels"
WORK = OUT / "work"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H, FPS = 1080, 1920, 30
# The recording scaled to the reel's width is 2348 tall; `crop` is where the 1920 window starts.
RH = round(W * 2622 / 1206 / 2) * 2

# Each reel: where the frame starts in the recording, where the words sit, the recording's pieces
# (start, length, speed) cut together, and the words as (from, to, text). In text, | breaks a line.
REELS = {
    "01_ex_texted": dict(
        crop=140, top=250,
        cuts=[(26.6, 3.4, 1.0), (55.8, 12.4, 1.0)],
        words=[(0.0, 3.1, "my ex texted me out of nowhere 🙃"),
               (3.1, 6.2, "so i asked my birth chart|instead of the group chat"),
               (6.2, 9.6, "“not yet. wait until the 14th” 😭"),
               (9.6, 13.0, "how did it guess it came|through a mutual friend"),
               (13.0, 15.8, "venus + mercury retrograde end nov 14|(app is orbitara)")]),
    "02_diwali_new_moon": dict(
        crop=170, top=440,
        cuts=[(40.5, 9.8, 1.4), (50.3, 49.0, 4.0)],
        words=[(0.0, 3.4, "this diwali the new moon|is in scorpio 🪔"),
               (3.4, 7.0, "the sign of letting go.|so i let go of one thing"),
               (10.4, 15.0, "you write it once|and watch it leave"),
               (15.0, 19.3, "lighter heart for the diyas this year ✨")]),
    "03_big_three": dict(
        crop=140, top=275, box="#000",
        cuts=[(71.5, 3.0, 1.0), (74.5, 22.0, 2.2), (97.5, 6.5, 1.0)],
        words=[(0.0, 3.0, "your sun sign is only a third of you"),
               (3.0, 7.0, "this app works out your rising|from the minute you were born"),
               (7.0, 13.0, "and actually shows the maths 🤓"),
               (13.0, 16.8, "capricorn rising. so THAT’S why|people think i’m so serious"),
               (16.8, 19.5, "drop your big three 👇")]),
    "04_dating_a_scorpio": dict(
        crop=140, top=960, box="#000",
        cuts=[(23.4, 8.4, 1.0), (32.4, 8.6, 1.0)],
        words=[(0.0, 2.9, "it’s scorpio season and i’m dating one 🦂"),
               (2.9, 5.6, "so obviously i checked our charts"),
               (5.6, 8.4, "93%?? ok i’ll take it"),
               (8.4, 13.4, "the passion read is a little|too accurate 😳"),
               (13.4, 17.0, "send this to your scorpio")]),
}

def render(name: str, html: str, transparent: bool = False) -> pathlib.Path:
    WORK.mkdir(parents=True, exist_ok=True)
    src = WORK / f".{name}.html"
    out = WORK / f"{name}.png"
    src.write_text(html)
    out.unlink(missing_ok=True)
    args = [CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
            f"--window-size={W},{H}", "--virtual-time-budget=3000", "--allow-file-access-from-files", f"--screenshot={out}"]
    if transparent:
        args.append("--default-background-color=00000000")
    subprocess.run(args + [src.as_uri()], check=True, capture_output=True)
    src.unlink()
    return out


def words(name: str, text: str, top: int, box: str = "#fff") -> pathlib.Path:
    """One caption in Instagram's Classic text with a background: each line its own white box."""
    lines = "".join(f'<div><span>{line}</span></div>' for line in text.split("|"))
    return render(name, f"""<!doctype html><html><head><meta charset="utf-8"><style>
* {{ margin: 0; padding: 0; box-sizing: border-box; }}
html, body {{ width: {W}px; height: {H}px; overflow: hidden; background: transparent; -webkit-font-smoothing: antialiased; }}
.c {{ position: absolute; left: 60px; right: 60px; top: {top}px; text-align: center;
  font-family: -apple-system, "SF Pro Text", system-ui, "Apple Color Emoji"; font-weight: 600; font-size: 50px;
  line-height: 1; letter-spacing: -.01em; color: {'#fff' if box == '#000' else '#000'}; }}
.c div {{ margin-top: -1px; }}
.c span {{ display: inline-block; background: {box}; padding: 16px 22px 15px; border-radius: 14px; }}
</style></head><body><div class="c">{lines}</div></body></html>""", transparent=True)


def run(*args):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def make(name: str, reel: dict, rec: pathlib.Path):
    # 1. The screen, full frame: the recording's pieces, hard cut together like a phone edit.
    parts = []
    for i, (start, length, speed) in enumerate(reel["cuts"]):
        out = WORK / f"{name}_s{i}.mp4"
        run("-i", str(rec / f"{name}.mp4"),
            # Simulator recordings write a frame only when the screen changes: hold the last one.
            "-vf", f"fps={FPS},tpad=stop_mode=clone:stop_duration=40,trim=start={start}:duration={length},"
                   f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale={W}:{RH}:flags=lanczos,"
                   f"crop={W}:{H}:0:{reel['crop']},format=yuv420p",
            "-an", "-c:v", "libx264", "-crf", "14", str(out))
        parts.append(out)
    length = sum(l / s for _, l, s in reel["cuts"])

    # 2. The words in time over it.
    loop = lambda png, d: ["-loop", "1", "-framerate", str(FPS), "-t", f"{d:.3f}", "-i", str(png)]
    inputs = sum([["-i", str(p)] for p in parts], [])
    fc = "".join(f"[{i}:v]" for i in range(len(parts))) + f"concat=n={len(parts)}:v=1:a=0[b0];"
    base, k = "[b0]", len(parts)
    for i, (begin, end, text) in enumerate(reel["words"]):
        end = min(end, length)
        d = end - begin
        inputs += loop(words(f"{name}_w{i}", text, reel["top"], reel.get("box", "#fff")), d)
        # Instagram text appears and leaves on a cut, no fades.
        fc += (f"[{k}:v]format=rgba,setpts=PTS-STARTPTS+{begin:.3f}/TB[c{k}];"
               f"{base}[c{k}]overlay=0:0:eof_action=pass[o{k}];")
        base, k = f"[o{k}]", k + 1
    fc += f"{base}format=yuv420p[v]"
    out = OUT / f"{name}.mp4"
    run(*inputs, "-filter_complex", fc, "-map", "[v]", "-t", f"{length:.3f}", "-r", str(FPS),
        "-c:v", "libx264", "-profile:v", "high", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(out))
    print(out, f"{length:.1f}s")


def main():
    rec = pathlib.Path(sys.argv[1])
    WORK.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or REELS:
        make(name, REELS[name], rec)


if __name__ == "__main__":
    main()
