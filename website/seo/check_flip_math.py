#!/usr/bin/env python3
"""The homepage's "Pay up to" must give the app's answer.

`maxPurchase` in website/flip.js is a copy of the app's
`FlipMath.maxPurchasePrice` (MarketplaceFees.swift, 1.11). This runs the app's
own `MaxPurchasePriceTests` cases through it with node, using the calculator's
FEES table from index.html, which check_fees.py already holds to the app's.

The cases are written out below rather than parsed, because the Swift tests
build them several ways (a helper for eBay, `MarketplaceFees.defaults[...]`,
`nil`, a value bound first and asserted later). So that the two cannot drift
apart silently, each case's call must still appear in the Swift test file; a
case changed or removed there fails here until it is copied across.

Run: python3 website/seo/check_flip_math.py   (needs node on PATH)
"""
from __future__ import annotations

import json
import pathlib
import re
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
WEBSITE = HERE.parent
REPO = WEBSITE.parent
SWIFT_TESTS = REPO / "ios/SnapWorthTests/ProductionHardeningTests.swift"

# (Swift call as written in the test, fee key or None, resale, ship, target,
#  expected: a number, "negative" or None).
CASES = [
    ("resalePrice: 100, shippingCost: 8, targetProfit: 30, fee: ebay()",
     "ebay", 100, 8, 30, 48),
    ('resalePrice: Decimal(string: "45.55")!, shippingCost: 0, targetProfit: 0, fee: ebay()',
     "ebay", 45.55, 0, 0, 38.95),
    ("resalePrice: 10, shippingCost: 0, targetProfit: 0,\n"
     "fee: MarketplaceFees.defaults[.poshmark]",
     "poshmark", 10, 0, 0, 7.05),
    ("resalePrice: 10, shippingCost: 0, targetProfit: 0,\nfee: ebay()",
     "ebay", 10, 0, 0, 8.34),
    ("resalePrice: 40, shippingCost: 5, targetProfit: 10,\n"
     "fee: MarketplaceFees.defaults[.vinted]",
     "vinted", 40, 5, 10, 25),
    ("resalePrice: 40, shippingCost: 5, targetProfit: 10,\nfee: nil",
     None, 40, 5, 10, 25),
    ("resalePrice: 10, shippingCost: 0, targetProfit: 20, fee: ebay()",
     "ebay", 10, 0, 20, "negative"),
    ("resalePrice: 0, shippingCost: 0, targetProfit: 0,\nfee: ebay()",
     "ebay", 0, 0, 0, None),
    ("resalePrice: 40, shippingCost: -5, targetProfit: -10,\nfee: nil",
     None, 40, -5, -10, 40),
]


def squash(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def main() -> int:
    node = shutil.which("node")
    if not node:
        print("check_flip_math: node is not on PATH", file=sys.stderr)
        return 1

    swift = squash(SWIFT_TESTS.read_text(encoding="utf-8"))
    problems = [f"case no longer in the Swift tests: FlipMath.maxPurchasePrice({squash(c[0])})"
                for c in CASES if squash(c[0]) not in swift]

    index = (WEBSITE / "index.html").read_text(encoding="utf-8")
    fees = re.search(r"var NO_FEE = (\".*?\");\s*var FEES = (\{.*?\n  \});", index, re.S)
    if not fees:
        print("check_flip_math: FEES not found in index.html", file=sys.stderr)
        return 1

    script = (
        "var window = {};\n"
        + (WEBSITE / "flip.js").read_text(encoding="utf-8")
        + f"\nvar NO_FEE = {fees.group(1)};\nvar FEES = {fees.group(2)};\n"
        + f"var cases = {json.dumps([c[1:] for c in CASES])};\n"
        + "console.log(JSON.stringify(cases.map(function (c) {\n"
          "  return window.SnapFlip.maxPurchase(c[0] ? FEES[c[0]] : null, c[1], c[2], c[3]);\n"
          "})));\n"
    )
    got = json.loads(subprocess.run([node, "-e", script], capture_output=True,
                                    text=True, check=True).stdout)

    for case, value in zip(CASES, got):
        want = case[5]
        label = f"maxPurchase({case[1]}, resale {case[2]}, ship {case[3]}, target {case[4]})"
        if want is None:
            ok = value is None
        elif want == "negative":
            ok = value is not None and value < 0
        else:
            ok = value is not None and abs(value - want) < 1e-9
        if not ok:
            problems.append(f"{label} gave {value}, the app's test expects {want}")

    if problems:
        print(f"{len(problems)} Pay up to problem(s):", file=sys.stderr)
        for line in problems:
            print(f"  {line}", file=sys.stderr)
        return 1
    print(f"check_flip_math: {len(CASES)} of the app's maxPurchasePrice cases agree")
    return 0


if __name__ == "__main__":
    sys.exit(main())
