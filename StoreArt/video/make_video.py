#!/usr/bin/env python3
"""Orbitara's 30-second store video, 1080 x 1920, from a real Simulator recording.

  python3 StoreArt/video/make_video.py <film.mp4> [film_start_seconds] [--landscape]

<film.mp4> is `xcrun simctl io <device> recordVideo` of the chart reveal
(-orbitaraStep skyAssembly -orbitaraDark YES). The film plays inside an iPhone frame with its
Dynamic Island; the other scenes are the Play store frames with a slow push; cuts land on the
bells of score.m4a. Output: StoreArt/out/video/orbitara_preview.mp4, or with --landscape the
1920 x 1080 cut for YouTube (the Play promo video), orbitara_preview_landscape.mp4, where each scene
is laid out for the wide frame: words in a left column, the iPhone on the right.
"""
import pathlib
import subprocess
import sys

VIDEO = pathlib.Path(__file__).resolve().parent
ROOT = VIDEO.parent
sys.path.insert(0, str(ROOT))
import build  # noqa: E402

OUT = ROOT / "out/video"
WORK = OUT / "work"
FPS = 30
LANDSCAPE = "--landscape" in sys.argv
W, H = (1920, 1080) if LANDSCAPE else (1080, 1920)

# Bells in score.m4a; every cut lands on one.
CUTS = [0.0, 3.2, 17.4, 20.8, 24.2, 27.0, 30.4]
XF = 0.4  # crossfade

# The phone the film plays in, in pixels.
SCREEN_W = 420 if LANDSCAPE else 590
SCREEN_H = round(SCREEN_W * 2622 / 1206)
SCREEN_X = 1150 if LANDSCAPE else (W - SCREEN_W) // 2
SCREEN_Y = (H - SCREEN_H) // 2 if LANDSCAPE else 560
RADIUS = round(SCREEN_W * 0.137)
RING = 17

# The store CSS is sized for a portrait page; the wide frame scales it to a left column.
WIDE_CSS = """<style>
.top { left: 7vw; right: auto; width: 44vw; top: 50%; transform: translateY(-50%); }
.eyebrow { font-size: .95vw; gap: 1.1vw; } .eyebrow::before { width: 3.4vw; }
h1 { font-size: 5.3vw; margin-top: 2.6vh; } .sub { font-size: 1.5vw; max-width: 38vw; margin-top: 3vh; }
.quote { font-size: 4.3vw; } .mark { font-size: 1.05vw; top: 6vh; right: 4.4vw; } .mark img { height: 2.8vh; }
.card { position: static; margin-top: 5vh; border-radius: 1.3vw; padding: 1.7vw 2.1vw; width: 38vw; }
.card .label { font-size: .85vw; } .card .answer { font-size: 2.8vw; } .card .receipt { font-size: 1vw; }
.wave { height: 9vh; gap: .45vw; margin-top: 5vh; } .wave span { width: .42vw; }
</style>"""

def render(name: str, html: str, transparent: bool = False) -> pathlib.Path:
    src = ROOT / f".{name}.html"
    src.write_text(html)
    out = WORK / f"{name}{'_wide' if LANDSCAPE else ''}.png"
    args = [build.CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
            f"--window-size={W},{H}", "--virtual-time-budget=4000", "--allow-file-access-from-files", f"--screenshot={out}"]
    out.unlink(missing_ok=True)
    if transparent:
        args.append("--default-background-color=00000000")
    subprocess.run(args + [src.as_uri()], check=True, capture_output=True)
    src.unlink()
    return out


def page(body: str, mode: str, seed: int) -> str:
    return build.page((WIDE_CSS if LANDSCAPE else "") + body, mode, seed, stars=420 if LANDSCAPE else 260)


def centred(inner: str, mode: str, seed: int) -> str:
    return page(f'<div style="position:absolute; inset:0; z-index:5; display:flex; flex-direction:column; '
                f'align-items:center; justify-content:center; text-align:center; padding:0 9vw;">{inner}</div>', mode, seed)


def phone(shot: str, style: str = "") -> str:
    """A shot in the iPhone frame, at the size and place the film's phone takes in the wide frame."""
    width = round(SCREEN_W / 0.95)
    return build.device(shot, f"width:{width}px; left:{SCREEN_X - (width - SCREEN_W) // 2}px; top:{SCREEN_Y - round(width * .025)}px; {style}")


def wide_scenes() -> dict:
    """The four app scenes, composed for 1920 x 1080."""
    bars = "".join(f'<span style="height:{h}%"></span>' for h in [22, 40, 65, 90, 58, 34, 72, 100, 66, 38, 80, 52, 28, 60, 88, 44, 24, 54, 76, 36, 18])
    ex = page(build.engraving("scorpio", "width:62vw; right:-6vw; top:-10vh;", "night")
              + '<div class="top"><div class="eyebrow">Ask anything</div><p class="quote" style="margin-top:3vh">“Does my ex still think about me?”</p>'
                '<div class="card"><div class="label">Your chart says</div><div class="answer">Yes. More than they let on.</div>'
                '<div class="receipt">Venus in Aquarius, 2nd house · Saturn crossing your 4th</div></div></div>'
              + phone("ask_ex"), "night", 66)
    voice = page(build.engraving("lyra", "width:60vw; right:-8vw; top:-6vh;", "night")
                 + '<div class="top"><div class="eyebrow">Voice</div><h1>Just ask.<br><em>Out loud.</em></h1>'
                   '<p class="sub">Speak your question in your own words. Orbitara listens, then reads your chart.</p>'
                   f'<div class="wave">{bars}</div></div>'
                 + phone("voice"), "night", 44)
    day = page(build.engraving("aries", "width:64vw; right:-10vw; top:-8vh;", "day")
               + build.top("Every morning", "Your whole day,<br><em>in one tap.</em>", "Mood, what to lean into, what to let go of. Light or dark, as you like it.")
               + phone("home_dark", "transform:translateX(-250px) rotate(-6deg) scale(.9); z-index:3;")
               + phone("home_light", "transform:rotate(3deg); z-index:4;"), "day", 55)
    return {"ex": render("vw_ex", ex), "voice": render("vw_voice", voice), "day": render("vw_day", day)}


def stills():
    title = centred('<div class="eyebrow" style="justify-content:center">Orbitara</div>'
                    '<h1 style="margin-top:3vh">Where astrology<br><em>meets mathematics.</em></h1>', "night", 7)
    film_bg = page(build.engraving("orion", "width:60vw; right:-14vw; top:-6vh;" if LANDSCAPE else "width:120vw; right:-40vw; top:14vh;", "night")
                         + build.top("Real astronomy", "Your birth,<br><em>to the arc-minute.</em>",
                                     "Julian day, sidereal time, your horizon. Worked out on screen from the minute you were born." if LANDSCAPE else "")
                         + f'<div style="position:absolute; z-index:3; left:{SCREEN_X}px; top:{SCREEN_Y}px; width:{SCREEN_W}px; '
                           f'height:{SCREEN_H}px; border-radius:{RADIUS}px; background:#000; '
                           f'box-shadow:0 0 0 {RING}px #151517, 0 50px 110px rgba(0,0,0,.6);"></div>', "night", 17)
    frame = (f'<!doctype html><html><head><style>html,body{{margin:0;background:transparent;width:{W}px;height:{H}px;overflow:hidden}}'
             f'.s{{position:absolute; left:{SCREEN_X}px; top:{SCREEN_Y}px; width:{SCREEN_W}px; height:{SCREEN_H}px; border-radius:{RADIUS}px;'
             f'box-shadow:0 0 0 2px #070708, 0 0 0 {RING}px #1b1a1c, 0 0 0 {RING + 1}px rgba(255,255,255,.10);}}'
             f'.i{{position:absolute; left:50%; top:{round(SCREEN_W * .027)}px; width:{round(SCREEN_W * .311)}px; height:{round(SCREEN_W * .0915)}px;'
             f'transform:translateX(-50%); border-radius:99px; background:#000;}}'
             f'.b{{position:absolute; width:6px; border-radius:3px; background:#2b2a27;}}</style></head><body>'
             f'<div class="s"><div class="i"></div></div>'
             f'<div class="b" style="left:{SCREEN_X - RING - 5}px; top:{SCREEN_Y + 160}px; height:48px"></div>'
             f'<div class="b" style="left:{SCREEN_X - RING - 5}px; top:{SCREEN_Y + 240}px; height:80px"></div>'
             f'<div class="b" style="left:{SCREEN_X - RING - 5}px; top:{SCREEN_Y + 340}px; height:80px"></div>'
             f'<div class="b" style="left:{SCREEN_X + SCREEN_W + RING - 1}px; top:{SCREEN_Y + 260}px; height:110px"></div>'
             f'</body></html>')
    end = centred('<img src="assets/logo.png" style="height:7vh; filter:drop-shadow(0 0 30px rgba(217,188,128,.35))">'
                  f'<div style="font-family:Caps; font-size:{"2.5vw" if LANDSCAPE else "5.4vw"}; letter-spacing:.55em; color:#C8A96E; margin-top:3vh; padding-left:.55em">ORBITARA</div>'
                  f'<p class="quote" style="font-size:{"3.6vw" if LANDSCAPE else "7.4vw"}; margin-top:4vh">Your sky,<br>read for you.</p>'
                  '<p class="sub" style="margin-top:3vh">On iPhone and Android</p>', "night", 3)
    return {
        "title": render("v_title", title),
        "film_bg": render("v_film_bg", film_bg),
        "frame": render("v_frame", frame, transparent=True),
        "end": render("v_end", end),
    }


def main():
    film = pathlib.Path(sys.argv[1])
    numbers = [a for a in sys.argv[2:] if not a.startswith("--")]
    start = float(numbers[0]) if numbers else 5.6
    WORK.mkdir(parents=True, exist_ok=True)
    s = stills()
    play = ROOT / "out/playstore"
    app = wide_scenes() if LANDSCAPE else {"ex": play / "06_ex.png", "voice": play / "04_voice.png", "day": play / "05_your_day.png"}
    scenes = [
        ("still", s["title"]),
        ("film", None),
        ("still", app["ex"]),
        ("still", app["voice"]),
        ("still", app["day"]),
        ("still", s["end"]),
    ]
    clips = []
    for i, (kind, src) in enumerate(scenes):
        # Every clip but the last runs on by the crossfade it shares with the next one.
        dur = CUTS[i + 1] - CUTS[i] + (XF if i < len(scenes) - 1 else 0)
        out = WORK / f"clip{i}{'_wide' if LANDSCAPE else ''}.mp4"
        if kind == "still":
            # A slow push: 1.00 → 1.045 over the scene, from a 2x source so the motion stays smooth.
            vf = (f"scale={W * 2}:{H * 2}:flags=lanczos,"
                  f"scale=w='trunc({W * 2}*(1+0.045*t/{dur})/2)*2':h=-2:eval=frame:flags=bicubic,"
                  f"crop={W * 2}:{H * 2},scale={W}:{H}:flags=lanczos,format=yuv420p")
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS), "-t", f"{dur}", "-i", str(src),
                            "-vf", vf, "-r", str(FPS), "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", str(out)], check=True)
        else:
            # 25.4 s of the real film, played 1.8x, behind the phone frame.
            speed = 1.8
            src_len = dur * speed
            fc = (f"[1:v]trim=start={start}:duration={src_len},setpts=(PTS-STARTPTS)/{speed},fps={FPS},"
                  f"scale={SCREEN_W}:{SCREEN_H}:flags=lanczos[f];"
                  f"[0:v][f]overlay={SCREEN_X}:{SCREEN_Y}[a];[a][2:v]overlay=0:0,format=yuv420p[v]")
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-loop", "1", "-framerate", str(FPS), "-t", f"{dur}", "-i", str(s["film_bg"]),
                            "-i", str(film), "-loop", "1", "-framerate", str(FPS), "-t", f"{dur}", "-i", str(s["frame"]),
                            "-filter_complex", fc, "-map", "[v]", "-t", f"{dur}", "-r", str(FPS),
                            "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", str(out)], check=True)
        clips.append((out, dur))

    # Chain the crossfades, each starting on its cut.
    inputs, chain, last = [], "", "[0:v]"
    for i, (clip, _) in enumerate(clips):
        inputs += ["-i", str(clip)]
    for i in range(1, len(clips)):
        label = f"[x{i}]"
        chain += f"{last}[{i}:v]xfade=transition=fade:duration={XF}:offset={CUTS[i]}{label};"
        last = label
    score = VIDEO / "score.m4a"
    final = OUT / ("orbitara_preview_landscape.mp4" if LANDSCAPE else "orbitara_preview.mp4")
    total = CUTS[-1]
    chain += f"[{len(clips)}:a]afade=t=in:d=0.3,afade=t=out:st={total - 1.6}:d=1.6[au]"
    subprocess.run(["ffmpeg", "-y", "-v", "error", *inputs, "-i", str(score), "-filter_complex", chain.rstrip(";"),
                    "-map", last, "-map", "[au]", "-t", f"{total}", "-r", str(FPS), "-c:v", "libx264", "-profile:v", "high",
                    "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", str(final)], check=True)
    print(final)


if __name__ == "__main__":
    main()
