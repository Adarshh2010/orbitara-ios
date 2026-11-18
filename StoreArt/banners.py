#!/usr/bin/env python3
"""Orbitara's App Store header and search-results assets, in the same paper, ink and Hevelius plates
as the screenshot panorama.

  header          3840 x 1646  the wide banner at the top of the product page; the title sits in the
                               middle third so it survives every crop the store makes
  search_results  1920 x 1280  shown in search instead of the first screenshots

Usage: python3 StoreArt/banners.py   Output: StoreArt/out/banners/<name>.png
"""
import pathlib
import subprocess

from panorama import CHROME, CSS, ROOT, art, laurel_svg, phone, t

PAPER = """
html, body { overflow: hidden; background:
  radial-gradient(60% 80% at 50% 45%, #FBF8F2 0%, #F8F5EE 55%, #EFE8DA 100%); }
.orbit { position: absolute; left: 0; top: 0; z-index: 1; }
"""


def orbit(w: int, h: int, cy: float, ry: float) -> str:
    return (f'<svg class="orbit" width="{w}" height="{h}"><ellipse cx="{w / 2}" cy="{cy}" rx="{w * .62}" ry="{ry}" '
            f'fill="none" stroke="#9A7B38" stroke-width="3" opacity=".35"/></svg>')


def header() -> str:
    w, h = 3840, 1646
    return (orbit(w, h, 1180, 520)
            + art("pegasus", "left:-120px; top:120px; width:1300px; opacity:.5;")
            + art("leo", "right:-160px; top:300px; width:1350px; opacity:.45; transform:scaleX(-1);")
            + '<div class="brand" style="top:300px"><img src="assets/logo.png"><span>ORBITARA</span></div>'
            + t("Astrology", "left:0; right:0; top:470px; text-align:center; font-size:300px;")
            + t("that works.", "left:0; right:0; top:760px; text-align:center; font-size:300px;", "t it")
            + t("Western &amp; Vedic, worked out from real astronomy",
                "left:0; right:0; top:1150px; text-align:center; font-size:86px; opacity:.75;", "t it"))


def small(shot: str, x: int, y: int, k: float, z: int) -> str:
    """A full-size phone scaled down whole, so its corners and island keep their proportions."""
    return (f'<div style="position:absolute; left:{x}px; top:{y}px; width:960px; height:2100px; z-index:{z}; '
            f'transform:scale({k}); transform-origin:left top;">' + phone(shot, 0, 0, 960) + '</div>')


def search_results() -> str:
    return (orbit(1920, 1280, 1050, 330)
            + '<div class="brand" style="left:120px; right:auto; top:150px; justify-content:flex-start">'
              '<img src="assets/logo.png"><span>ORBITARA</span></div>'
            # The store prints "Astrology That Works" beside this image, so it says something new.
            + t("Western &amp; Vedic.", "left:120px; top:300px; font-size:124px;")
            + t("Everything", "left:120px; top:430px; font-size:150px;", "t it")
            + t("you need.", "left:120px; top:570px; font-size:150px;", "t it")
            + f'<div class="laurels" style="left:93px; right:auto; top:780px; transform:scale(.72); transform-origin:left top;">'
              f'<div class="laurel">{laurel_svg()}<div class="big">5</div><div class="cap">free<br>questions</div></div>'
              f'<div class="laurel">{laurel_svg()}<div class="big">3</div><div class="cap">day free<br>trial</div></div></div>'
            + small("home_today", 1060, 300, .56, 4)
            + small("ask_ex", 1380, 120, .6, 5))


# Search results is laid out at 1920 x 1280 and rendered at 2x, the store's 3840 x 2560 size, so type and
# the phone screens stay sharp.
ASSETS = {"header": ((3840, 1646), 1, header), "search_results": ((1920, 1280), 2, search_results)}


def main():
    out = ROOT / "out/banners"
    out.mkdir(parents=True, exist_ok=True)
    for name, ((w, h), scale, build) in ASSETS.items():
        css = CSS.replace("width: 1290px; height: 2796px;", f"width: {w}px; height: {h}px;") + PAPER
        src = ROOT / f".{name}.html"
        src.write_text(f'<!doctype html><html><head><meta charset="utf-8"><style>{css}</style></head><body>{build()}</body></html>')
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--force-device-scale-factor={scale}",
                        f"--window-size={w},{h}", "--virtual-time-budget=4000", "--allow-file-access-from-files",
                        f"--screenshot={out / f'{name}.png'}", src.as_uri()], check=True, capture_output=True)
        src.unlink()
        print(name)


if __name__ == "__main__":
    main()
