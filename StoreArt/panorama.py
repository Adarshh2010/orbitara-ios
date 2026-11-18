#!/usr/bin/env python3
"""Orbitara App Store screenshots as one connected panorama.

Ten frames share one night sky, one orbit line and one set of glows, so the row reads as a single
piece as the reader scrolls. Each frame is a two-line headline over one straight phone that runs off
the bottom edge; a few frames lift one real piece of the screen out of the phone. Frame one is the
brand frame: no phone, the offer on laurels, the wheel crossing into frame two.

Usage: python3 StoreArt/panorama.py   (screens are read from StoreArt/shots/<name>.png)
Output: StoreArt/out/panorama/NN_<name>.png at 1290 x 2796 (App Store 6.9").
"""
import pathlib
import random
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H = 1290, 2796
SHOT_W, SHOT_H = 1206, 2622

FRAMES = ["intro", "ask", "closeness", "bigthree", "compat", "today", "western", "vedic", "wellness", "more"]

CSS = """
@font-face { font-family: 'OrbSerif'; src: url(assets/cormorantgaramond_regular.ttf); font-weight: 300 700; }
@font-face { font-family: 'OrbSans'; src: url(assets/dmsans_regular.ttf); }
@font-face { font-family: 'OrbCaps'; src: url(assets/cinzel_regular.ttf); }
* { margin: 0; padding: 0; box-sizing: border-box; }
html, body { width: 1290px; height: 2796px; overflow: hidden; background: #F8F5EE; }
/* The app's own day palette: paper, ink and a little gold, with its area colours as soft washes. */
#strip { position: absolute; left: 0; top: 0; width: 12900px; height: 2796px; font-family: 'OrbSans'; color: #1C1917;
  -webkit-font-smoothing: antialiased; background:
    radial-gradient(1500px 1300px at 900px 2300px, rgba(228,211,179,.85), transparent 70%),
    radial-gradient(1400px 1200px at 3300px 1300px, rgba(227,165,160,.30), transparent 70%),
    radial-gradient(1500px 1300px at 5800px 2000px, rgba(169,195,162,.30), transparent 70%),
    radial-gradient(1600px 1200px at 8300px 1200px, rgba(187,176,224,.30), transparent 70%),
    radial-gradient(1500px 1300px at 10900px 2100px, rgba(224,189,114,.30), transparent 70%),
    linear-gradient(180deg, #FBF8F2 0%, #F8F5EE 55%, #F1ECE1 100%); }
canvas#stars, svg#orbit { position: absolute; left: 0; top: 0; }
.frame { position: absolute; top: 0; width: 1290px; height: 2796px; }
h1 { position: absolute; left: 60px; right: 60px; top: 230px; text-align: center; font-family: 'OrbSerif'; font-weight: 300;
  font-size: 150px; line-height: .98; letter-spacing: -.015em; color: #1C1917; z-index: 5; }
h1 b { font-weight: 300; color: #9A7B38; }
.phone { position: absolute; z-index: 4; }
.bezel { position: relative; border-radius: 150px; padding: 24px;
  background: linear-gradient(145deg, #55524a, #18181a 36%, #34332f 68%, #0e0e10);
  box-shadow: 0 0 0 3px #060607 inset, 0 0 0 6px rgba(255,255,255,.08) inset, 0 60px 120px rgba(60,42,20,.26), 0 18px 40px rgba(60,42,20,.16); }
.screen { position: relative; border-radius: 128px; overflow: hidden; background: #000; }
.screen img { display: block; width: 100%; }
.island { position: absolute; left: 50%; top: 26px; width: 30%; height: 88px; transform: translateX(-50%); border-radius: 99px; background: #000; }
.lift { position: absolute; z-index: 6; border-radius: 44px; background-repeat: no-repeat;
  box-shadow: 0 40px 90px rgba(60,42,20,.24), 0 0 0 1.5px rgba(154,123,56,.28); }
.brand { position: absolute; left: 0; right: 0; top: 200px; display: flex; justify-content: center; align-items: center; gap: 22px;
  font-family: 'OrbCaps'; font-size: 34px; letter-spacing: .55em; color: #1C1917; z-index: 5; }
.brand img { height: 58px; filter: brightness(0); opacity: .9; }
.hero { top: 360px; font-size: 184px; }
.laurels { position: absolute; left: 0; right: 0; top: 990px; display: flex; justify-content: center; gap: 30px; z-index: 5; }
.laurel { position: relative; width: 540px; height: 460px; display: flex; flex-direction: column; align-items: center; justify-content: center; }
.laurel svg { position: absolute; inset: 0; }
.laurel .big { font-family: 'OrbSerif'; font-weight: 300; font-size: 190px; line-height: .9; color: #1C1917; }
.laurel .cap { font-family: 'OrbSans'; font-weight: 600; font-size: 23px; letter-spacing: .22em; text-transform: uppercase; color: #6E5A2C; margin-top: 44px; margin-bottom: 80px; text-align: center; line-height: 1.35; }
.plaque { position: absolute; left: 150px; right: 150px; top: 1560px; z-index: 5; text-align: center; font-family: 'OrbSans'; font-weight: 600;
  font-size: 29px; letter-spacing: .3em; text-transform: uppercase; color: #1C1917; opacity: .8; padding: 34px 0;
  border-top: 1.5px solid rgba(28,25,23,.18); border-bottom: 1.5px solid rgba(28,25,23,.18); }
@font-face { font-family: 'OrbSerif'; src: url(assets/cormorantgaramond_italic.ttf); font-style: italic; font-weight: 300 700; }
.t { position: absolute; z-index: 5; font-family: 'OrbSerif'; font-weight: 300; line-height: .95; letter-spacing: -.015em; color: #1C1917; white-space: nowrap; }
.t.it { font-style: italic; color: #9A7B38; }
.art { position: absolute; z-index: 2; mix-blend-mode: multiply; filter: brightness(0) invert(.22) sepia(.9) saturate(1.4) hue-rotate(-8deg); }
.colophon { position: absolute; left: 150px; right: 150px; top: 1990px; z-index: 5; text-align: center; padding: 40px 0;
  border-top: 1.5px solid rgba(28,25,23,.2); border-bottom: 1.5px solid rgba(28,25,23,.2); }
.colophon .cap { font-family: 'OrbSans'; font-weight: 600; font-size: 24px; letter-spacing: .32em; text-transform: uppercase; color: #6E5A2C; }
.colophon p { font-family: 'OrbSerif'; font-style: italic; font-weight: 300; font-size: 60px; line-height: 1.22; color: #1C1917; }
.colophon p:first-of-type { margin-top: 22px; }
.colophon p:last-of-type { margin-bottom: 26px; }
.working { position: absolute; left: 80px; top: 640px; z-index: 1; font-family: 'OrbSerif'; font-weight: 300; font-size: 150px; line-height: 1.12; color: #9A7B38; opacity: .08; white-space: nowrap; }
.velvet { position: absolute; inset: 0; z-index: 2; background: radial-gradient(90% 60% at 40% 30%, #241d2b 0%, #120f17 55%, #08070b 100%); }
.glow { position: absolute; z-index: 3; mix-blend-mode: screen; opacity: .28; filter: sepia(1) saturate(1.6) brightness(.85); }
.whispers { position: absolute; left: 90px; right: 60px; top: 560px; z-index: 5; font-family: 'OrbSerif'; font-style: italic; font-weight: 300;
  font-size: 60px; line-height: 1.2; color: #F3EBDD; }
.whispers p { margin-bottom: 26px; }
.whispers span { color: #DDBF83; margin-right: 22px; font-style: normal; }
.wheel { position: absolute; z-index: 2; }
.plate { position: absolute; z-index: 1; opacity: .09; mix-blend-mode: multiply; }
"""


def phone(shot: str, x: int, y: int, w: int = 960) -> str:
    return (f'<div class="phone" style="left:{x}px; top:{y}px; width:{w}px;"><div class="bezel"><div class="screen">'
            f'<img src="shots/{shot}.png"><i class="island"></i></div></div></div>')


def lift(shot: str, crop: tuple[float, float, float, float], x: int, y: int, w: int) -> str:
    """One real piece of a screen, cut out at (x0, y0, width, height) as fractions and shown larger."""
    x0, y0, cw, ch = crop
    h = round(w * (ch * SHOT_H) / (cw * SHOT_W))
    pos_x = 0 if cw >= 1 else x0 / (1 - cw) * 100
    pos_y = y0 / (1 - ch) * 100
    return (f'<div class="lift" style="left:{x}px; top:{y}px; width:{w}px; height:{h}px; '
            f'background-image:url(shots/{shot}.png); background-size:{100 / cw:.3f}% auto; '
            f'background-position:{pos_x:.3f}% {pos_y:.3f}%;"></div>')


def laurel_svg() -> str:
    """Two branches climbing from the base to the top, leaves alternating out and in along each stem."""
    import math
    cx, cy, rad = 235, 205, 175
    leaves, stems = [], []
    for side in (-1, 1):
        start, end = (244, 108) if side < 0 else (-64, 72)
        for i in range(10):
            a = math.radians(start + (end - start) * i / 9)
            out = 1 if i % 2 else -1
            r = rad + out * 15
            x, y = cx + math.cos(a) * r, cy - math.sin(a) * r
            # Direction of travel up the stem, as a clockwise angle from straight up.
            step = math.radians(start + (end - start) * (i + 1) / 9)
            vx, vy = math.cos(step) - math.cos(a), -(math.sin(step) - math.sin(a))
            rot = math.degrees(math.atan2(vx, -vy)) + side * out * -28
            size = 1 - i * .035
            leaves.append(f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{11 * size:.1f}" ry="{30 * size:.1f}" '
                          f'transform="rotate({rot:.1f} {x:.1f} {y:.1f})"/>')
        a0, a1 = math.radians(start), math.radians(end)
        x0, y0 = cx + math.cos(a0) * rad, cy - math.sin(a0) * rad
        x1, y1 = cx + math.cos(a1) * rad, cy - math.sin(a1) * rad
        stems.append(f'<path d="M {x0:.1f} {y0:.1f} A {rad} {rad} 0 0 {1 if side < 0 else 0} {x1:.1f} {y1:.1f}" />')
    return (f'<svg viewBox="0 0 470 400"><g fill="#9A7B38" opacity=".92">{"".join(leaves)}</g>'
            f'<g fill="none" stroke="#9A7B38" stroke-width="3" opacity=".9">{"".join(stems)}</g></svg>')


def wheel(cx: int, cy: int, r: int) -> str:
    """A natal wheel in thin gold: degree ticks, the zodiac ring, twelve houses and a few aspect lines."""
    import math
    parts = [f'<circle r="{r}"/>', f'<circle r="{r * .86:.0f}"/>', f'<circle r="{r * .62:.0f}"/>', f'<circle r="{r * .2:.0f}"/>']
    for d in range(0, 360, 2):
        a = math.radians(d)
        inner = r * (.955 if d % 10 else .93)
        parts.append(f'<line x1="{math.cos(a) * inner:.1f}" y1="{math.sin(a) * inner:.1f}" x2="{math.cos(a) * r:.1f}" y2="{math.sin(a) * r:.1f}"/>')
    for k in range(12):
        a = math.radians(k * 30 + 13.9)
        parts.append(f'<line x1="{math.cos(a) * r * .2:.1f}" y1="{math.sin(a) * r * .2:.1f}" x2="{math.cos(a) * r * .86:.1f}" y2="{math.sin(a) * r * .86:.1f}" opacity=".55"/>')
    planets = [23.4, 41.2, 71.9, 118.0, 166.5, 205.3, 251.9, 300.2, 333.6]
    pts = []
    for p in planets:
        a = math.radians(p)
        x, y = math.cos(a) * r * .74, math.sin(a) * r * .74
        pts.append((x, y))
        parts.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="9" fill="#9A7B38" stroke="none"/>')
    for i, j in [(0, 4), (1, 6), (2, 7), (3, 8), (0, 6)]:
        (x1, y1), (x2, y2) = pts[i], pts[j]
        parts.append(f'<line x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}" opacity=".4"/>')
    s = 2 * r + 20
    return (f'<svg class="wheel" style="left:{cx - s // 2}px; top:{cy - s // 2}px;" width="{s}" height="{s}" viewBox="{-s / 2} {-s / 2} {s} {s}">'
            f'<g fill="none" stroke="#9A7B38" stroke-width="2.4" opacity=".55">{"".join(parts)}</g></svg>')


def plates() -> str:
    """Faint Hevelius plates on the seams that no frame uses for its own art."""
    seams = [("hounds", 5, 1500), ("orion", 8, 900)]
    return "".join(f'<img class="plate" src="assets/engraving_{name}_ink.webp" style="left:{seam * W - 700}px; top:{top}px; width:1400px;">'
                   for name, seam, top in seams)


def frame(i: int, inner: str) -> str:
    return f'<div class="frame" style="left:{i * W}px">{inner}</div>'


def t(text: str, style: str, cls: str = "t") -> str:
    """One piece of set type, placed by hand."""
    return f'<div class="{cls}" style="{style}">{text}</div>'


def art(name: str, style: str) -> str:
    """A Hevelius engraving used as collage, not wallpaper."""
    return f'<img class="art" src="assets/engraving_{name}.webp" style="{style}">'


def rings(cx: int, cy: int) -> str:
    """Sound rings for the wellness frame: thin, widening, fading."""
    circles = "".join(f'<circle cx="{cx}" cy="{cy}" r="{r}" opacity="{.5 - k * .045:.3f}"/>' for k, r in enumerate(range(260, 1400, 110)))
    return f'<svg style="position:absolute; left:0; top:0; z-index:1" width="1290" height="2796"><g fill="none" stroke="#9A7B38" stroke-width="2">{circles}</g></svg>'


def strip() -> str:
    f = []
    # 1. Frontispiece: Hevelius's plate, the title, the offer, and what the sky is worked out from.
    f.append(frame(0,
        art("pegasus", "left:-60px; top:250px; width:1410px; opacity:.5; -webkit-mask-image:linear-gradient(#000 40%, transparent 80%);")
        + '<div class="brand" style="top:150px">'
          '<img src="assets/logo.png"><span>ORBITARA</span></div>'
        + t("Astrology", "left:0; right:0; top:930px; text-align:center; font-size:210px;")
        + t("that works.", "left:0; right:0; top:1120px; text-align:center; font-size:210px;", "t it")
        + f'<div class="laurels" style="top:1420px">'
          f'<div class="laurel">{laurel_svg()}<div class="big">5</div><div class="cap">free<br>questions</div></div>'
          f'<div class="laurel">{laurel_svg()}<div class="big">3</div><div class="cap">day free<br>trial</div></div></div>'
        + '<div class="colophon"><div class="cap">Calculated with</div>'
          '<p>NASA / JPL planetary ephemeris</p><p>The Yale Bright Star Catalogue</p>'
          '<p>Hevelius’s star atlas, 1690</p><div class="cap">Western &amp; Vedic</div></div>'))
    # 2. Ask: one huge italic verb, the rest of the line tucked beside it; the question lifted out.
    f.append(frame(1,
        t("Ask", "left:60px; top:70px; font-size:440px;", "t it")
        + t("your chart<br>anything.", "left:640px; top:250px; font-size:118px; line-height:1.02;")
        + phone("ask_ex", 300, 790, 930)
        + lift("ask_ex", (.03, .238, .94, .158), 50, 1360, 1000)))
    # 3. Closeness: the one dark page in the set, the questions people only whisper. Kept emotional,
    # never sexual, so the listing stays right for a 13+ / Teen rating on both stores.
    rng = random.Random(7)
    stars = "".join(f'<circle cx="{rng.uniform(0, 1290):.0f}" cy="{rng.uniform(0, 2796):.0f}" r="{rng.choice((1, 1, 1.4, 2.2))}" '
                    f'opacity="{rng.uniform(.25, .8):.2f}"/>' for _ in range(170))
    whispers = ["Am I attractive to them?", "Does my hug feel safe?", "Why does closeness make me nervous?",
                "Do they think about me the way I think about them?", "Why do people pull away when I get close?"]
    lines = "".join(f'<p style="opacity:{1 - k * .13:.2f}"><span>—</span>{q}</p>' for k, q in enumerate(whispers))
    f.append(frame(2,
        '<div class="velvet"></div>'
        + f'<svg style="position:absolute; left:0; top:0; z-index:2" width="1290" height="2796"><g fill="#F3EBDD">{stars}</g></svg>'
        + '<img class="glow" src="assets/engraving_cygnus.webp" style="left:380px; top:1020px; width:1100px;">'
        + t("The questions", "left:90px; top:150px; font-size:146px; color:#F3EBDD;")
        + t("you never ask out loud.", "left:90px; top:300px; font-size:118px; color:#DDBF83;", "t it")
        + f'<div class="whispers">{lines}</div>'
        + phone("ask_attractive", 330, 1260, 900)))
    # 3. Big Three: the phone hangs from the top, the line sits underneath like a caption plate.
    f.append(frame(3,
        art("draco", "left:-300px; top:1150px; width:1100px; opacity:.4;")
        + phone("bigthree_reveal", 190, 70, 910)
        + t("Why you are", "left:0; right:0; top:2230px; text-align:center; font-size:150px;")
        + t("the way you are.", "left:0; right:0; top:2390px; text-align:center; font-size:150px;", "t it")))
    # 4. Compatibility: two plates facing each other, an ampersand between them.
    f.append(frame(4,
        t("Are you", "left:0; right:0; top:150px; text-align:center; font-size:120px;")
        + t("meant to last?", "left:0; right:0; top:280px; text-align:center; font-size:178px;", "t it")
        + art("leo", "left:-330px; top:1500px; width:900px; opacity:.4;")
        + art("scorpio", "right:-330px; top:1250px; width:900px; opacity:.4; transform:scaleX(-1);")
        + phone("compat", 190, 720, 910)
        + lift("compat", (.045, .662, .91, .108), 230, 2030, 1010)))
    # 5. Today: set left, the phone pushed right, a giant faint word behind.
    f.append(frame(5,
        art("aries", "left:-330px; top:1350px; width:900px; opacity:.45;")
        + t("Your day,", "left:90px; top:200px; font-size:150px;")
        + t("read for you.", "left:90px; top:360px; font-size:150px;", "t it")
        + phone("home_dark", 330, 720, 930)))
    # 6-7. One sentence across the seam: Western on one side, Vedic on the other, the ampersand between.
    f.append(frame(6,
        t("Western", "left:70px; top:120px; font-size:300px;", "t it")
        + t("the tropical wheel", "left:90px; top:450px; font-size:78px; opacity:.75;")
        + phone("chart", 300, 760, 890)))
    f.append(frame(7,
        t("Vedic", "right:80px; top:120px; font-size:300px; text-align:right;", "t it")
        + t("the sidereal kundali", "right:90px; top:450px; font-size:78px; opacity:.75; text-align:right;")
        + phone("kundali_light", 100, 760, 890)))
    # 9. Wellness: rings of sound behind the phone, the frequency as the display figure.
    f.append(frame(8,
        rings(645, 1700)
        + t("432 Hz", "left:0; right:0; top:520px; text-align:center; font-size:230px; opacity:.2;", "t it")
        + t("Tones for sleep,", "left:0; right:0; top:240px; text-align:center; font-size:130px;")
        + t("focus and calm.", "left:0; right:0; top:380px; text-align:center; font-size:130px;", "t it")
        + phone("sound", 165, 760, 960)))
    # 10. Everything else, set as a list down the left with the phones fanned right.
    f.append(frame(9,
        t("Tarot.", "left:80px; top:150px; font-size:150px;")
        + t("Palm.", "left:80px; top:300px; font-size:150px;")
        + t("Numerology.", "left:80px; top:450px; font-size:150px;", "t it")
        + phone("numerology_light", 20, 1080, 700) + phone("explore", 570, 1080, 700)
        + '<div style="position:absolute; inset:0; z-index:5">' + phone("tarot_daily", 225, 800, 840) + '</div>'))
    return "".join(f)


SKY = """
<script>
(function(){ const c=document.getElementById('stars'); c.width=12900; c.height=2796; const x=c.getContext('2d');
 let s=20261118; const r=()=>{s=(s*16807)%2147483647; return (s-1)/2147483646;};
 for(let i=0;i<700;i++){ const px=r()*12900, py=r()*2796, big=r()>.94, rad=big? r()*2.4+1.4 : r()*1.3+.3, a=r()*.65+.18;
   x.beginPath(); x.arc(px,py,rad,0,6.283); x.fillStyle=`rgba(110,90,44,${a*.35})`; x.fill();
   if(big&&rad>3){ x.strokeStyle=`rgba(110,90,44,${a*.15})`; x.lineWidth=1; x.beginPath(); x.moveTo(px-rad*5,py); x.lineTo(px+rad*5,py); x.moveTo(px,py-rad*5); x.lineTo(px,py+rad*5); x.stroke(); } }
 const f=+(new URLSearchParams(location.search).get('f')||0); document.getElementById('strip').style.left=(-f*1290)+'px';
})();
</script>
"""


def orbit() -> str:
    """One gold orbit running the whole row, so the seams between frames line up."""
    pts = []
    import math
    for k in range(0, 12901, 60):
        pts.append(f"{k},{1560 + math.sin(k / 12900 * math.tau * 2.5 + .6) * 420:.1f}")
    dots = "".join(f'<circle cx="{k}" cy="{1560 + math.sin(k / 12900 * math.tau * 2.5 + .6) * 420:.1f}" r="11"/>'
                   for k in (1290 * 2 - 90, 1290 * 5 - 60, 1290 * 7 + 40, 1290 * 9 - 80))
    return (f'<svg id="orbit" width="12900" height="2796"><polyline points="{" ".join(pts)}" fill="none" stroke="#9A7B38" '
            f'stroke-width="2.4" opacity=".38"/><g fill="#9A7B38" opacity=".85">{dots}</g></svg>')


def main():
    html = (f'<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body>'
            f'<div id="strip"><canvas id="stars"></canvas>{orbit()}{plates()}{strip()}</div>{SKY}</body></html>')
    src = ROOT / ".panorama.html"
    src.write_text(html)
    out = ROOT / "out/panorama"
    out.mkdir(parents=True, exist_ok=True)
    for i, name in enumerate(FRAMES):
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                        f"--window-size={W},{H}", "--virtual-time-budget=4000", "--allow-file-access-from-files",
                        f"--screenshot={out / f'{i + 1:02d}_{name}.png'}", src.as_uri() + f"?f={i}"], check=True, capture_output=True)
        print(name)
    src.unlink()


if __name__ == "__main__":
    main()
