#!/usr/bin/env python3
"""Composite the 1.12.1 App Store screenshot set (v5) in every app language.

    python3 marketing/build_screenshots_v5.py --captures DIR [--lang xx] [--hero PHOTO]

v5 carries on the look of the live set (screenshots/store_1..4): white
ground, terracotta and sage fields that run on from one frame into the
next, dark serif headlines, and real phones turned in space with one part
of the screen lifted off it. The six frames are drawn as one panorama and
cut apart, so a field that leaves one frame enters the next exactly.

Captures, captions, the checks and the scan frame's camera feed are the
same as v4's (build_screenshots_v4.py): the screen is always a real
capture, and a lifted card is a crop of that same capture at the spot it
was cut from. Output: marketing/screenshots/v5/<lang>/<lang>_69_<frame>.png.
"""
from __future__ import annotations

import argparse, html, json, sys
from pathlib import Path

from PIL import Image

import build_screenshots_v4 as v4

ROOT = v4.ROOT
OUT = ROOT / "marketing/screenshots/v5"
W, H = v4.W, v4.H

INK, PAPER, CLAY, SAGE = "#1C1A17", "#FFFFFF", "#DB6B45", "#708E6C"

# Fields, in panorama pixels (six frames of 1320 side by side).
FIELDS = [
    (SAGE, [(0, 1560), (1180, 2868), (0, 2868)]),
    (CLAY, [(2380, 0), (5280, 0), (5280, 1650), (4700, 2868), (3700, 2868)]),
    (SAGE, [(6120, 2868), (7920, 1000), (7920, 2868)]),
]
# Frames whose headline sits on a field rather than on white.
ON_FIELD = {"03_thrift-flip", "04_my-finds"}

# Each phone: its centre in the frame, its turn in space, and the part of
# the screen lifted towards the viewer (fractions of the capture) or None.
PHONES = {
    "01_result": dict(x=660, y=1820, t="rotateX(6deg) rotateY(-20deg) rotateZ(3deg)",
                      lift=(0.03, 0.415, 0.97, 0.575)),
    "02_scan": dict(x=640, y=1820, t="rotateX(24deg) rotateY(16deg) rotateZ(-20deg)", lift=None),
    "03_thrift-flip": dict(x=700, y=1860, t="rotateX(26deg) rotateY(-16deg) rotateZ(22deg)",
                           lift=(0.03, 0.725, 0.97, 0.865)),
    "04_my-finds": dict(x=640, y=1820, t="rotateX(10deg) rotateY(22deg) rotateZ(-10deg)",
                        lift=(0.03, 0.18, 0.97, 0.335)),
    "05_my-flips": dict(x=680, y=1820, t="rotateX(8deg) rotateY(-22deg) rotateZ(8deg)",
                        lift=(0.03, 0.195, 0.97, 0.32)),
    "06_plans": dict(x=660, y=1820, t="rotateX(6deg) rotateY(18deg) rotateZ(-4deg)",
                     lift=(0.03, 0.285, 0.97, 0.36)),
}

SCREEN_W = 980
SCREEN_H = round(SCREEN_W * H / W)
BEZEL = 26
EDGE = 14  # layers behind the front face that give the rail its depth


def phone(frame: str, cap: Image.Image) -> str:
    p = PHONES[frame]
    shot = cap.resize((SCREEN_W, SCREEN_H), Image.LANCZOS)
    lift = ""
    if p["lift"]:
        fx0, fy0, fx1, fy1 = p["lift"]
        box = (round(fx0 * W), round(fy0 * H), round(fx1 * W), round(fy1 * H))
        crop = cap.crop(box)
        k = SCREEN_W / W
        lift = (f'<img class="lift" src="{v4.data_uri(crop)}" style="left:{box[0]*k:.1f}px;'
                f'top:{box[1]*k:.1f}px;width:{(box[2]-box[0])*k:.1f}px">')
    ow, oh = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
    edges = "".join(f'<i class="edge" style="transform:translateZ(-{(i+1)*2.4:.1f}px)"></i>' for i in range(EDGE))
    return f"""<div class="shadow" style="left:{p['x']-ow/2+40}px;top:{p['y']-oh/2+120}px;width:{ow}px;height:{oh}px;transform:{p['t']}"></div>
<div class="stage" style="left:{p['x']-ow/2}px;top:{p['y']-oh/2}px;width:{ow}px;height:{oh}px">
<div class="ph" style="transform:{p['t']}">{edges}<div class="face"><div class="scr">
<img src="{v4.data_uri(shot)}"><b class="island"></b>{lift}</div></div></div></div>"""


def panorama(lang: str, frames: list[str], caps: dict[str, Image.Image], text: dict) -> str:
    fields = "".join(f'<polygon fill="{c}" points="{" ".join(f"{x},{y}" for x, y in pts)}"/>'
                     for c, pts in FIELDS)
    body = []
    for i, f in enumerate(frames):
        head, sub = text[f]
        cls = "cap on" if f in ON_FIELD else "cap"
        body.append(f'<section style="left:{i*W}px"><div class="{cls}"><h1>{html.escape(head.replace("*", ""))}</h1>'
                    f'<p>{html.escape(sub)}</p></div>{phone(f, caps[f])}</section>')
    ow, oh = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
    return f"""<!doctype html><html lang="{lang}"><head><meta charset="utf-8"><style>
@font-face{{font-family:Fraunces;src:url({v4.font_uri("Fraunces-Variable.ttf")})}}
@font-face{{font-family:'DM Sans';src:url({v4.font_uri("DMSans-Variable.ttf")})}}
*{{margin:0;padding:0;box-sizing:border-box}}
html,body{{width:{W}px;height:{H}px;overflow:hidden;background:{PAPER}}}
#pano{{position:absolute;left:0;top:0;width:{W*len(frames)}px;height:{H}px}}
svg.f{{position:absolute;left:0;top:0}}
section{{position:absolute;top:0;width:{W}px;height:{H}px}}
.cap{{position:absolute;left:80px;right:80px;top:150px;text-align:center;color:{INK};z-index:5}}
.cap.on{{color:#fff}}
h1{{font-family:Fraunces,'PingFang SC','Hiragino Mincho ProN',serif;font-weight:700;font-variation-settings:'opsz' 144;
 font-size:104px;line-height:1.06;letter-spacing:-1.5px}}
p{{margin:28px auto 0;max-width:1060px;font-family:'DM Sans','PingFang SC','Hiragino Sans',sans-serif;font-size:52px;line-height:1.25;font-weight:450}}
.stage{{position:absolute;perspective:3600px}}
.ph{{position:absolute;inset:0;transform-style:preserve-3d}}
.edge,.face{{position:absolute;inset:0;border-radius:150px}}
.edge{{background:linear-gradient(135deg,#2b3531,#141a18 50%,#2b3531)}}
.face{{padding:{BEZEL}px;background:linear-gradient(135deg,#4a5853,#1d2421 30%,#151a18 70%,#3d4945);
 box-shadow:inset 0 0 0 3px rgba(255,255,255,.12),inset 0 0 0 10px #0a0c0b}}
.scr{{position:relative;width:{SCREEN_W}px;height:{SCREEN_H}px;border-radius:124px;overflow:visible;transform-style:preserve-3d}}
.scr>img:first-child{{display:block;width:100%;height:100%;border-radius:124px}}
.island{{position:absolute;left:50%;top:30px;width:236px;height:68px;margin-left:-118px;border-radius:34px;background:#000}}
.lift{{position:absolute;border-radius:36px;transform:translateZ(150px) scale(1.04);
 box-shadow:0 40px 90px rgba(28,26,23,.35),0 0 0 2px rgba(255,255,255,.9)}}
.shadow{{position:absolute;border-radius:150px;background:rgba(28,26,23,.45);filter:blur(60px)}}
</style></head><body><div id="pano">
<svg class="f" width="{W*len(frames)}" height="{H}">{fields}</svg>
{''.join(body)}
</div></body></html>"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--captures", required=True, type=Path)
    ap.add_argument("--lang", action="append")
    ap.add_argument("--hero", type=Path, help="photo shown as the camera feed in 02_scan")
    ap.add_argument("--hero-focus", help="x,y,zoom: the hero photo's point to centre in the viewfinder")
    ap.add_argument("--chromium", help="path to a Chromium binary, if Playwright's own is not installed")
    a = ap.parse_args()

    spec = json.loads(v4.CAPTIONS.read_text())
    frames = spec["frames"]
    langs = a.lang or [k for k in spec if not k.startswith("_") and k != "frames"]
    errs = []
    for lang in langs:
        for f in frames:
            head, sub = spec[lang][f]
            errs += v4.check_caption(lang, f, head, sub)
            if not (a.captures / f"{lang}_{f}.png").exists():
                errs.append(f"{lang} {f}: missing capture")
    if errs:
        print("\n".join(errs), file=sys.stderr)
        return 1
    hero = Image.open(a.hero) if a.hero else None
    if a.hero_focus:
        v4.HERO_FOCUS = tuple(float(v) for v in a.hero_focus.split(","))

    from playwright.sync_api import sync_playwright
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=a.chromium, args=["--force-color-profile=srgb"])
        # One frame's width at a time: a 7920px-wide 3D page renders blank
        # tiles in headless Chromium.
        pg = browser.new_page(viewport={"width": W, "height": H}, device_scale_factor=1)
        for lang in langs:
            caps = {f: v4.prepare_capture(a.captures / f"{lang}_{f}.png", f, hero) for f in frames}
            pg.set_content(panorama(lang, frames, caps, spec[lang]))
            pg.wait_for_timeout(300)
            low = pg.evaluate("Math.max(...[...document.querySelectorAll('.cap')].map(e => e.getBoundingClientRect().bottom))")
            if low > 620:
                print(f"{lang}: a caption runs to {low:.0f}px, into the phones", file=sys.stderr)
                return 1
            for i, f in enumerate(frames):
                pg.evaluate(f"document.getElementById('pano').style.left = '{-i * W}px'")
                pg.wait_for_timeout(200)
                out = OUT / lang / f"{lang}_69_{f}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                pg.screenshot(path=str(out))
                print(out.relative_to(ROOT))
        browser.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
