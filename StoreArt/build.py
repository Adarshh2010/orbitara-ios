#!/usr/bin/env python3
"""Orbitara store screenshots: ten editorial frames around real app captures.

Renders every frame twice with headless Chrome:
  out/appstore/   1290 x 2796 (App Store 6.9")       the ten App Store frames
  out/playstore/  1080 x 1920 (Google Play, 9:16)    the eight Play frames

Usage: python3 StoreArt/build.py   (screens are read from StoreArt/shots/<name>.png)
"""
import html
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

GRAIN = ("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'>"
         "<filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/>"
         "<feColorMatrix values='0 0 0 0 .5 0 0 0 0 .5 0 0 0 0 .5 0 0 0 .55 0'/></filter>"
         "<rect width='100%' height='100%' filter='url(%23n)'/></svg>")

CSS = """
@font-face { font-family: Serif; src: url(assets/cormorantgaramond_regular.ttf); }
@font-face { font-family: Reading; src: url(assets/newsreader_variable.ttf); }
@font-face { font-family: Sans; src: url(assets/dmsans_regular.ttf); }
@font-face { font-family: Caps; src: url(assets/cinzel_regular.ttf); }
* { margin: 0; padding: 0; box-sizing: border-box; }
html, body { width: 100vw; height: 100vh; overflow: hidden; }
body { position: relative; font-family: Sans; -webkit-font-smoothing: antialiased; }
.night { background: radial-gradient(120% 70% at 50% 18%, #1d1712 0%, #0e0c10 48%, #07070a 100%); color: #EFE6D3; }
.day { background: radial-gradient(120% 70% at 50% 15%, #fbf6ec 0%, #f1e9da 55%, #e6dccb 100%); color: #241c14; }
.grain { position: absolute; inset: 0; background-image: url("GRAIN"); opacity: .09; mix-blend-mode: overlay; pointer-events: none; z-index: 9; }
.day .grain { opacity: .16; mix-blend-mode: multiply; }
.vignette { position: absolute; inset: 0; pointer-events: none; z-index: 8;
  background: radial-gradient(140% 90% at 50% 40%, transparent 55%, rgba(0,0,0,.55) 100%); }
.day .vignette { background: radial-gradient(140% 90% at 50% 40%, transparent 60%, rgba(90,60,30,.18) 100%); }
canvas.stars { position: absolute; inset: 0; z-index: 0; }
.engraving { position: absolute; z-index: 1; opacity: .13; filter: sepia(.2); }
.day .engraving { opacity: .10; }
.top { position: absolute; left: 7.5vw; right: 7.5vw; top: 6.2vh; z-index: 5; }
.eyebrow { font-family: Sans; font-weight: 600; font-size: 2.05vw; letter-spacing: .38em; text-transform: uppercase; color: #C8A96E; display: flex; align-items: center; gap: 2.2vw; }
.day .eyebrow { color: #8a6a2e; }
.eyebrow::before { content: ""; width: 7vw; height: 1px; background: currentColor; opacity: .7; }
h1 { font-family: Serif; font-weight: 400; font-size: 11.6vw; line-height: .98; letter-spacing: -.012em; margin-top: 2.3vh; }
h1 em { font-style: italic; color: #D9BC80; }
.day h1 em { color: #8a6a2e; }
.sub { font-family: Sans; font-size: 3.5vw; line-height: 1.42; margin-top: 1.8vh; opacity: .74; max-width: 82vw; }
.device { position: absolute; z-index: 4; container-type: inline-size; }
.bezel { position: relative; border-radius: 15.6cqw; padding: 2.5cqw; background: linear-gradient(145deg, #4a4740, #151517 38%, #2e2d2a 70%, #0d0d0f);
  box-shadow: 0 0 0 .35cqw #070708 inset, 0 0 0 .6cqw rgba(255,255,255,.07) inset, 0 6cqw 14cqw rgba(0,0,0,.55), 0 1.6cqw 4cqw rgba(0,0,0,.35); }
.day .bezel { box-shadow: 0 0 0 .35cqw #070708 inset, 0 0 0 .6cqw rgba(255,255,255,.1) inset, 0 6cqw 12cqw rgba(60,40,20,.28), 0 1.6cqw 3cqw rgba(60,40,20,.18); }
.bezel::before { content: ""; position: absolute; left: -.7cqw; top: 26cqw; width: .9cqw; height: 7cqw; border-radius: .5cqw 0 0 .5cqw; background: #2b2a27;
  box-shadow: 0 13cqw 0 #2b2a27, 0 26cqw 0 #2b2a27; }
.bezel::after { content: ""; position: absolute; right: -.7cqw; top: 38cqw; width: .9cqw; height: 16cqw; border-radius: 0 .5cqw .5cqw 0; background: #2b2a27; }
.screen { position: relative; border-radius: 13.4cqw; overflow: hidden; background: #000; }
.screen img { display: block; width: 100%; }
.island { position: absolute; left: 50%; top: 2.55cqw; width: 29.6cqw; height: 8.7cqw; transform: translateX(-50%); border-radius: 99px; background: #000; }
.quote { font-family: Serif; font-style: italic; font-size: 9.6vw; line-height: 1.02; letter-spacing: -.01em; }
.card { position: absolute; z-index: 6; border-radius: 3.2vw; padding: 3.6vw 4.2vw; backdrop-filter: blur(14px);
  background: rgba(16,14,18,.78); border: 1px solid rgba(200,169,110,.45); box-shadow: 0 3vh 7vh rgba(0,0,0,.5); }
.day .card { background: rgba(252,248,240,.9); border-color: rgba(138,106,46,.4); box-shadow: 0 3vh 6vh rgba(60,40,20,.22); }
.card .label { font-family: Sans; font-weight: 600; font-size: 1.85vw; letter-spacing: .3em; text-transform: uppercase; color: #C8A96E; }
.day .card .label { color: #8a6a2e; }
.card .answer { font-family: Serif; font-size: 6.4vw; line-height: 1.08; margin-top: 1.1vh; }
.card .receipt { font-family: Sans; font-size: 2.15vw; opacity: .65; margin-top: 1.2vh; letter-spacing: .02em; }
.chip { display: inline-block; font-family: Sans; font-size: 2.3vw; padding: .9vw 2.2vw; border-radius: 99px; border: 1px solid rgba(200,169,110,.5); margin: .6vw .5vw 0 0; color: #EFE6D3; background: rgba(255,255,255,.03); }
.mark { position: absolute; z-index: 6; right: 7.5vw; top: 5.4vh; display: flex; align-items: center; gap: 1.6vw;
  font-family: Caps; font-size: 2.4vw; letter-spacing: .5em; color: #C8A96E; opacity: .85; }
.mark img { height: 2.2vh; }
.day .mark { color: #8a6a2e; }
.day .mark img { filter: invert(1) sepia(1) saturate(2) hue-rotate(5deg) brightness(.55); }
.ephem { font-family: Reading; font-size: 3.3vw; line-height: 1.9; }
.ephem td { padding: 0 2.4vw 0 0; white-space: nowrap; }
.ephem td.g { font-family: Serif; font-size: 4.6vw; color: #D9BC80; width: 6vw; }
.ephem td.n { font-variant-numeric: tabular-nums; text-align: right; color: #EFE6D3; }
.ephem td.s { opacity: .75; }
.rule { height: 1px; background: linear-gradient(90deg, transparent, rgba(200,169,110,.6), transparent); }

.promo { display: inline-block; margin-top: 2.6vh; padding: 1.5vw 3.4vw; border-radius: 99px; background: #EFE6D3; color: #17120d;
  font-family: Sans; font-weight: 600; font-size: 3.3vw; letter-spacing: .005em; }
.day .promo { background: #241c14; color: #fbf6ec; }
.ledger { position: absolute; z-index: 7; left: 6vw; right: 6vw; bottom: 4.6vh; display: grid; grid-template-columns: 1fr 1px 1fr;
  border-radius: 3.2vw; padding: 3.4vw 0; backdrop-filter: blur(14px); background: rgba(16,14,18,.8); border: 1px solid rgba(200,169,110,.45); box-shadow: 0 3vh 7vh rgba(0,0,0,.55); }
.ledger > div { text-align: center; padding: 0 3vw; }
.ledger .divide { background: linear-gradient(transparent, rgba(200,169,110,.55), transparent); padding: 0; }
.ledger .label { font-family: Sans; font-weight: 600; font-size: 1.8vw; letter-spacing: .3em; text-transform: uppercase; color: #C8A96E; }
.ledger .value { font-family: Serif; font-size: 7.4vw; line-height: 1.05; margin-top: .8vh; }
.ledger .value em { font-style: italic; color: #D9BC80; }
.ledger .note { font-family: Sans; font-size: 2.1vw; opacity: .62; margin-top: .6vh; }
.workings { position: absolute; z-index: 5; left: 7.5vw; right: 7.5vw; top: 33.5vh; font-family: Reading; font-size: 2.6vw; letter-spacing: .02em;
  color: #D9BC80; opacity: .85; display: flex; justify-content: space-between; border-top: 1px solid rgba(200,169,110,.3); border-bottom: 1px solid rgba(200,169,110,.3); padding: 1.1vh 0; }
.wave { display: flex; align-items: center; gap: .9vw; height: 9vh; }
.wave span { width: .9vw; border-radius: 1vw; background: linear-gradient(#E8CF95, #9f7f43); }
"""

STARS_JS = """
<script>
(function(){ const c=document.querySelector('canvas.stars'); if(!c) return; const w=innerWidth,h=innerHeight; c.width=w; c.height=h;
 const x=c.getContext('2d'); let s=SEED; const r=()=>{s=(s*16807)%2147483647; return (s-1)/2147483646;};
 const day=document.body.classList.contains('day');
 for(let i=0;i<COUNT;i++){ const px=r()*w, py=r()*h*0.95, rad=r()<.92? r()*1.25+.25 : r()*2.2+1.2, a=r()*.7+.15;
   x.beginPath(); x.arc(px,py,rad,0,6.283); x.fillStyle= day? `rgba(120,90,40,${a*.45})` : `rgba(240,228,200,${a})`; x.fill();
   if(rad>2.2 && !day){ x.strokeStyle=`rgba(240,228,200,${a*.35})`; x.lineWidth=.6; x.beginPath(); x.moveTo(px-rad*4,py); x.lineTo(px+rad*4,py); x.moveTo(px,py-rad*4); x.lineTo(px,py+rad*4); x.stroke(); } }
})();
</script>
"""


def page(body: str, mode: str, seed: int, stars: int = 260) -> str:
    js = STARS_JS.replace("SEED", str(seed)).replace("COUNT", str(stars))
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{CSS.replace('GRAIN', GRAIN)}</style></head>
<body class="{mode}"><canvas class="stars"></canvas>{body}<div class="vignette"></div><div class="grain"></div>
<div class="mark"><img src="assets/logo.png"><span>ORBITARA</span></div>{js}</body></html>"""


def device(shot: str, style: str) -> str:
    return (f'<div class="device" style="{style}"><div class="bezel"><div class="screen">'
            f'<img src="shots/{shot}.png"><i class="island"></i></div></div></div>')


def engraving(name: str, style: str, mode: str) -> str:
    suffix = "" if mode == "night" else "_ink"
    return f'<img class="engraving" src="assets/engraving_{name}{suffix}.webp" style="{style}">'


def top(eyebrow: str, title: str, sub: str = "") -> str:
    s = f'<p class="sub">{sub}</p>' if sub else ""
    return f'<div class="top"><div class="eyebrow">{eyebrow}</div><h1>{title}</h1>{s}</div>'


def hook(question: str, answer: str, receipt: str, shot: str, mode: str, plate: str, seed: int, offer: bool = False) -> str:
    q = html.escape(question)
    body = (engraving(plate, "width:118vw; left:-24vw; top:2vh;", mode)
            + f'<div class="top"><div class="eyebrow">Ask anything</div><p class="quote" style="margin-top:2.4vh">“{q}”</p>'
            # The starting balance as the backend grants it (STARTING_QUESTIONS = 5).
            + ('<div class="promo">Get 5 questions free</div>' if offer else "") + '</div>'
            + device(shot, "width:66vw; left:17vw; top:30vh;")
            + f'<div class="card" style="left:6vw; right:6vw; bottom:9vh;"><div class="label">Your chart says</div>'
              f'<div class="answer">{answer}</div><div class="receipt">{receipt}</div></div>')
    return page(body, mode, seed)


def frames():
    f = {}
    # 0. The opening frame: what Orbitara is, and what it costs to start.
    f["00_intro"] = page(
        engraving("orion", "width:120vw; left:-12vw; top:-3vh;", "night")
        + top("Western · Vedic", "Astrology,<br><em>worked out.</em>",
              "Real astronomy from the minute and place you were born, read the Western way and the Vedic way.")
        # The sample reader's own figures (14 Jan 1999, 6:40 AM, Mumbai), as the app computes them.
        + f'<div class="workings"><span>JD 2451192.549</span><span>Asc Cap {CHIPS["rising"].split()[1]}</span>'
          f'<span>Moon Sag {CHIPS["moon"].split()[1]}</span><span>Sun Cap {CHIPS["sun"].split()[1]}</span></div>'
        + device("chart", "width:54vw; left:-5vw; top:40vh; transform:rotate(-6deg);")
        + device("kundali_light", "width:54vw; right:-5vw; top:46vh; transform:rotate(5deg); z-index:5;")
        + '<div class="ledger"><div><div class="label">Ask your chart</div><div class="value">5 <em>free</em></div>'
          '<div class="note">questions, no card needed</div></div><i class="divide"></i>'
          '<div><div class="label">Try Pro</div><div class="value">3 days <em>free</em></div>'
          '<div class="note">On the yearly plan</div></div></div>',
        "night", 7)
    # 1. Western and Vedic.
    f["01_western_vedic"] = page(
        engraving("cassiopeia", "width:120vw; left:-10vw; top:-4vh;", "night")
        + top("Western · Vedic", "Your sky,<br><em>read two ways.</em>",
              "The tropical wheel and the sidereal kundali, cast from the minute and place you were born.")
        + device("chart", "width:56vw; left:-7vw; top:35vh; transform:rotate(-6deg);")
        + device("kundali_light", "width:56vw; right:-7vw; top:43vh; transform:rotate(5deg); z-index:5;"),
        "night", 11)
    # 2. Shows its work: the Big Three exactly as the app resolves it.
    f["02_shows_its_work"] = page(
        engraving("draco", "width:130vw; left:-30vw; top:30vh;", "night")
        + top("Your Big Three", "Why do people<br>think you’re<br><em>so serious?</em>")
        + device("bigthree_reveal", "width:62vw; left:31vw; top:33vh;")
        + '<div style="position:absolute; z-index:6; left:6vw; top:46vh; width:40vw;">'
          f'<span class="chip">↑ Rising · {CHIPS["rising"]}</span><span class="chip">☽ Moon · {CHIPS["moon"]}</span>'
          f'<span class="chip">☉ Sun · {CHIPS["sun"]}</span></div>',
        "night", 22)
    # 3. The mathematics: the reveal film, as it plays in the app.
    f["03_mathematics"] = page(
        engraving("orion", "width:110vw; right:-35vw; top:6vh;", "night")
        + top("Real astronomy", "Where astrology<br><em>meets mathematics.</em>",
              "Julian day, sidereal time, your horizon. Worked out on screen from the minute you were born.")
        + device("film_turn", "width:55vw; left:-6vw; top:37vh; transform:rotate(-5deg);")
        + device("film_resolve_light", "width:55vw; right:-6vw; top:45vh; transform:rotate(5deg); z-index:5;"),
        "night", 33)
    # 4. Voice.
    bars = "".join(f'<span style="height:{h}%"></span>' for h in [22, 40, 65, 90, 58, 34, 72, 100, 66, 38, 80, 52, 28, 60, 88, 44, 24, 54, 76, 36, 18])
    f["04_voice"] = page(
        engraving("lyra", "width:110vw; left:-20vw; top:44vh;", "night")
        + top("Voice", "Just ask.<br><em>Out loud.</em>", "Speak your question in your own words. Orbitara listens, then reads your chart.")
        + f'<div class="wave" style="position:absolute; z-index:5; left:7.5vw; top:33vh;">{bars}</div>'
        + device("voice", "width:66vw; left:17vw; top:44vh;"),
        "night", 44)
    # 5. Your day.
    f["05_your_day"] = page(
        engraving("aries", "width:120vw; left:-12vw; top:-2vh;", "day")
        + top("Every day", "Your whole day,<br><em>in one tap.</em>", "Mood, what to lean into, what to let go of, your colour and number.")
        + device("home_light", "width:68vw; left:16vw; top:31vh;"),
        "day", 55)
    # 6-8. Hooks.
    f["06_ex"] = hook("Does my ex still think about me?", "Yes. More than they let on.",
                      "Venus in Aquarius, 2nd house · Saturn crossing your 4th", "ask_ex", "night", "scorpio", 66, offer=True)
    f["07_attractive"] = hook("Am I an attractive person?", "Yes, and it isn’t only your looks.",
                              "Capricorn rising · Venus in Aquarius · Sun in your 10th", "ask_attractive", "day", "leo", 77)
    f["08_ten_years"] = hook("Who will I be in 10 years?", "Someone people come to for answers.",
                             "Capricorn Sun and rising · Saturn return, 2028", "ask_future", "night", "phoenix", 88)
    # 9. Compatibility.
    f["09_compatibility"] = page(
        engraving("hounds", "width:120vw; left:-10vw; top:0vh;", "day")
        + top("Compatibility", "Are we<br><em>meant to last?</em>", "Add their birthday once. Every love question reads the two of you together.")
        + device("compat", "width:66vw; left:17vw; top:33vh;"),
        "day", 99)
    # 10. Everything else.
    f["10_everything"] = page(
        engraving("pegasus", "width:120vw; left:-10vw; top:40vh;", "night")
        + top("And so much more", "Tarot. Numerology.<br><em>Palm. Your 2027.</em>",
              "Long reads, sky events, your journal and widgets for your Lock Screen.")
        + device("numerology_light", "width:46vw; left:3vw; top:42vh; transform:rotate(-6deg);")
        + device("explore", "width:46vw; right:3vw; top:42vh; transform:rotate(6deg);")
        + device("tarot_daily", "width:50vw; left:25vw; top:36vh; z-index:5;"),
        "night", 110)
    return f


# The Big Three as the app resolves it for the sample reader (14 Jan 1999, 6:40 AM, Mumbai).
CHIPS = {"rising": "Capricorn 13°55′", "moon": "Sagittarius 11°55′", "sun": "Capricorn 23°24′"}

# The App Store takes ten at most, and only the first three show before a scroll. Lead with the
# question people pay to have answered (it carries the free-questions line), then the Big Three and
# the two of you; the craft frames follow for readers who keep scrolling.
APPSTORE = ["00_intro", "06_ex", "02_shows_its_work", "09_compatibility", "05_your_day",
            "07_attractive", "08_ten_years", "03_mathematics", "04_voice", "10_everything"]
# Play holds eight: voice lives in the YouTube film.
PLAY = ["00_intro", "06_ex", "02_shows_its_work", "09_compatibility", "05_your_day",
        "07_attractive", "03_mathematics", "10_everything"]


def render(name: str, html_text: str, size: tuple[int, int], out: pathlib.Path):
    src = ROOT / f".{name}.html"
    src.write_text(html_text)
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    f"--window-size={size[0]},{size[1]}", "--virtual-time-budget=4000", "--allow-file-access-from-files",
                    f"--screenshot={out}", src.as_uri()], check=True, capture_output=True)
    src.unlink()


def main():
    all_frames = frames()
    for i, name in enumerate(APPSTORE, 1):
        render(name, all_frames[name], (1290, 2796), ROOT / "out/appstore" / f"{i:02d}_{name[3:]}.png")
        print("appstore", name)
    for i, name in enumerate(PLAY, 1):
        render(name, all_frames[name], (1080, 1920), ROOT / "out/playstore" / f"{i:02d}_{name[3:]}.png")
        print("playstore", name)


if __name__ == "__main__":
    main()
