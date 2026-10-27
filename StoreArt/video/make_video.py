#!/usr/bin/env python3
"""Orbitara's 30-second store video, 1080 x 1920, from a real Simulator recording.

  python3 StoreArt/video/make_video.py <film.mp4> [film_start_seconds]

<film.mp4> is `xcrun simctl io <device> recordVideo` of the chart reveal
(-orbitaraStep skyAssembly -orbitaraDark YES). The film plays inside an iPhone frame with its
Dynamic Island; the other scenes are the Play store frames with a slow push; cuts land on the
bells of score.m4a. Output: StoreArt/out/video/orbitara_preview.mp4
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
W, H, FPS = 1080, 1920, 30

# Bells in score.m4a; every cut lands on one.
CUTS = [0.0, 3.2, 17.4, 20.8, 24.2, 27.0, 30.4]
XF = 0.4  # crossfade

# The phone the film plays in, in pixels.
SCREEN_W = 590
SCREEN_H = round(SCREEN_W * 2622 / 1206)
SCREEN_X = (W - SCREEN_W) // 2
SCREEN_Y = 560
RADIUS = round(SCREEN_W * 0.137)
RING = 17


def render(name: str, html: str, transparent: bool = False) -> pathlib.Path:
    src = ROOT / f".{name}.html"
    src.write_text(html)
    out = WORK / f"{name}.png"
    args = [build.CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
            f"--window-size={W},{H}", "--virtual-time-budget=4000", "--allow-file-access-from-files", f"--screenshot={out}"]
    if transparent:
        args.append("--default-background-color=00000000")
    subprocess.run(args + [src.as_uri()], check=True, capture_output=True)
    src.unlink()
    return out


def centred(inner: str, mode: str, seed: int) -> str:
    return build.page(f'<div style="position:absolute; inset:0; z-index:5; display:flex; flex-direction:column; '
                      f'align-items:center; justify-content:center; text-align:center; padding:0 9vw;">{inner}</div>', mode, seed)


def stills():
    title = centred('<div class="eyebrow" style="justify-content:center">Orbitara</div>'
                    '<h1 style="margin-top:3vh">Where astrology<br><em>meets mathematics.</em></h1>', "night", 7)
    film_bg = build.page(build.engraving("orion", "width:120vw; right:-40vw; top:14vh;", "night")
                         + build.top("Real astronomy", "Your birth,<br><em>to the arc-minute.</em>")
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
                  '<div style="font-family:Caps; font-size:5.4vw; letter-spacing:.55em; color:#C8A96E; margin-top:3vh; padding-left:.55em">ORBITARA</div>'
                  '<p class="quote" style="font-size:7.4vw; margin-top:4vh">Your sky,<br>read for you.</p>'
                  '<p class="sub" style="margin-top:3vh">On iPhone and Android</p>', "night", 3)
    return {
        "title": render("v_title", title),
        "film_bg": render("v_film_bg", film_bg),
        "frame": render("v_frame", frame, transparent=True),
        "end": render("v_end", end),
    }


def main():
    film = pathlib.Path(sys.argv[1])
    start = float(sys.argv[2]) if len(sys.argv) > 2 else 5.6
    WORK.mkdir(parents=True, exist_ok=True)
    s = stills()
    play = ROOT / "out/playstore"
    scenes = [
        ("still", s["title"]),
        ("film", None),
        ("still", play / "06_ex.png"),
        ("still", play / "04_voice.png"),
        ("still", play / "05_your_day.png"),
        ("still", s["end"]),
    ]
    clips = []
    for i, (kind, src) in enumerate(scenes):
        # Every clip but the last runs on by the crossfade it shares with the next one.
        dur = CUTS[i + 1] - CUTS[i] + (XF if i < len(scenes) - 1 else 0)
        out = WORK / f"clip{i}.mp4"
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
    final = OUT / "orbitara_preview.mp4"
    total = CUTS[-1]
    chain += f"[{len(clips)}:a]afade=t=in:d=0.3,afade=t=out:st={total - 1.6}:d=1.6[au]"
    subprocess.run(["ffmpeg", "-y", "-v", "error", *inputs, "-i", str(score), "-filter_complex", chain.rstrip(";"),
                    "-map", last, "-map", "[au]", "-t", f"{total}", "-r", str(FPS), "-c:v", "libx264", "-profile:v", "high",
                    "-crf", "17", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", str(final)], check=True)
    print(final)


if __name__ == "__main__":
    main()
