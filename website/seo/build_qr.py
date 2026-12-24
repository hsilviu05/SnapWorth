#!/usr/bin/env python3
"""The QR codes desktop visitors scan to get SnapWorth on their iPhone.

The app is iPhone-only, so an App Store button on a desktop leads to a page
that cannot install it. The homepage hero and the /worth guides' price card
show one of these beside the button, on wide screens with a mouse only.

Each code holds a short address on our own domain, answered by a redirect in
vercel.json, the way the app's share cards do it (#221): where a code leads can
change without redrawing it, and the campaign (`site_qr`, `worth_qr`) is in the
redirect rather than in the picture.

The drawings are committed in qr_codes.json, so building the site needs no QR
library. Drawing them again, after changing CODES, needs segno:

    python3 -m venv /tmp/qr && /tmp/qr/bin/pip install segno
    /tmp/qr/bin/python website/seo/build_qr.py
    python3 website/seo/build_seo.py

`--check` (standard library only) fails if index.html's code is not the
committed one, or if a code's address has no redirect in vercel.json.
"""
from __future__ import annotations

import html
import json
import pathlib
import re
import sys
import urllib.parse

WEBSITE = pathlib.Path(__file__).resolve().parents[1]
DATA = pathlib.Path(__file__).with_name("qr_codes.json")
INDEX = WEBSITE / "index.html"

CODES = {
    "site": "https://www.snapworth.eu/get/qr",
    "guide": "https://www.snapworth.eu/get/qr-guide",
}

QUIET = 4       # modules of white on every side, as the QR standard asks
PIXELS = 3      # CSS pixels per module: a whole number keeps the edges sharp

BEGIN, END = "<!-- BEGIN QR SVG -->", "<!-- END QR SVG -->"
HOME_LABEL = "QR code: SnapWorth on the App Store"


def svg(kind: str, label: str) -> str:
    """The committed code for `kind`, inline: dark on white in either theme."""
    code = json.loads(DATA.read_text(encoding="utf-8"))[kind]
    size = code["modules"] + 2 * QUIET
    return (f'<svg class="qr" role="img" aria-label="{html.escape(label)}" width="{size * PIXELS}" '
            f'height="{size * PIXELS}" viewBox="0 0 {size} {size}" shape-rendering="crispEdges">'
            f'<path fill="#fff" d="M0 0h{size}v{size}H0z"/><path fill="#1C1410" d="{code["path"]}"/></svg>')


def draw(url: str) -> dict:
    import segno

    rows = segno.make(url, error="m", micro=False).matrix
    path = ""
    for y, row in enumerate(rows):
        x = 0
        while x < len(row):
            if not row[x]:
                x += 1
                continue
            start = x
            while x < len(row) and row[x]:
                x += 1
            path += f"M{start + QUIET} {y + QUIET}h{x - start}v1h-{x - start}z"
    return {"url": url, "modules": len(rows), "path": path}


def with_code(text: str) -> str:
    block = re.compile(re.escape(BEGIN) + r".*?" + re.escape(END), re.S)
    if not block.search(text):
        sys.exit(f"index.html: no {BEGIN} … {END} block")
    return block.sub(lambda _: f"{BEGIN}{svg('site', HOME_LABEL)}{END}", text, count=1)


def check() -> int:
    problems = []
    committed = json.loads(DATA.read_text(encoding="utf-8"))
    if {kind: code["url"] for kind, code in committed.items()} != CODES:
        problems.append("qr_codes.json does not hold the addresses in CODES")
    redirects = {r["source"] for r in json.loads(
        (WEBSITE / "vercel.json").read_text(encoding="utf-8"))["redirects"]}
    problems += [f"{url} has no redirect in vercel.json" for url in CODES.values()
                 if urllib.parse.urlsplit(url).path not in redirects]
    text = INDEX.read_text(encoding="utf-8")
    if with_code(text) != text:
        problems.append("index.html's code is not the one in qr_codes.json")
    for problem in problems:
        print(f"{problem}: see website/seo/build_qr.py", file=sys.stderr)
    if not problems:
        print(f"OK: {len(CODES)} QR codes committed, each with its redirect")
    return 1 if problems else 0


def main(argv: list[str]) -> int:
    if "--check" in argv:
        return check()
    DATA.write_text(json.dumps({kind: draw(url) for kind, url in CODES.items()}, indent=2) + "\n",
                    encoding="utf-8")
    INDEX.write_text(with_code(INDEX.read_text(encoding="utf-8")), encoding="utf-8")
    print("QR codes written to qr_codes.json and index.html; now run build_seo.py")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
