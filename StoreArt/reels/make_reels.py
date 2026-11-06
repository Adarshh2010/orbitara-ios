#!/usr/bin/env python3
"""Orbitara's Instagram reels: 1080 x 1920, 30 fps, each about 20 seconds.

  python3 StoreArt/reels/make_reels.py <recordings_dir> [reel ...]

<recordings_dir> holds Simulator recordings (`xcrun simctl io <device> recordVideo`) named after
each reel. The app plays in one iPhone; the words above it are written the way a person captions
their own screen recording, in the system font, so the reel reads as someone's post rather than an
ad. Every reel is made twice: with the film's score, and silent, for adding a trending sound inside
Instagram (reels with in-app audio are the ones Instagram recommends).

Output: StoreArt/out/reels/<name>.mp4 and <name>_no_music.mp4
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

# The phone, in pixels: wide enough to read, its foot running off the bottom under Instagram's
# caption and buttons, its head clear of the words.
SW = 660
SH = round(SW * 2622 / 1206 / 2) * 2
SX, SY = (W - SW) // 2, 700
RADIUS = round(SW * 0.137)
BAND = round(SW * 0.044)  # bezel and titanium band

THEMES = {
    "night": dict(bg="radial-gradient(120% 70% at 50% 30%, #1d1712 0%, #0e0c10 50%, #07070a 100%)", ink="#F4ECDD",
                  gold="#D9BC80", engr_op=".14", band="#3a3833", shadow="rgba(0,0,0,.6)", grain=".10", blend="overlay"),
    "day": dict(bg="radial-gradient(120% 70% at 50% 25%, #fdf9f1 0%, #f4ecdd 55%, #e9dfcd 100%)", ink="#1f1812",
                gold="#8a6a2e", engr_op=".10", band="#cfc8bb", shadow="rgba(70,45,20,.32)", grain=".16", blend="multiply"),
}

# Each reel: theme, engraving, the recording's pieces (start, length, speed) cut together, and the
# words, as (from, to, text). In text, *word* is set in the serif italic.
REELS = {
    "01_ex_texted": dict(
        theme="night", plate="scorpio",
        cuts=[(26.6, 3.4, 1.0), (55.8, 12.4, 1.0)],
        words=[(0.0, 3.1, "venus <b>and</b> mercury are both<br>retrograde until nov 14"),
               (3.1, 6.2, "so when my ex texted me,<br>i asked my birth chart<br>instead of the group chat"),
               (6.2, 9.6, "“not yet.<br>*wait until the 14th.*”"),
               (9.6, 13.0, "it even guessed it came<br>through a mutual friend"),
               (13.0, 15.8, "ask yours before the 14th<br>app is *orbitara*")]),
    "02_diwali_new_moon": dict(
        theme="night", plate="dove",
        cuts=[(40.5, 9.8, 1.4), (50.3, 49.0, 4.0)],
        words=[(0.0, 3.4, "this diwali’s new moon<br>falls in *scorpio*"),
               (3.4, 7.0, "the sign of letting go.<br>so here’s mine"),
               (10.4, 15.0, "write it once.<br>*watch it leave.*"),
               (15.0, 19.3, "then light the diya<br>with a lighter heart")]),
    "03_big_three": dict(
        theme="day", plate="aries",
        cuts=[(71.5, 3.0, 1.0), (74.5, 22.0, 2.2), (97.5, 6.5, 1.0)],
        words=[(0.0, 3.0, "your sun sign is only<br>*a third of you*"),
               (3.0, 7.0, "this one works out your rising<br>from the minute you were born"),
               (7.0, 13.0, "and shows the maths<br>while it does it"),
               (13.0, 16.8, "capricorn rising. so that’s why<br>people think i’m *“so serious”*"),
               (16.8, 19.5, "what’s your big three?<br>*tell me below*")]),
    "04_dating_a_scorpio": dict(
        theme="day", plate="scorpio",
        cuts=[(23.4, 8.4, 1.0), (32.4, 8.6, 1.0)],
        words=[(0.0, 2.9, "it’s scorpio season<br>and i’m dating one"),
               (2.9, 5.6, "so obviously<br>i checked our charts"),
               (5.6, 8.4, "93%?<br>*ok i’ll take it*"),
               (8.4, 13.4, "and the passion read<br>is a little *too* accurate"),
               (13.4, 17.0, "cuffing season, approved.<br>check yours on *orbitara*")]),
}

FONTS = f"""
@font-face {{ font-family: Serif; src: url({ROOT.as_uri()}/assets/cormorantgaramond_regular.ttf); }}
* {{ margin: 0; padding: 0; box-sizing: border-box; }}
html, body {{ width: {W}px; height: {H}px; overflow: hidden; -webkit-font-smoothing: antialiased; }}
"""
GRAIN = ("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'><filter id='n'>"
         "<feTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/>"
         "<feColorMatrix values='0 0 0 0 .5 0 0 0 0 .5 0 0 0 0 .5 0 0 0 .55 0'/></filter>"
         "<rect width='100%' height='100%' filter='url(%23n)'/></svg>")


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


def stage(name: str, t: dict, plate: str) -> pathlib.Path:
    """The canvas, a faint engraving behind the words, and the phone's shadow; the screen is black."""
    ink = "_ink" if t is THEMES["day"] else ""
    return render(f"{name}_stage", f"""<!doctype html><html><head><meta charset="utf-8"><style>{FONTS}
body {{ background: {t['bg']}; }}
.grain {{ position: absolute; inset: 0; opacity: {t['grain']}; mix-blend-mode: {t['blend']}; background-image: url("{GRAIN}"); }}
</style></head><body>
<img src="{ROOT.as_uri()}/assets/engraving_{plate}{ink}.webp" style="position:absolute; width:1300px; left:-110px; top:-120px; opacity:{t['engr_op']}">
<div style="position:absolute; left:{SX}px; top:{SY}px; width:{SW}px; height:{SH}px; border-radius:{RADIUS}px; background:#000;
  box-shadow: 0 0 0 {BAND}px {t['band']}, 0 70px 140px {t['shadow']}, 0 20px 40px {t['shadow']};"></div>
<div class="grain"></div></body></html>""")


def frame(name: str, t: dict) -> pathlib.Path:
    """The iPhone over the recording: black bezel, titanium band, buttons and the Dynamic Island."""
    b = lambda left, top, h: (f'<div style="position:absolute; left:{left}px; top:{top}px; width:7px; height:{h}px; '
                              f'border-radius:4px; background:{t["band"]}; filter:brightness(1.15)"></div>')
    inner = BAND - 7
    return render(f"{name}_frame", f"""<!doctype html><html><head><style>{FONTS} body {{ background: transparent; }}</style></head><body>
<div style="position:absolute; left:{SX}px; top:{SY}px; width:{SW}px; height:{SH}px; border-radius:{RADIUS}px;
  box-shadow: 0 0 0 3px #000, 0 0 0 {inner}px #0a0a0b, 0 0 0 {inner + 2}px rgba(140,130,118,.9), 0 0 0 {BAND}px {t['band']}, 0 0 0 {BAND + 1}px rgba(0,0,0,.25);">
  <div style="position:absolute; left:50%; top:{round(SW * .027)}px; width:{round(SW * .311)}px; height:{round(SW * .0915)}px;
    transform:translateX(-50%); border-radius:99px; background:#000"></div></div>
{b(SX - BAND - 6, SY + 230, 60)}{b(SX - BAND - 6, SY + 330, 108)}{b(SX - BAND - 6, SY + 460, 108)}{b(SX + SW + BAND - 1, SY + 360, 156)}
</body></html>""", transparent=True)


def words(name: str, t: dict, text: str) -> pathlib.Path:
    """One caption, set like a person's own: the phone's system font, lower case, a serif accent."""
    import re
    text = re.sub(r"\*(.+?)\*", r"<em>\1</em>", text)
    return render(name, f"""<!doctype html><html><head><meta charset="utf-8"><style>{FONTS}
body {{ background: transparent; }}
.c {{ position: absolute; left: 76px; right: 76px; top: 300px; height: 360px; display: flex; align-items: flex-end;
  font-family: -apple-system, "SF Pro Display", system-ui; font-weight: 600; font-size: 62px; line-height: 1.12;
  letter-spacing: -.02em; color: {t['ink']}; }}
em {{ font-family: Serif; font-style: italic; font-weight: 400; font-size: 76px; letter-spacing: -.01em; color: {t['gold']}; }}
b {{ font-weight: 800; }}
</style></head><body><div class="c"><div>{text}</div></div></body></html>""", transparent=True)


def run(*args):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def make(name: str, reel: dict, rec: pathlib.Path):
    t = THEMES[reel["theme"]]
    # 1. The screen: the recording's pieces, hard cut together like a phone edit.
    parts = []
    for i, (start, length, speed) in enumerate(reel["cuts"]):
        out = WORK / f"{name}_s{i}.mp4"
        run("-i", str(rec / f"{name}.mp4"),
            # Simulator recordings write a frame only when the screen changes: hold the last one.
            "-vf", f"fps={FPS},tpad=stop_mode=clone:stop_duration=40,trim=start={start}:duration={length},"
                   f"setpts=(PTS-STARTPTS)/{speed},fps={FPS},scale={SW}:{SH}:flags=lanczos,format=yuv420p",
            "-an", "-c:v", "libx264", "-crf", "14", str(out))
        parts.append(out)
    screen = WORK / f"{name}_screen.mp4"
    run(*sum([["-i", str(p)] for p in parts], []), "-filter_complex",
        "".join(f"[{i}:v]" for i in range(len(parts))) + f"concat=n={len(parts)}:v=1:a=0[v]", "-map", "[v]",
        "-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p", str(screen))
    length = sum(l / s for _, l, s in reel["cuts"])

    # 2. The stage, the phone with the screen in it, and the words in time.
    mask = WORK / "mask.png"
    subprocess.run(["magick", "-size", f"{SW}x{SH}", "xc:black", "-fill", "white",
                    "-draw", f"roundrectangle 0,0,{SW - 1},{SH - 1},{RADIUS},{RADIUS}", str(mask)], check=True)
    loop = lambda png, d: ["-loop", "1", "-framerate", str(FPS), "-t", f"{d:.3f}", "-i", str(png)]
    inputs = loop(stage(name, t, reel["plate"]), length) + ["-i", str(screen)] + loop(frame(name, t), length) + loop(mask, length)
    fc = (f"[3:v]format=gray[m];[1:v]format=yuva420p[sv];[sv][m]alphamerge[sr];"
          f"[0:v][sr]overlay={SX}:{SY}[a0];[a0][2:v]overlay=0:0[b0];")
    base, k = "[b0]", 4
    for i, (begin, end, text) in enumerate(reel["words"]):
        if not text:
            continue
        end = min(end, length)
        d = end - begin
        inputs += loop(words(f"{name}_w{i}", t, text), d)
        fade_in = "" if begin == 0 else "fade=t=in:st=0:d=0.18:alpha=1,"
        fc += (f"[{k}:v]format=rgba,{fade_in}fade=t=out:st={d - 0.14:.3f}:d=0.14:alpha=1,"
               f"setpts=PTS-STARTPTS+{begin:.3f}/TB[c{k}];{base}[c{k}]overlay=0:0:eof_action=pass[o{k}];")
        base, k = f"[o{k}]", k + 1
    # A slow push in over the whole reel, so it never sits still.
    fc += (f"{base}scale={W * 2}:{H * 2},scale=w='trunc({W * 2}*(1+0.035*t/{length:.3f})/2)*2':h=-2:eval=frame,"
           f"crop={W * 2}:{H * 2},scale={W}:{H}:flags=lanczos,format=yuv420p[v]")
    silent = OUT / f"{name}_no_music.mp4"
    run(*inputs, "-filter_complex", fc, "-map", "[v]", "-t", f"{length:.3f}", "-r", str(FPS),
        "-c:v", "libx264", "-profile:v", "high", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(silent))

    # 3. The score underneath, faded at both ends.
    scored = OUT / f"{name}.mp4"
    run("-i", str(silent), "-i", str(ROOT / "video/score.m4a"), "-filter_complex",
        f"[1:a]atrim=0:{length:.3f},afade=t=in:d=0.3,afade=t=out:st={length - 1.6:.3f}:d=1.6[a]",
        "-map", "0:v", "-map", "[a]", "-c:v", "copy", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart",
        "-t", f"{length:.3f}", str(scored))
    print(scored, f"{length:.1f}s")


def main():
    rec = pathlib.Path(sys.argv[1])
    WORK.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or REELS:
        make(name, REELS[name], rec)


if __name__ == "__main__":
    main()
