#!/usr/bin/env python3
"""Composite the 1.12.1 App Store screenshot set (v4, "dark glass") in every
app language.

    python3 marketing/build_screenshots_v4.py --captures DIR            # all languages found
    python3 marketing/build_screenshots_v4.py --captures DIR --lang de  # one language
    python3 marketing/build_screenshots_v4.py --captures DIR --check    # validate only
    python3 marketing/build_screenshots_v4.py ... --hero PHOTO          # camera feed for 02_scan

Captures are simulator or device screenshots at 1320x2868 (6.9" iPhone),
named <lang>_<frame>.png, e.g. de_03_thrift-flip.png, with <frame> from
`frames` in screenshots_v4_captions.json. Output goes to
marketing/screenshots/v4/<lang>/<lang>_69_<frame>.png.

As in v3 (build_screenshots.py), the screen is always a real capture: the
frame and the caption are drawn, the app's UI never is. The one exception is
the status bar's battery, which the simulator always draws charging; it is
painted over with a full battery in the bar's own colour. The callout card
is a magnified crop of the same capture, not a redrawn value.

Needs Playwright's Chromium (as marketing/tiktok/ does) and Pillow.
"""
from __future__ import annotations

import argparse, base64, html, io, json, re, sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FONTS = ROOT / "ios/SnapWorth/Fonts"
CAPTIONS = ROOT / "marketing/screenshots_v4_captions.json"
OUT = ROOT / "marketing/screenshots/v4"
W, H = 1320, 2868

# Same list as build_screenshots.py: claims no caption may make.
FORBIDDEN = [
    (r"\bsold listings?\b|\bcomps\b|\bmarket data\b|\brecent sales\b", "no sold-listings or market-data source"),
    (r"\baccurate\b|\bexact(ly)?\b|\bprecise(ly)?\b", "no accuracy has been measured"),
    (r"\bscore\b|\b\d+\s*/\s*100\b", "confidence is a level, never a number"),
    (r"\bguarantee", "the verdict is a guide, not a guarantee"),
    (r"\bfree trial\b|\b\d+[- ]days?\b", "the trial length is an App Store Connect setting"),
]

# Callout: a magnified crop of the capture (fractions of the capture), and
# where the card sits on the canvas. Empty: the phone carries the frame
# alone, which reads cleaner than a crop repeating what is already on it.
CALLOUTS: dict[str, dict | None] = {}

# The scan frame: where the viewfinder's centre is on a capture, and which
# point of the hero photo goes there (fractions of the photo, then zoom).
VIEWFINDER_CENTER = (660, 1104)
HERO_FOCUS = (0.5, 0.5, 1.0)

# The status bar's battery glyph on a 1320-wide capture.
BATTERY_BOX = (1056, 30, 1200, 130)


def data_uri(img: Image.Image, fmt="PNG") -> str:
    buf = io.BytesIO()
    img.save(buf, fmt, quality=92) if fmt == "JPEG" else img.save(buf, fmt, optimize=False)
    return f"data:image/{fmt.lower()};base64," + base64.b64encode(buf.getvalue()).decode()


def font_uri(name: str) -> str:
    return "data:font/ttf;base64," + base64.b64encode((FONTS / name).read_bytes()).decode()


def check_caption(lang: str, frame: str, head: str, sub: str) -> list[str]:
    errs = []
    if head.count("*") != 2:
        errs.append(f"{lang} {frame}: headline needs exactly one *accent*")
    for pat, why in FORBIDDEN:
        for t in (head, sub):
            if re.search(pat, t, re.I):
                errs.append(f"{lang} {frame}: {t!r} — {why}")
    if lang == "en" and len(head.replace("*", "").split()) > 5:
        errs.append(f"en {frame}: headline over five words")
    return errs


def prepare_capture(path: Path, frame: str, hero: Image.Image | None) -> Image.Image:
    im = Image.open(path).convert("RGB")
    if im.size != (W, H):
        raise SystemExit(f"{path.name}: {im.size[0]}x{im.size[1]}, expected {W}x{H} (a 6.9\" iPhone)")
    from PIL import ImageDraw
    scan_feed = frame == "02_scan" and hero is not None
    if scan_feed:
        # Clear the old battery to the feed colour so the photo shows there.
        ImageDraw.Draw(im).rectangle(BATTERY_BOX, fill=(28, 23, 20))
    if scan_feed:
        # The simulator has no camera: its feed is pure black. Put the hero
        # photo where the feed would be, under the unchanged UI.
        feed = hero.convert("RGB")
        fx, fy, zoom = HERO_FOCUS
        scale = max(W / feed.width, H / feed.height) * zoom
        feed = feed.resize((round(feed.width * scale), round(feed.height * scale)), Image.LANCZOS)
        # Put the photo's focus point (fractions of the photo) at the
        # viewfinder's centre, as someone aiming the camera would.
        cx, cy = VIEWFINDER_CENTER
        x0 = min(max(round(fx * feed.width - cx), 0), feed.width - W)
        y0 = min(max(round(fy * feed.height - cy), 0), feed.height - H)
        feed = feed.crop((x0, y0, x0 + W, y0 + H))
        # A camera feed under the app's white controls: darken it the way
        # an aisle under shop lights reads, so the controls stay legible.
        feed = Image.eval(feed, lambda v: round(v * 0.62))
        # The empty feed is the app's espresso placeholder, (28, 23, 20).
        px = im.load()
        mask = Image.new("L", im.size, 0)
        mp = mask.load()
        for y in range(H):
            for x in range(W):
                r, g, b = px[x, y]
                if abs(r - 28) <= 2 and abs(g - 23) <= 2 and abs(b - 20) <= 2:
                    mp[x, y] = 255
        im = Image.composite(feed, im, mask)
    # Paint the charging battery over in the bar's own background colour.
    x0, y0, x1, y1 = BATTERY_BOX
    bg = im.getpixel((x0 - 6, y0 + 4))
    fg = (255, 255, 255) if scan_feed or sum(bg) < 384 else (0, 0, 0)
    d = ImageDraw.Draw(im)
    if not scan_feed:
        d.rectangle(BATTERY_BOX, fill=bg)
    bx, by, bw, bh = x0 + 18, y0 + 25, 74, 36
    d.rounded_rectangle((bx, by, bx + bw, by + bh), radius=11, outline=fg + (0,) if False else fg, width=3)
    d.rounded_rectangle((bx + 6, by + 6, bx + bw - 6, by + bh - 6), radius=6, fill=fg)
    d.rounded_rectangle((bx + bw + 4, by + 12, bx + bw + 9, by + bh - 12), radius=2, fill=fg)
    return im


def page(lang: str, frame: str, head: str, sub: str, cap: Image.Image) -> str:
    accent = re.sub(r"\*(.+?)\*", r'<em>\1</em>', html.escape(head))
    callout = ""
    c = CALLOUTS.get(frame)
    if c:
        fx0, fy0, fx1, fy1 = c["crop"]
        crop = cap.crop((round(fx0 * W), round(fy0 * H), round(fx1 * W), round(fy1 * H)))
        callout = (f'<div class="callout" style="left:{c["left"]}px;top:{c["top"]}px;width:{c["width"]}px;'
                   f'transform:rotate({c["rot"]}deg)"><img src="{data_uri(crop)}"></div>')
    shot = cap.resize((1088, round(1088 * H / W)), Image.LANCZOS)
    rtl = ""
    return f"""<!doctype html><html lang="{lang}"><head><meta charset="utf-8"><style>
@font-face{{font-family:Fraunces;src:url({font_uri("Fraunces-Variable.ttf")})}}
@font-face{{font-family:'DM Sans';src:url({font_uri("DMSans-Variable.ttf")})}}
*{{margin:0;padding:0;box-sizing:border-box}}
html,body{{width:{W}px;height:{H}px;overflow:hidden}}
body{{position:relative;color:#FBF7F2;font-family:'DM Sans','PingFang SC','Hiragino Sans','Noto Sans CJK SC',sans-serif;
 background:#15100D}}
.glow{{position:absolute;inset:0;background:radial-gradient(70% 38% at 50% 46%,rgba(217,108,71,.34),transparent 70%),
 linear-gradient(180deg,#241A15 0%,#15100D 40%)}}
.cap{{position:absolute;left:100px;right:100px;top:190px;text-align:center}}
h1{{font-family:Fraunces,'PingFang SC','Hiragino Mincho ProN',serif;font-weight:600;font-variation-settings:'opsz' 144;
 font-size:112px;line-height:1.05;letter-spacing:-2.5px}}
h1 em{{font-style:normal;color:#F0A07E}}
p{{margin:36px auto 0;max-width:980px;font-size:46px;line-height:1.32;font-weight:400;color:rgba(251,247,242,.62)}}
.phone{{position:absolute;left:50%;top:560px;width:1132px;transform:translateX(-50%);border-radius:162px;padding:22px;
 background:#0B0B0C;box-shadow:inset 0 0 0 3px #3A3A3E,0 0 0 2px rgba(255,255,255,.08),0 80px 200px rgba(0,0,0,.65)}}
.phone img{{display:block;width:1088px;border-radius:140px}}
.callout{{position:absolute;padding:22px;border-radius:52px;background:rgba(40,30,25,.55);
 backdrop-filter:blur(40px);-webkit-backdrop-filter:blur(40px);border:2px solid rgba(255,255,255,.28);
 box-shadow:0 60px 120px rgba(0,0,0,.5)}}
.callout img{{display:block;width:100%;border-radius:34px}}
</style></head><body{rtl}><div class="glow"></div>
<div class="cap"><h1>{accent}</h1><p>{html.escape(sub)}</p></div>
<div class="phone"><img src="{data_uri(shot)}"></div>{callout}
</body></html>"""


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--captures", required=True, type=Path)
    ap.add_argument("--lang", action="append")
    ap.add_argument("--hero", type=Path, help="photo shown as the camera feed in 02_scan")
    ap.add_argument("--hero-focus", help="x,y,zoom: the hero photo's point to centre in the viewfinder")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--chromium", help="path to a Chromium binary, if Playwright's own is not installed")
    a = ap.parse_args()

    spec = json.loads(CAPTIONS.read_text())
    frames = spec["frames"]
    langs = a.lang or [k for k in spec if not k.startswith("_") and k != "frames"]
    errs, jobs = [], []
    for lang in langs:
        if lang not in spec:
            errs.append(f"{lang}: no captions")
            continue
        for frame in frames:
            head, sub = spec[lang][frame]
            errs += check_caption(lang, frame, head, sub)
            cap = a.captures / f"{lang}_{frame}.png"
            if not cap.exists():
                errs.append(f"{lang} {frame}: missing capture {cap.name}")
            jobs.append((lang, frame, head, sub, cap))
    if errs:
        print("\n".join(errs), file=sys.stderr)
        return 1
    if a.check:
        print(f"ok: {len(jobs)} frames in {len(langs)} languages")
        return 0

    hero = Image.open(a.hero) if a.hero else None
    if a.hero_focus:
        global HERO_FOCUS
        HERO_FOCUS = tuple(float(v) for v in a.hero_focus.split(","))
    from playwright.sync_api import sync_playwright
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=a.chromium, args=["--force-color-profile=srgb"])
        pg = browser.new_page(viewport={"width": W, "height": H}, device_scale_factor=1)
        for lang, frame, head, sub, cap in jobs:
            im = prepare_capture(cap, frame, hero)
            pg.set_content(page(lang, frame, head, sub, im))
            pg.wait_for_timeout(150)
            # The phone sits 64px under the caption, never above 560px so a
            # set lines up; past 700px a caption has grown a third line.
            top = pg.evaluate("""() => {
                const b = document.querySelector('.cap').getBoundingClientRect().bottom;
                const t = Math.max(560, Math.ceil(b) + 64);
                document.querySelector('.phone').style.top = t + 'px';
                return t; }""")
            if top > 700:
                print(f"{lang} {frame}: caption too long, it reaches the phone", file=sys.stderr)
                return 1
            out = OUT / lang / f"{lang}_69_{frame}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            pg.screenshot(path=str(out))
            print(out.relative_to(ROOT))
        browser.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
