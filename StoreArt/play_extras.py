#!/usr/bin/env python3
"""Google Play's two other required graphics.

  out/playstore/feature_graphic.png   1024 x 500, no transparency (shown above the listing)
  out/playstore/icon_512.png          512 x 512 (the listing icon, from the app's own icon)

Usage: python3 StoreArt/play_extras.py
"""
import subprocess

import build

ROOT = build.ROOT
W, H = 1024, 500


def main():
    # vw/vh in the store CSS follow the page, so phones are placed in pixels here.
    body = (
        build.engraving("cassiopeia", "width:760px; right:-150px; top:-180px; opacity:.09;", "day")
        + '<div style="position:absolute; z-index:5; left:64px; top:50%; transform:translateY(-50%); width:470px;">'
          '<div style="display:flex; align-items:center; gap:14px; font-family:Caps; font-size:15px; letter-spacing:.5em; color:#8a6a2e">'
          '<img src="assets/logo.png" style="height:22px; filter:invert(1) sepia(1) saturate(2) hue-rotate(5deg) brightness(.55)">ORBITARA</div>'
          '<div style="font-family:Serif; font-size:58px; line-height:1.0; margin-top:26px; letter-spacing:-.01em">Astrology that<br>'
          '<em style="color:#8a6a2e">shows its work.</em></div>'
          '<div style="font-family:Sans; font-size:16px; line-height:1.5; color:#5c4f40; margin-top:20px; max-width:400px">'
          'Western and Vedic charts, worked out from the minute you were born.</div></div>'
        + build.device("film_resolve_light", "width:230px; left:600px; top:70px; transform:rotate(-6deg);")
        + build.device("home_light", "width:230px; left:770px; top:40px; transform:rotate(5deg); z-index:5;")
    )
    html = build.page(body, "day", 5, stars=120).replace('<div class="mark">', '<div class="mark" style="display:none">')
    out = ROOT / "out/playstore/feature_graphic.png"
    build.render("feature_graphic", html, (W, H), out)
    subprocess.run(["magick", str(out), "-alpha", "off", str(out)], check=True)
    icon = ROOT.parent / "Orbitara/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    subprocess.run(["magick", str(icon), "-resize", "512x512", "-alpha", "off", str(ROOT / "out/playstore/icon_512.png")], check=True)
    print(out)


if __name__ == "__main__":
    main()
