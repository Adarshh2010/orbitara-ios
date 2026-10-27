#!/usr/bin/env python3
"""Orbitara's feature film for YouTube and the Play listing: 1920 x 1080, light, about a minute.

  python3 StoreArt/video/make_film.py <recordings_dir>

<recordings_dir> holds Simulator recordings (`xcrun simctl io <device> recordVideo`) named after the
SCENES below. One iPhone stays put on parchment for the whole film while the app plays in it; each
feature gets a chapter caption beside it. Nothing on the screen is mocked up: every second is the
app running. Output: StoreArt/out/video/orbitara_film.mp4
"""
import pathlib
import subprocess
import sys

VIDEO = pathlib.Path(__file__).resolve().parent
ROOT = VIDEO.parent
OUT = ROOT / "out/video"
WORK = OUT / "work"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H, FPS = 1920, 1080, 30
XF = 0.35  # screen crossfade between features

# The phone, in pixels.
SW = 430
SH = round(SW * 2622 / 1206 / 2) * 2  # even, as H.264 needs
SX, SY = 1205, (H - SH) // 2
RADIUS = round(SW * 0.137)

# (recording, seconds into it, seconds of it, speed, numeral, eyebrow, headline, line)
SCENES = [
    ("film", 6.0, 25.5, 2.4, "I", "Real astronomy", "Where astrology <em>meets mathematics.</em>",
     "Your chart, worked out on screen from the minute you were born."),
    ("chart", 9.6, 5.6, 1.0, "II", "Western &amp; Vedic", "One sky, <em>read two ways.</em>",
     "The tropical wheel and the sidereal kundali, cast from the same moment."),
    ("home", 5.8, 6.0, 1.0, "III", "Every morning", "Your whole day, <em>in one tap.</em>",
     "What to lean into, what to let go of, and the Moon tonight."),
    ("ask", 7.6, 6.6, 1.0, "IV", "Ask anything", "“Am I an <em>attractive person?</em>”",
     "A real answer, with the placements behind it."),
    ("voice", 12.4, 4.4, 1.0, "V", "Voice", "Or just <em>say it.</em>",
     "Ask out loud, in your own words."),
    ("orba", 7.0, 21.0, 1.9, "VI", "Wellness · Orba", "Write it down. <em>Let it drift away.</em>",
     "One worry, one quiet minute, and a slow breath."),
    ("sound", 16.0, 4.2, 1.0, "VII", "Wellness · Sound", "Breathe with <em>a steady tone.</em>",
     "Seven tones and a circle to breathe with."),
    ("tarot", 11.9, 5.6, 1.0, "VIII", "Tarot", "A card <em>for today.</em>",
     "The full deck, with what each card asks of you."),
    ("palm", 6.6, 3.6, 1.0, "IX", "Palmistry", "The lines <em>of your hand.</em>",
     "Hold your palm to the camera and read what it shows."),
    ("report", 5.9, 4.2, 1.0, "X", "Reports", "Your year, <em>written for you.</em>",
     "Long reads on your chart and your 2027, to keep."),
]
INTRO, OUTRO = 3.4, 4.6

FONTS = f"""
@font-face {{ font-family: Serif; src: url({ROOT.as_uri()}/assets/cormorantgaramond_regular.ttf); }}
@font-face {{ font-family: Sans; src: url({ROOT.as_uri()}/assets/dmsans_regular.ttf); }}
@font-face {{ font-family: Caps; src: url({ROOT.as_uri()}/assets/cinzel_regular.ttf); }}
* {{ margin: 0; padding: 0; box-sizing: border-box; }}
html, body {{ width: {W}px; height: {H}px; overflow: hidden; -webkit-font-smoothing: antialiased; }}
"""
PAPER = f"""
body {{ background: radial-gradient(90% 120% at 64% 46%, #fdf9f1 0%, #f4ecdd 52%, #e9dfcd 100%); color: #241c14; }}
.grain {{ position: absolute; inset: 0; opacity: .14; mix-blend-mode: multiply; background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 .5 0 0 0 0 .5 0 0 0 0 .5 0 0 0 .55 0'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>"); }}
.mark {{ position: absolute; left: 140px; top: 74px; display: flex; align-items: center; gap: 16px; font-family: Caps; font-size: 17px; letter-spacing: .5em; color: #8a6a2e; }}
.mark img {{ height: 26px; filter: invert(1) sepia(1) saturate(2) hue-rotate(5deg) brightness(.55); }}
"""
TITANIUM = "#cfc8bb"


def render(name: str, html: str, transparent: bool = False) -> pathlib.Path:
    WORK.mkdir(parents=True, exist_ok=True)
    src = ROOT / f".{name}.html"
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


def stage() -> pathlib.Path:
    """Parchment, a faint engraving, the wordmark and the phone's shadow; the screen is black."""
    return render("f_stage", f"""<!doctype html><html><head><meta charset="utf-8"><style>{FONTS}{PAPER}</style></head><body>
<img src="{ROOT.as_uri()}/assets/engraving_cassiopeia_ink.webp" style="position:absolute; width:1250px; right:-260px; top:-160px; opacity:.09">
<div style="position:absolute; left:{SX}px; top:{SY}px; width:{SW}px; height:{SH}px; border-radius:{RADIUS}px; background:#000;
  box-shadow: 0 0 0 19px {TITANIUM}, 0 60px 120px rgba(70,45,20,.30), 0 18px 36px rgba(70,45,20,.20);"></div>
<div class="grain"></div>
<div class="mark"><img src="{ROOT.as_uri()}/assets/logo.png"><span>ORBITARA</span></div>
</body></html>""")


def frame() -> pathlib.Path:
    """The iPhone over the recording: black bezel, natural-titanium band, buttons and the Dynamic Island."""
    b = lambda left, top, h: f'<div style="position:absolute; left:{left}px; top:{top}px; width:5px; height:{h}px; border-radius:3px; background:linear-gradient(90deg,#b7afa2,#ddd6ca)"></div>'
    return render("f_frame", f"""<!doctype html><html><head><style>{FONTS} body {{ background: transparent; }}</style></head><body>
<div style="position:absolute; left:{SX}px; top:{SY}px; width:{SW}px; height:{SH}px; border-radius:{RADIUS}px;
  box-shadow: 0 0 0 2px #000, 0 0 0 14px #0a0a0b, 0 0 0 15.5px #8d867b, 0 0 0 19px {TITANIUM}, 0 0 0 20px rgba(80,60,30,.25);">
  <div style="position:absolute; left:50%; top:{round(SW * .027)}px; width:{round(SW * .311)}px; height:{round(SW * .0915)}px;
    transform:translateX(-50%); border-radius:99px; background:#000"></div></div>
{b(SX - 24, SY + 150, 40)}{b(SX - 24, SY + 220, 72)}{b(SX - 24, SY + 310, 72)}{b(SX + SW + 19, SY + 240, 104)}
</body></html>""", transparent=True)


def caption(i: int) -> pathlib.Path:
    _, _, _, _, numeral, eyebrow, headline, line = SCENES[i]
    return render(f"f_cap{i}", f"""<!doctype html><html><head><meta charset="utf-8"><style>{FONTS}
body {{ background: transparent; color: #241c14; }}
.c {{ position: absolute; left: 140px; width: 860px; top: 50%; transform: translateY(-50%); }}
.n {{ font-family: Caps; font-size: 20px; letter-spacing: .3em; color: #a8894c; }}
.e {{ font-family: Sans; font-weight: 600; font-size: 15px; letter-spacing: .34em; text-transform: uppercase; color: #8a6a2e; margin-top: 26px; display: flex; align-items: center; gap: 18px; }}
.e::before {{ content: ""; width: 54px; height: 1px; background: currentColor; opacity: .7; }}
h1 {{ font-family: Serif; font-weight: 400; font-size: 84px; line-height: 1.0; letter-spacing: -.012em; margin-top: 26px; }}
h1 em {{ font-style: italic; color: #8a6a2e; }}
p {{ font-family: Sans; font-size: 23px; line-height: 1.5; color: #5c4f40; margin-top: 30px; max-width: 640px; }}
</style></head><body><div class="c"><div class="n">{numeral}</div><div class="e">{eyebrow}</div><h1>{headline}</h1><p>{line}</p></div></body></html>""",
                  transparent=True)


def card(name: str, inner: str) -> pathlib.Path:
    return render(name, f"""<!doctype html><html><head><meta charset="utf-8"><style>{FONTS}{PAPER}
.c {{ position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; }}
.w {{ font-family: Caps; font-size: 30px; letter-spacing: .6em; padding-left: .6em; color: #8a6a2e; margin-top: 34px; }}
.q {{ font-family: Serif; font-style: italic; font-size: 64px; line-height: 1.08; margin-top: 40px; }}
.q em {{ color: #8a6a2e; }}
.s {{ font-family: Sans; font-size: 21px; letter-spacing: .08em; color: #5c4f40; margin-top: 34px; }}
img.l {{ height: 74px; filter: invert(1) sepia(1) saturate(2) hue-rotate(5deg) brightness(.55); }}
</style></head><body><img src="{ROOT.as_uri()}/assets/engraving_cassiopeia_ink.webp" style="position:absolute; width:1300px; left:310px; top:-140px; opacity:.07">
<div class="grain"></div><div class="c">{inner}</div></body></html>""")


def run(*args):
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def main():
    rec = pathlib.Path(sys.argv[1])
    WORK.mkdir(parents=True, exist_ok=True)

    # 1. The screen: each feature trimmed, sped, scaled to the phone, crossfaded into the next.
    parts, lengths = [], []
    for i, (name, start, length, speed, *_) in enumerate(SCENES):
        out = WORK / f"s{i}.mp4"
        run("-i", str(rec / f"{name}.mp4"),
            # Simulator recordings write a frame only when the screen changes, so a still ending is
            # missing from the file: hold the last frame for as long as the scene needs.
            "-vf", f"fps={FPS},tpad=stop_mode=clone:stop_duration=30,trim=start={start}:duration={length},setpts=(PTS-STARTPTS)/{speed},fps={FPS},"
                   f"scale={SW}:{SH}:flags=lanczos,format=yuv420p",
            "-an", "-c:v", "libx264", "-crf", "14", str(out))
        parts.append(out)
        lengths.append(length / speed)
    chain, last, offset, starts = "", "[0:v]", 0.0, [0.0]
    for i in range(1, len(parts)):
        offset += lengths[i - 1] - XF
        starts.append(offset)
        chain += f"{last}[{i}:v]xfade=transition=fade:duration={XF}:offset={offset:.3f}[x{i}];"
        last = f"[x{i}]"
    screen_len = offset + lengths[-1]
    screen = WORK / "screen.mp4"
    run(*sum([["-i", str(p)] for p in parts], []), "-filter_complex", chain.rstrip(";"), "-map", last,
        "-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p", str(screen))

    # 2. The stage: parchment, the phone with the screen in it, and a caption per feature.
    stage_png, frame_png = stage(), frame()
    mask = WORK / "mask.png"
    subprocess.run(["magick", "-size", f"{SW}x{SH}", "xc:black", "-fill", "white",
                    "-draw", f"roundrectangle 0,0,{SW - 1},{SH - 1},{RADIUS},{RADIUS}", str(mask)], check=True)
    caps = [caption(i) for i in range(len(SCENES))]
    inputs = ["-loop", "1", "-framerate", str(FPS), "-t", f"{screen_len}", "-i", str(stage_png),
              "-i", str(screen),
              "-loop", "1", "-framerate", str(FPS), "-t", f"{screen_len}", "-i", str(frame_png),
              "-loop", "1", "-framerate", str(FPS), "-t", f"{screen_len}", "-i", str(mask)]
    # The recording takes the screen's rounded corners before it goes behind the frame.
    fc = (f"[3:v]format=gray[m];[1:v]format=yuva420p[sv];[sv][m]alphamerge[sr];"
          f"[0:v][sr]overlay={SX}:{SY}[a0];[a0][2:v]overlay=0:0[b0];")
    base = "[b0]"
    for i, cap in enumerate(caps):
        begin = starts[i] + (0.15 if i else 0.35)
        end = starts[i] + lengths[i] - XF * 0.5
        dur = end - begin
        inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.3f}", "-i", str(cap)]
        k = 4 + i
        fc += (f"[{k}:v]format=rgba,fade=t=in:st=0:d=0.55:alpha=1,fade=t=out:st={dur - 0.4:.3f}:d=0.4:alpha=1,"
               f"setpts=PTS-STARTPTS+{begin:.3f}/TB[c{i}];"
               f"{base}[c{i}]overlay=0:0:eof_action=pass[o{i}];")
        base = f"[o{i}]"
    main_mp4 = WORK / "main.mp4"
    run(*inputs, "-filter_complex", fc + f"{base}format=yuv420p[v]", "-map", "[v]", "-t", f"{screen_len}",
        "-c:v", "libx264", "-crf", "15", str(main_mp4))

    # 3. Title and closing cards around it, and the score underneath.
    logo = f'<img class="l" src="{ROOT.as_uri()}/assets/logo.png">'
    intro = card("f_intro", f'{logo}<div class="w">ORBITARA</div><div class="q">Astrology that <em>shows its work.</em></div>')
    outro = card("f_outro", f'{logo}<div class="w">ORBITARA</div><div class="q">Your sky, read for you.</div>'
                            f'<div class="s">ON IPHONE AND ANDROID</div>')
    clips = []
    for name, png, dur in (("intro", intro, INTRO + 0.5), ("outro", outro, OUTRO)):
        out = WORK / f"{name}.mp4"
        run("-loop", "1", "-framerate", str(FPS), "-t", f"{dur}", "-i", str(png),
            "-vf", f"scale={W * 2}:{H * 2},scale=w='trunc({W * 2}*(1+0.03*t/{dur})/2)*2':h=-2:eval=frame,crop={W * 2}:{H * 2},scale={W}:{H}:flags=lanczos,format=yuv420p",
            "-c:v", "libx264", "-crf", "15", str(out))
        clips.append(out)
    total = INTRO + screen_len - 0.5 + OUTRO - 0.5
    score = VIDEO / "score.m4a"
    final = OUT / "orbitara_film.mp4"
    fc = (f"[0:v][1:v]xfade=transition=fade:duration=0.5:offset={INTRO}[v1];"
          f"[v1][2:v]xfade=transition=fade:duration=0.5:offset={INTRO + screen_len - 1.0:.3f}[v];"
          # The score, twice over with a long crossfade, so it runs the length of the film.
          f"[3:a][4:a]acrossfade=d=4:c1=tri:c2=tri,atrim=0:{total:.3f},afade=t=in:d=0.4,afade=t=out:st={total - 2.4:.3f}:d=2.4[au]")
    run("-i", str(clips[0]), "-i", str(main_mp4), "-i", str(clips[1]), "-i", str(score), "-i", str(score),
        "-filter_complex", fc, "-map", "[v]", "-map", "[au]", "-t", f"{total:.3f}", "-r", str(FPS),
        "-c:v", "libx264", "-profile:v", "high", "-crf", "17", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", str(final))
    print(final, f"{total:.1f}s")


if __name__ == "__main__":
    main()
