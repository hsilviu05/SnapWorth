#!/usr/bin/env python3
"""Composite the 1.12.1 App Store screenshot set (v5) in every app language.

    python3 marketing/build_screenshots_v5.py --captures DIR [--lang xx] [--hero PHOTO]

v5 carries on the look of the live set (screenshots/store_1..4): white
ground, terracotta and sage fields that run on from one frame into the
next, dark serif headlines, and real phones turned in space with one part
of the screen lifted off it. The six frames are drawn as one panorama and
cut apart, so a field that leaves one frame enters the next exactly. The
phones are drawn in Python, a perspective warp of the capture over a rail
built from slices, and laid over the browser's frame.

Captures, captions, the checks and the scan frame's camera feed are the
same as v4's (build_screenshots_v4.py): the screen is always a real
capture, and a lifted card is a crop of that same capture at the spot it
was cut from. Output: marketing/screenshots/v5/<lang>/<lang>_69_<frame>.png.
"""
from __future__ import annotations

import argparse, html, json, sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import build_screenshots_v4 as v4

ROOT = v4.ROOT
OUT = ROOT / "marketing/screenshots/v5"
W, H = v4.W, v4.H

INK, PAPER, CLAY, SAGE = "#1C1A17", "#FFFFFF", "#DB6B45", "#708E6C"

# Fields, in panorama pixels (six frames of 1320 side by side).
FIELDS = [
    (SAGE, [(0, 1560), (1180, 2868), (0, 2868)]),
    (CLAY, [(2520, 0), (5280, 0), (5280, 1650), (4700, 2868), (3700, 2868)]),
    (SAGE, [(5500, 2868), (6600, 1300), (6600, 2868)]),
]
# Frames whose headline sits on a field rather than on white.
ON_FIELD = {"03_thrift-flip", "04_my-finds"}

# Each phone: its centre in the frame, its turn in space, and the card on
# the screen lifted towards the viewer, named by a height (a fraction of the
# capture) that falls inside it, or None. The card's own top and bottom are
# found in the capture, since they move with each language's line breaks.
TURN = (5, 16, 2)  # every phone turns by the same amount, alternating sides
PHONE_Y = 1660
PHONES = {
    "01_result": dict(turn=-1, lift=0.45),
    "02_scan": dict(turn=1, lift=(180, 632, 1060, 1512)),  # the viewfinder, with the photo in it
    "03_thrift-flip": dict(turn=-1, lift=0.75),
    "04_my-finds": dict(turn=1, lift=0.22),
    "05_my-flips": dict(turn=-1, lift=0.22),
}
for _p in PHONES.values():
    _p.update(x=W // 2, y=PHONE_Y, rot=(TURN[0], TURN[1] * _p["turn"], TURN[2] * _p["turn"]))

# Frames drawn. The paywall is not one: Guideline 2.3.7 keeps prices out of
# screenshots, and its plan cards are nothing but prices.
FRAMES = ["01_result", "02_scan", "03_thrift-flip", "04_my-finds", "05_my-flips"]

# Tag, the sticker pack's mascot, in the same spot and size in every frame,
# in a pose without words so every language can use it.
STICKERS = ROOT / "ios/SnapWorthStickers/Stickers.xcassets/Sticker Pack.stickerpack"
TAG_AT = (1150, 2660, 390, 6)  # centre, size, tilt
TAG = {"01_result": "wow", "02_scan": "hi-wave", "03_thrift-flip": "yay",
       "04_my-finds": "love", "05_my-flips": "wink"}

# The app icon, on the scan frame only, as in the live set's second frame.
APP_ICON = ROOT / "ios/SnapWorth/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
ICON_FRAME = "02_scan"
ICON_MAX = 250
PHONE_TOP = 740  # about where the turned phone's top edge sits

SCREEN_W = 820
SCREEN_H = round(SCREEN_W * H / W)
BEZEL = 26
OW, OH = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
RADIUS, SCREEN_RADIUS = 150, 124
DEPTH = 110       # the rail, front face to back: an iPhone is about a tenth as deep as wide
PERSPECTIVE = 3600
LIFT_Z = 190      # how far the lifted card stands off the screen
SS = 2            # supersampling for the warps
# Side buttons on the rail, as (side, top, height) in px of the phone:
# action and volume on the left, the side button on the right.
BUTTONS = [(-1, 330, 90), (-1, 470, 160), (-1, 660, 160), (1, 520, 240)]


def rotation(rx: float, ry: float, rz: float) -> np.ndarray:
    """CSS's rotateX() rotateY() rotateZ(), in its y-down space."""
    a, b, c = np.radians([rx, ry, rz])
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return X @ Y @ Z


def project(R: np.ndarray, pts, cx: float, cy: float):
    """Points on the phone (px from its centre, z towards the viewer) to the frame."""
    out = []
    for x, y, z in pts:
        X, Y, Z = R @ np.array([x, y, z], float)
        k = PERSPECTIVE / (PERSPECTIVE - Z)
        out.append((cx + X * k, cy + Y * k))
    return out


def coeffs(dst, src):
    """PIL PERSPECTIVE coefficients taking output points dst to input points src."""
    A, B = [], []
    for (x, y), (u, v) in zip(dst, src):
        A += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        B += [u, v]
    return np.linalg.solve(np.array(A, float), np.array(B, float)).tolist()


def warp(img: Image.Image, quad, size) -> tuple[Image.Image, tuple[int, int]]:
    """`img` warped onto `quad`, drawn only over the quad's bounds: the
    image and where it goes on a canvas of `size`."""
    w, h = img.size
    x0 = max(int(min(x for x, _ in quad)) - 2, 0)
    y0 = max(int(min(y for _, y in quad)) - 2, 0)
    x1 = min(int(max(x for x, _ in quad)) + 3, size[0])
    y1 = min(int(max(y for _, y in quad)) + 3, size[1])
    local = [(x - x0, y - y0) for x, y in quad]
    out = img.transform((max(x1 - x0, 1), max(y1 - y0, 1)), Image.PERSPECTIVE,
                        coeffs(local, [(0, 0), (w, 0), (w, h), (0, h)]), Image.BICUBIC)
    return out, (x0, y0)


def rect(w: float, h: float, z: float, x0: float = -OW / 2, y0: float = -OH / 2):
    return [(x0, y0, z), (x0 + w, y0, z), (x0 + w, y0 + h, z), (x0, y0 + h, z)]


def gradient(size, stops, angle_deg: float) -> Image.Image:
    """A linear gradient across `size`, stops as (t, (r, g, b))."""
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = np.radians(angle_deg)
    t = xx / w * np.cos(a) + yy / h * np.sin(a)
    t = (t - t.min()) / (t.max() - t.min())
    ts = [s[0] for s in stops]
    rgb = np.stack([np.interp(t, ts, [s[1][i] for s in stops]) for i in range(3)], -1)
    return Image.fromarray(rgb.astype(np.uint8), "RGB")


def face_image(cap: Image.Image) -> Image.Image:
    """The phone's front, flat: bezel, screen, island and glare, at SS times size."""
    s = SS
    size = (OW * s, OH * s)
    img = gradient(size, [(0, (0x55, 0x64, 0x5f)), (.3, (0x1d, 0x24, 0x21)), (.7, (0x15, 0x1a, 0x18)),
                          (1, (0x45, 0x52, 0x4d))], 55).convert("RGBA")
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((s * 12, s * 12, size[0] - s * 12, size[1] - s * 12), RADIUS * s - s * 12, fill=(7, 9, 8))
    # A lit edge along the top-left of the rail's front lip.
    d.rounded_rectangle((s * 2, s * 2, size[0] - s * 2, size[1] - s * 2), RADIUS * s - s * 2,
                        outline=(160, 175, 168), width=s * 2)
    shot = cap.resize((SCREEN_W * s, SCREEN_H * s), Image.LANCZOS).convert("RGBA")
    glare = gradient(shot.size, [(0, (255, 255, 255)), (1, (255, 255, 255))], 0).convert("RGBA")
    ga = gradient(shot.size, [(0, (58, 58, 58)), (.28, (15, 15, 15)), (.42, (0, 0, 0)), (1, (0, 0, 0))], 28)
    glare.putalpha(ga.convert("L"))
    shot = Image.alpha_composite(shot, glare)
    sd = ImageDraw.Draw(shot)
    sd.rounded_rectangle(((SCREEN_W / 2 - 118) * s, 30 * s, (SCREEN_W / 2 + 118) * s, 98 * s), 34 * s, fill=(0, 0, 0))
    m = Image.new("L", shot.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, shot.size[0] - 1, shot.size[1] - 1), SCREEN_RADIUS * s, fill=255)
    img.paste(shot, (BEZEL * s, BEZEL * s), m)
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), RADIUS * s, fill=255)
    img.putalpha(mask)
    return img


def rail_layer(shade: float, buttons: bool) -> Image.Image:
    s = SS
    pad = 16 * s
    size = (OW * s + 2 * pad, OH * s + 2 * pad)
    col = gradient(size, [(0, (0x9a, 0xaa, 0xa3)), (.5, (0x3a, 0x46, 0x42)), (1, (0x86, 0x96, 0x8f))], 60)
    col = Image.eval(col, lambda v: round(v * shade))
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((pad, pad, pad + OW * s - 1, pad + OH * s - 1), RADIUS * s, fill=255)
    if buttons:
        for side, top, h in BUTTONS:
            x = pad - 9 * s if side < 0 else pad + OW * s - 5 * s
            d.rounded_rectangle((x, pad + top * s, x + 14 * s, pad + (top + h) * s), 7 * s, fill=255)
    col.putalpha(mask)
    return col


def phone_layer(frame: str, cap: Image.Image) -> Image.Image:
    """The turned phone, its shadow and its lifted card, on a clear frame-sized layer."""
    p = PHONES[frame]
    R = rotation(*p["rot"])
    s = SS
    size = (W * s, H * s)
    cx, cy = p["x"] * s, p["y"] * s
    out = Image.new("RGBA", size, (0, 0, 0, 0))

    def quad(pts):
        return [(x * s, y * s) for x, y in project(R, pts, p["x"], p["y"])]

    # Shadow: the phone's outline dropped behind and below it, blurred.
    sil = Image.new("L", (OW // 4, OH // 4), 0)
    ImageDraw.Draw(sil).rounded_rectangle((0, 0, OW // 4 - 1, OH // 4 - 1), RADIUS // 4, fill=150)
    q = [(x / s / 4 + 10, y / s / 4 + 30) for x, y in quad(rect(OW, OH, -DEPTH))]
    sh = sil.transform((W // 4, H // 4), Image.PERSPECTIVE,
                       coeffs(q, [(0, 0), (OW // 4, 0), (OW // 4, OH // 4), (0, OH // 4)]), Image.BILINEAR)
    sh = sh.filter(ImageFilter.GaussianBlur(18)).resize(size, Image.BILINEAR)
    shadow = Image.new("RGBA", size, (28, 26, 23, 0))
    shadow.putalpha(sh)
    out = Image.alpha_composite(out, shadow)

    # Rail: slices from the back to the front, darker as they turn away.
    pad = 16
    steps = 36
    rails: dict = {}
    for i in range(steps, 0, -1):
        z = -DEPTH * i / steps
        # Four tones are plenty for a rail this deep, and cache well.
        shade = round(0.95 - 0.45 * i / steps, 1)
        btn = 0.2 < i / steps < 0.8
        if (shade, btn) not in rails:
            rails[shade, btn] = rail_layer(shade, btn)
        q = quad(rect(OW + 2 * pad, OH + 2 * pad, z, -OW / 2 - pad, -OH / 2 - pad))
        img, at = warp(rails[shade, btn], q, size)
        out.alpha_composite(img, at)
    face_cap = cap
    if p["lift"]:
        # The card has left its slot: where it sat, the screen shows only its
        # background, or the card would appear twice at any angle.
        box = card_box(cap, p["lift"])
        face_cap = cap.copy()
        if isinstance(p["lift"], tuple):
            # A cut from a photo has no plain page under it: dim the slot.
            face_cap.paste(Image.eval(cap.crop(box), lambda v: v * 2 // 5), box[:2])
        else:
            ImageDraw.Draw(face_cap).rectangle(box, fill=cap.getpixel((20, max(box[1] - 12, 0))))
    img, at = warp(face_image(face_cap), quad(rect(OW, OH, 0)), size)
    out.alpha_composite(img, at)

    if p["lift"]:
        box = card_box(cap, p["lift"])
        k = SCREEN_W / W
        x0, y0 = -OW / 2 + BEZEL + box[0] * k, -OH / 2 + BEZEL + box[1] * k
        w, h = (box[2] - box[0]) * k, (box[3] - box[1]) * k
        g = 1.04
        x0, y0, w, h = x0 - w * (g - 1) / 2, y0 - h * (g - 1) / 2, w * g, h * g
        card = card_cutout(cap, box, isinstance(p["lift"], tuple)).resize((round(w * s), round(h * s)), Image.LANCZOS)
        # Its shadow falls on the screen below it.
        cs = card.split()[3].point(lambda v: v * 110 // 255)
        sq = quad(rect(w, h, 8, x0 + 10, y0 + 40))
        img, at = warp(Image.merge("RGBA", (cs, cs, cs, cs)), sq, size)
        csh = Image.new("L", size, 0)
        csh.paste(img.split()[3], at)
        csh = csh.resize((W // 4, H // 4)).filter(ImageFilter.GaussianBlur(8)).resize(size)
        shade = Image.new("RGBA", size, (28, 26, 23, 0))
        shade.putalpha(csh)
        out = Image.alpha_composite(out, shade)
        # Lifted straight towards the eye, the card would also slide away
        # from the phone's centre and cover the title above it; keep its
        # centre over its slot, so it only grows and casts a shadow.
        lifted, slot = quad(rect(w, h, LIFT_Z, x0, y0)), quad(rect(w, h, 0, x0, y0))
        dx = sum(x for x, _ in slot) / 4 - sum(x for x, _ in lifted) / 4
        dy = sum(y for _, y in slot) / 4 - sum(y for _, y in lifted) / 4
        img, at = warp(card, [(x + dx, y + dy) for x, y in lifted], size)
        out.alpha_composite(img, at)
    out = out.resize((W, H), Image.LANCZOS)
    if frame in TAG:
        out.alpha_composite(tag_layer(TAG[frame], *TAG_AT))
    return out


def card_box(cap: Image.Image, fy: float) -> tuple[int, int, int, int]:
    """The card that the height fy falls in: the run of its fill colour down
    a column just inside the cards' left edge, and across the row through
    its top padding. An explicit box is returned as it is."""
    if isinstance(fy, tuple):
        return fy
    x = 80
    y = round(fy * H)
    fill = cap.getpixel((x, y))
    top = y
    while top > 0 and cap.getpixel((x, top - 1)) == fill:
        top -= 1
    # Down to where the page shows again, not to the first break in the
    # fill: a sparkline or a button inside the card would stop it short and
    # cut the card through that element.
    edge = x
    while edge > 0 and cap.getpixel((edge - 1, y)) == fill:
        edge -= 1
    page = cap.getpixel((max(edge - 14, 0), y))  # beside the card, at the same height
    bottom = y
    def is_page(c):  # some screens shade their background slightly
        return max(abs(a - b) for a, b in zip(c, page)) <= 10
    while bottom < H - 4 and not all(is_page(cap.getpixel((x, bottom + d))) for d in (1, 2, 3)):
        bottom += 1
    if bottom - top < 80:
        raise SystemExit(f"no card at {fy:.2f} of the capture (fill {fill})")
    mid = (top + bottom) // 2
    left = x
    while left > 0 and cap.getpixel((left - 1, mid)) == fill:
        left -= 1
    # The right edge from a row inside the card's top padding, where no text
    # breaks the fill; the corners have straightened by then.
    pad = min(top + 24, bottom)
    right = x
    while right < W - 1 and cap.getpixel((right + 1, pad)) == fill:
        right += 1
    # Take in the card's hairline border; card_cutout clears what is outside.
    return (max(left - 8, 0), max(top - 8, 0), min(right + 9, W), min(bottom + 9, H))


def card_cutout(cap: Image.Image, box, explicit: bool) -> Image.Image:
    """The card cut from the capture with rounded corners like the app's.
    card_box leaves 8px of page around the fill; the card's hairline border
    sits about 3px out from the fill, so the edge is 5px in from the box.
    An explicit box (the viewfinder) has no page around it."""
    crop = cap.crop(box).convert("RGBA")
    w, h = crop.size
    inset, radius, k = (0, 44, 4) if explicit else (5, 40, 4)
    m = Image.new("L", (w * k, h * k), 0)
    ImageDraw.Draw(m).rounded_rectangle((inset * k, inset * k, (w - inset) * k - 1, (h - inset) * k - 1),
                                        radius * k, fill=255)
    crop.putalpha(m.resize((w, h), Image.LANCZOS))
    return crop


def icon_layer(cap_bottom: float) -> Image.Image:
    """The app icon in the gap between the caption and the phone, as large
    as that gap allows: two-line captions in some languages leave less."""
    gap = PHONE_TOP - cap_bottom
    size = int(max(150, min(ICON_MAX, gap - 70)))
    cy = cap_bottom + max(gap, size + 40) / 2
    k = 4
    icon = Image.open(APP_ICON).convert("RGBA").resize((size, size), Image.LANCZOS)
    m = Image.new("L", (size * k, size * k), 0)
    # iOS draws the icon as a squircle; a 22.4% corner is the usual stand-in.
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size * k - 1, size * k - 1), round(size * k * 0.224), fill=255)
    icon.putalpha(m.resize((size, size), Image.LANCZOS))
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # The shadow gets room around it, or its blur stops in a hard square.
    pad = 60
    a = Image.new("L", (size + 2 * pad, size + 2 * pad), 0)
    a.paste(icon.split()[3].point(lambda v: v * 0.35), (pad, pad))
    sh = Image.new("RGBA", a.size, (28, 26, 23, 0))
    sh.putalpha(a.filter(ImageFilter.GaussianBlur(18)))
    at = (W // 2 - size // 2, round(cy - size / 2))
    layer.alpha_composite(sh, (at[0] - pad, at[1] - pad + 24))
    layer.alpha_composite(icon, at)
    return layer


def tag_layer(pose: str, x: int, y: int, size: int, tilt: float) -> Image.Image:
    """Tag standing beside the phone, with a soft shadow of its own."""
    im = Image.open(STICKERS / f"{pose}.sticker" / f"tag-{pose}.png")
    im.seek(0)  # animated poses: the first frame
    tag = im.convert("RGBA").resize((size, size), Image.LANCZOS).rotate(tilt, Image.BICUBIC, expand=True)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    a = tag.split()[3].point(lambda v: v * 0.35)
    sh = Image.new("RGBA", tag.size, (28, 26, 23, 0))
    sh.putalpha(a)
    sh = sh.filter(ImageFilter.GaussianBlur(14))
    at = (x - tag.width // 2, y - tag.height // 2)
    layer.alpha_composite(sh, (at[0] + 12, at[1] + 26))
    layer.alpha_composite(tag, at)
    return layer


def panorama(lang: str, frames: list[str], text: dict) -> str:
    fields = "".join(f'<polygon fill="{c}" points="{" ".join(f"{x},{y}" for x, y in pts)}"/>'
                     for c, pts in FIELDS)
    body = []
    for i, f in enumerate(frames):
        head, sub = text[f]
        cls = "cap on" if f in ON_FIELD else "cap"
        body.append(f'<section style="left:{i*W}px"><div class="{cls}"><h1>{html.escape(head.replace("*", ""))}</h1>'
                    f'<p>{html.escape(sub)}</p></div></section>')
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
    ap.add_argument("--frame", action="append", help="redraw only these frames, e.g. 02_scan")
    ap.add_argument("--chromium", help="path to a Chromium binary, if Playwright's own is not installed")
    a = ap.parse_args()

    spec = json.loads(v4.CAPTIONS.read_text())
    frames = [f for f in spec["frames"] if f in FRAMES]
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
            caps = {f: v4.prepare_capture(a.captures / f"{lang}_{f}.png", f, hero) for f in frames
                    if not a.frame or f in a.frame}
            pg.set_content(panorama(lang, frames, spec[lang]))
            pg.wait_for_timeout(300)
            low = pg.evaluate("Math.max(...[...document.querySelectorAll('.cap')].map(e => e.getBoundingClientRect().bottom))")
            if low > 620:
                print(f"{lang}: a caption runs to {low:.0f}px, into the phones", file=sys.stderr)
                return 1
            for i, f in enumerate(frames):
                if a.frame and f not in a.frame:
                    continue
                pg.evaluate(f"document.getElementById('pano').style.left = '{-i * W}px'")
                pg.wait_for_timeout(200)
                out = OUT / lang / f"{lang}_69_{f}.png"
                out.parent.mkdir(parents=True, exist_ok=True)
                pg.screenshot(path=str(out))
                # Phones are drawn here, not by the browser: headless
                # Chromium tears a page with this many 3D layers.
                frame = Image.open(out).convert("RGBA")
                frame.alpha_composite(phone_layer(f, caps[f]))
                if f == ICON_FRAME:
                    cap_bottom = pg.evaluate(f"document.querySelectorAll('.cap')[{i}].getBoundingClientRect().bottom")
                    frame.alpha_composite(icon_layer(cap_bottom))
                frame.convert("RGB").save(out)
                print(out.relative_to(ROOT))
        browser.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
