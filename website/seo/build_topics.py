#!/usr/bin/env python3
"""Generate the topic pages: /resale-value, /what-is-it-worth, /thrift-flip-calculator.

The homepage ranks on the first page of Google for "resale value" (average
position 6.8 in Search Console, December 2026) with a page that is about the
app, not the question. These three answer the general searches the /worth
guides are too specific for: what resale value is and what moves it, how to
value something secondhand step by step, and a calculator for the flip itself.
Each links into the guides and the fee pages, which do the item-level work.

**No figure is typed here.** The guide ranges come from `ITEMS` through
`condition_bounds`, as on the hub, and every fee rate from the app's table
through `check_fees.app_fees()`, as on the /fees pages: the rule sentences are
`build_fees.rule`, the calculator's rates are emitted as data attributes, and
its no-script result is `build_fees.fee_on`. The calculator runs the shared
`SnapFlip.feesOn`, `num`, `money` and `maxPurchase` from /flip.js, so its
arithmetic is the homepage's and the app's. `check_fees.py` holds the
calculator's options to the app's table.

What SnapWorth is said to do is what llms.txt and support.html say: an AI
estimate, a range with a confidence level, not sold listings or comps.

Built by `build_seo.py` (which also writes the sitemap); run that, not this.
"""
from __future__ import annotations

import html
import json
import pathlib
from decimal import ROUND_FLOOR, Decimal

import build_fees
import build_worth_i18n
from campaigns import app_store, smart_banner
from check_fees import Fee, app_fees

ROOT = pathlib.Path(__file__).resolve().parents[1]          # website/
SITE = "https://www.snapworth.eu"

# Page key -> generated file (under website/), its campaign, and its title.
PAGES = {
    "resale-value": ("resale-value.html", "topic_resale_value",
                     "Resale Value: What Your Secondhand Items Are Worth"),
    "what-is-it-worth": ("what-is-it-worth.html", "topic_what_is_it_worth",
                         "What Is It Worth? How to Value Anything Secondhand"),
    "thrift-flip-calculator": ("thrift-flip-calculator.html", "topic_flip_calculator",
                               "Thrift Flip Calculator: Profit After Fees and Shipping"),
}
FILES = [ROOT / f for f, _, _ in PAGES.values()]

# The order the guides' categories are listed in on /resale-value.
CATEGORY_ORDER = ("Clothing", "Shoes", "Bags", "Accessories", "Home")

# Guides /what-is-it-worth names as examples: widely searched, across categories.
POPULAR = ("levis-501-vintage", "coach-leather-handbag", "nike-dunk-low",
           "north-face-nuptse-700", "lululemon-align-leggings", "dr-martens-1460-boots",
           "le-creuset-dutch-oven", "kitchenaid-stand-mixer")

TOPIC_STYLE = """
h2[id]{scroll-margin-top:80px;}
.toc{background:var(--card);border:1px solid var(--border);border-radius:16px;padding:16px 20px;margin:24px 0;font-size:15px;}
.toc strong{display:block;font-size:12.5px;letter-spacing:.6px;text-transform:uppercase;color:var(--warm-gray);margin-bottom:6px;}
.toc ol{margin:0 0 0 20px;}.toc li{margin-bottom:2px;}
h3.cat-h{font-family:'Fraunces',serif;font-weight:600;font-size:20px;color:var(--ink);margin:26px 0 0;}
.grid{margin:12px 0 8px;}
table td:first-child{font-weight:600;white-space:nowrap;}
table.tiers td:last-child{color:var(--text-muted);}
@media(max-width:600px){table.tiers td:first-child{white-space:normal;}.grid{grid-template-columns:1fr 1fr;gap:10px;}.grid a{padding:12px 14px;font-size:15px;line-height:1.35;}}
"""

CALC_STYLE = """
.fc{background:var(--surface);border:1px solid var(--border);border-radius:20px;padding:22px 22px 20px;margin:24px 0;box-shadow:0 1px 0 rgba(28,20,16,.03),0 14px 30px -20px rgba(28,20,16,.25);}
.fc-grid{display:grid;grid-template-columns:1fr 1fr;gap:14px;}
.fc-field{display:block;}
.fc-field>span{display:block;font-size:12.5px;font-weight:700;letter-spacing:.6px;text-transform:uppercase;color:var(--warm-gray);margin-bottom:6px;}
.fc-field.wide{grid-column:1/-1;}
.fc-money{position:relative;display:block;}
.fc-money::before{content:"$";position:absolute;left:13px;top:50%;transform:translateY(-50%);font-family:'Fraunces',serif;font-weight:700;font-size:19px;color:var(--warm-gray);pointer-events:none;}
.fc input,.fc select{font:inherit;font-size:19px;width:100%;padding:10px 12px;border:1px solid var(--border);border-radius:10px;background:var(--bg);color:var(--ink);}
.fc-money input{padding-left:28px;}
.fc select{font-size:17px;}
.fc-out{margin-top:18px;background:var(--card);border-radius:16px;padding:18px 20px;}
.fc-verdict{font-weight:700;font-size:18px;color:var(--sage-text);margin:0 0 12px;}
.fc-out.is-bad .fc-verdict{color:var(--terra-text);}
.fc-figs{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;font-variant-numeric:tabular-nums;}
.fc-figs span{display:block;font-size:12px;font-weight:700;letter-spacing:.5px;text-transform:uppercase;color:var(--warm-gray);}
.fc-figs strong{font-family:'Fraunces',serif;font-size:26px;line-height:1.2;color:var(--ink);}
.fc-figs .profit strong{color:var(--sage-text);}
.fc-out.is-bad .fc-figs .profit strong{color:var(--terra-text);}
.fc-pay{margin:14px 0 0;font-size:16px;}
.fc-note{font-size:13.5px;color:var(--text-muted);margin:10px 0 0;}
.fc-cta{margin:16px 0 0;padding-top:16px;border-top:1px solid var(--border);}
.fc-cta p{margin:0 0 10px;font-size:15px;}
.fc-cta a{display:inline-block;background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:700;font-size:16px;padding:11px 20px;border-radius:12px;}
@media(max-width:600px){.fc{padding:18px 16px;}.fc-figs{grid-template-columns:1fr 1fr;}.fc-figs strong{font-size:24px;}.fc-cta a{display:block;text-align:center;}}
.math{background:var(--card);border-radius:16px;padding:16px 20px;font-variant-numeric:tabular-nums;}
.math p{margin:0 0 8px;}.math p:last-child{margin:0;}
"""


# ── Shared ───────────────────────────────────────────────────────────────────

def money(d: Decimal) -> str:
    """SnapFlip.money in Python: "$12.50", "−$3.00"."""
    return ("−$" if d < 0 else "$") + f"{abs(d):,.2f}"


def head(key: str, desc: str, ld: list, css: str, style: str) -> str:
    _, ct, title = PAGES[key]
    if len(title) > 60:
        raise SystemExit(f"build_topics: the {key} title is {len(title)} characters, over 60")
    url = f"{SITE}/{key}"
    e = html.escape
    data = json.dumps({"@context": "https://schema.org", "@graph": ld}, ensure_ascii=False)
    return f"""<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{smart_banner('banner_topics', url)}<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="article"><meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/og-image.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}"><meta name="twitter:description" content="{e(desc)}">
<meta name="twitter:image" content="{SITE}/og-image.png">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<style>{style}{css}</style>
<script type="application/ld+json">{data}</script>
</head><body>
"""


def breadcrumb(key: str, name: str) -> dict:
    return {"@type": "BreadcrumbList", "itemListElement": [
        {"@type": "ListItem", "position": 1, "name": "Home", "item": f"{SITE}/"},
        {"@type": "ListItem", "position": 2, "name": name, "item": f"{SITE}/{key}"}]}


def faq(pairs: list[tuple[str, str]]) -> tuple[dict, str]:
    """The FAQPage node and the visible accordion, from one list."""
    e = html.escape
    node = {"@type": "FAQPage", "mainEntity": [
        {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
        for q, a in pairs]}
    shown = "".join(f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>"
                    for q, a in pairs)
    return node, f"<h2>Frequently asked questions</h2>\n{shown}"


def cta_box(title: str, body: str, ct: str) -> str:
    e = html.escape
    return (f'<div class="cta"><h3>{e(title)}</h3><p>{e(body)}</p>'
            f'<a href="{e(app_store(ct))}">Download SnapWorth — free</a></div>')


def tail(ct: str, footer, analytics: str, bar_sub: str, script: str = "") -> str:
    return (f"</div></main>\n{footer()}\n"
            f"{build_worth_i18n.mobile_bar(ct, 'Get the app', bar_sub)}\n"
            f"{script}{analytics}</body></html>")


def fee_list(fees: dict[str, Fee]) -> list[tuple[str, str, Fee]]:
    """(key, name, fee) for each published fee page, in its order, with the app's rate."""
    out = []
    for key, meta in build_fees.PUBLISHED.items():
        if key not in fees:
            raise SystemExit(f"build_topics: {key} has a fee page but no rate in the app")
        out.append((key, meta["name"], fees[key]))
    return out


def fee_rules_html(fees: dict[str, Fee]) -> str:
    """Each published marketplace's fee in one sentence, linked to its calculator."""
    e = html.escape
    return "<ul>" + "".join(
        f'<li>{e(build_fees.rule(name, fee))} <a href="/fees/{k}">{e(name)} fee calculator</a></li>'
        for k, name, fee in fee_list(fees)) + "</ul>"


def guide_link(it, bounds) -> str:
    lo, hi = bounds(it)
    return (f'<a href="/worth/{it["slug"]}">{html.escape(it["name"])} '
            f'<span>${lo:,}–${hi:,}</span></a>')


# ── /resale-value ────────────────────────────────────────────────────────────

def resale_value(style, header, footer, analytics, items, bounds, bar_sub, fees) -> str:
    key = "resale-value"
    _, ct, _ = PAGES[key]
    e = html.escape
    by_cat: dict[str, list] = {}
    for it in items:
        by_cat.setdefault(it["cat"], []).append(it)
    unknown = set(by_cat) - set(CATEGORY_ORDER)
    if unknown:
        raise SystemExit(f"build_topics: categories with no place in CATEGORY_ORDER: {sorted(unknown)}")
    guides = "\n".join(
        f'<h3 class="cat-h">{e(cat)}</h3><div class="grid">'
        + "".join(guide_link(it, bounds) for it in sorted(by_cat[cat], key=lambda i: i["name"]))
        + "</div>"
        for cat in CATEGORY_ORDER if cat in by_cat)
    fee_names = ", ".join(name for _, name, _ in fee_list(fees))

    pairs = [
        ("What is resale value?",
         "Resale value is the price a used item sells for to its next owner. It is set by recent "
         "sales of the same item in similar condition, not by what it cost new or by what other "
         "sellers are asking for it."),
        ("How do I find the resale value of an item?",
         "Identify the exact brand and model, judge its condition honestly, then look at recent "
         "sold listings for the same item on a marketplace such as eBay, Poshmark or Mercari. "
         "Take the middle of the sales that match yours, not the highest one."),
        ("Is the resale value what I will actually get?",
         "Not quite. The marketplace's fee and any shipping you pay come out of the sale price, "
         "so what you keep is less. The fee calculators on this site show how much less for "
         f"{fee_names}."),
        ("Does SnapWorth look up sold listings?",
         "No. SnapWorth's AI identifies the item in your photo and estimates what similar items "
         "typically resell for, as a range with a confidence level. It is not based on live sold "
         "listings or market comps, and it is not an appraisal or a guaranteed sale price."),
        ("Why do two of the same item sell for different prices?",
         "Condition, size, color, the photos and the timing all move the price, and so does "
         "whether the right buyer happens to be looking that week. That is why a resale value is "
         "best given as a range."),
    ]
    faq_node, faq_html = faq(pairs)
    desc = ("What resale value means, why sold prices beat asking prices, how condition, brand "
            "and demand move it, what fees take, and guides for 36 common finds.").replace(
                "36", str(len(items)))
    ld = [breadcrumb(key, "Resale value"), faq_node]

    return head(key, desc, ld, TOPIC_STYLE, style) + f"""{header(ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › Resale value</nav>
<h1>Resale value: what your secondhand items are worth</h1>
<p class="lede">Resale value is what a used item actually sells for to its next owner. It is not what the item cost new, and it is not what someone happens to be asking for it. Here is how that number is set, what moves it up or down, and how much of it you keep once a marketplace takes its fee.</p>

<nav class="toc" aria-label="On this page"><strong>On this page</strong><ol>
<li><a href="#sold">Sold prices, not asking prices</a></li>
<li><a href="#condition">Condition</a></li>
<li><a href="#demand">Brand, era and demand</a></li>
<li><a href="#fees">What you keep after fees</a></li>
<li><a href="#snapworth">How SnapWorth estimates resale value</a></li>
<li><a href="#guides">Resale value guides by category</a></li>
</ol></nav>

<h2 id="sold">Sold prices, not asking prices</h2>
<p>An asking price is what a seller hopes to get. A sold price is what a buyer agreed to pay. The two can be far apart: listings that sit for months are often the ones priced too high, so scrolling through what is for sale today tends to overstate what an item is worth.</p>
<p>The honest reference is recent sales of the same item in the same condition. Most large marketplaces let you see them. On eBay, search for the item and turn on the Sold items filter. On Poshmark and Mercari, filter the search to sold listings. Look at several, keep the ones that match your item's model, size and condition, and take the middle of them rather than the best one.</p>
<p>Even sold prices make a range, not one figure. Two identical jackets can sell a long way apart in the same week because one had better photos, or because a buyer needed that size. That is why every SnapWorth guide gives its prices as a range, and why it is worth pricing toward the middle unless your item has something the others did not.</p>

<h2 id="condition">Condition decides where in the range you land</h2>
<p>Once you know what an item is, its condition decides which end of the range it sells at. The guides on this site use the same handful of tiers, so the prices line up from one item to the next:</p>
<table class="tiers"><thead><tr><th>Condition</th><th>What it means</th></tr></thead><tbody>
<tr><td>Deadstock / unworn</td><td>Never worn, usually with tags or the original box. Mostly used for sneakers.</td></tr>
<tr><td>Like new</td><td>Worn or used a few times, with no flaw a buyer would notice.</td></tr>
<tr><td>Good</td><td>Normal signs of use, but nothing broken and nothing the buyer has to fix.</td></tr>
<tr><td>Worn</td><td>Visible wear such as pilling, creases, fading, scuffs or chips, and priced for it.</td></tr>
</tbody></table>
<p>Some items get tiers of their own, because something other than wear decides their price: <a href="/worth/levis-501-vintage">Levi's 501s</a> have a tier for vintage, made-in-USA pairs, <a href="/worth/dr-martens-1460-boots">Dr. Martens</a> one for pairs made in England, and <a href="/worth/le-creuset-dutch-oven">Le Creuset</a> one for chipped enamel.</p>
<p>Whatever the tier, describe flaws plainly and photograph them. A buyer who finds a stain you did not mention asks for a refund or a discount, and that costs more than pricing for the stain in the first place.</p>

<h2 id="demand">Brand, era and demand</h2>
<p>Brand sets the ceiling. A well-made item from a brand people search for by name sells, and the same item without the label often does not. Within a brand, a few things move the price again:</p>
<ul>
<li><strong>Era and origin.</strong> Older production is often worth more when it was made differently: Levi's with the big-E red tab are from before 1971, and union-made Carhartt and made-in-England Dr. Martens sell above current pairs.</li>
<li><strong>Rarity.</strong> Retired Le Creuset colors, promotional <a href="/worth/vintage-pyrex-bowls">Pyrex</a> patterns and discontinued <a href="/worth/lululemon-align-leggings">Lululemon</a> colors bring more than the everyday ones.</li>
<li><strong>Season.</strong> Search interest in the <a href="/worth/north-face-nuptse-700">North Face Nuptse</a> peaks in November and December, so a puffer listed in October meets that demand. A swimsuit listed in January does not.</li>
<li><strong>Completeness.</strong> The original box, the lid, the attachments or the strap all count, and a missing one pushes the price toward the bottom of the range.</li>
<li><strong>Size.</strong> Common sizes sell faster. Unusual ones can take longer to find their buyer.</li>
<li><strong>Proof it is real.</strong> Clear photos of tags, serial numbers and stitching make buyers more willing to pay, especially for brands that are often copied.</li>
</ul>

<h2 id="fees">What you keep after fees</h2>
<p>The sale price is not what you take home. Each marketplace takes a fee, and if you pay for shipping, that comes out too. These are the fees the SnapWorth app uses:</p>
{fee_rules_html(fees)}
<p>A local sale for cash has no fee at all, but it reaches far fewer buyers. To see what a sale leaves you, use the fee calculator for <a href="/fees/ebay">eBay</a>, <a href="/fees/poshmark">Poshmark</a>, <a href="/fees/mercari">Mercari</a> or <a href="/fees/depop">Depop</a>. If you are deciding whether to buy something to resell, the <a href="/thrift-flip-calculator">thrift flip calculator</a> takes in what you would pay and the shipping as well, and tells you the most you can pay to still make a profit.</p>

<h2 id="snapworth">How SnapWorth estimates resale value</h2>
<p>SnapWorth is an iPhone app. Take a photo of an item and its AI identifies it and estimates what similar items typically resell for: a low-to-high range with a confidence level of High, Medium or Low. Clear photos of tags and logos help it get the identification right, and the confidence level tells you how strongly the photo backs the estimate.</p>
<p>It is an AI estimate. It is not a lookup of live sold listings or market comps, and it is not an appraisal or a guaranteed sale price. Use it the way you would use one of our guides: to decide quickly, at the rack, whether something deserves a closer look. For anything expensive, check recent sales before you set your price.</p>
<p>One scan a day is free, with no account. Each scan comes with a listing draft to copy into a marketplace, and Thrift Flip works out the profit after each marketplace's fee before you buy.</p>
{cta_box("Get a resale range for your own item", "Snap a photo and SnapWorth's AI estimates a resale range for your item and its condition, with a confidence level.", ct)}

<h2 id="guides">Resale value guides by category</h2>
<p>Typical secondhand prices for {len(items)} common finds, by condition, with what raises the price and where each sells best. <a href="/worth">See them all on one page</a>, or <a href="/what-is-it-worth">read how to value an item that is not listed</a>.</p>
{guides}
<p class="disclaimer">Ranges reflect typical US secondhand prices and are a guide, not an appraisal. Actual value varies by demand, timing, and platform fees.</p>

{faq_html}

<div class="related"><h2>More</h2>
<a href="/what-is-it-worth">What is it worth? How to value anything secondhand</a>
<a href="/thrift-flip-calculator">Thrift flip calculator: profit after fees and shipping</a>
<a href="/guess">Guess the price: test your eye on ten real items</a></div>
""" + tail(ct, footer, analytics, bar_sub)


# ── /what-is-it-worth ────────────────────────────────────────────────────────

def what_is_it_worth(style, header, footer, analytics, items, bounds, bar_sub, fees) -> str:
    key = "what-is-it-worth"
    _, ct, _ = PAGES[key]
    by_slug = {it["slug"]: it for it in items}
    missing = [s for s in POPULAR if s not in by_slug]
    if missing:
        raise SystemExit(f"build_topics: POPULAR names guides that do not exist: {missing}")
    popular = "".join(guide_link(by_slug[s], bounds) for s in POPULAR)

    pairs = [
        ("How can I find out what something is worth for free?",
         "Work out the brand and model from its tags and marks, judge its condition, then search "
         "for the same item among sold listings on eBay, Poshmark or Mercari, which is free. The "
         "SnapWorth app also gives one free AI estimate a day from a photo."),
        ("What is the difference between retail price and resale value?",
         "Retail price is what an item cost new in a shop. Resale value is what a used one sells "
         "for now. Most things resell for less than retail, and a few, such as rare colors or "
         "vintage pieces, can sell for more."),
        ("Should I get an appraisal instead?",
         "For jewelry, art, antiques or anything you think may be worth a great deal, yes: ask a "
         "qualified appraiser. Price guides and app estimates, SnapWorth's included, are not "
         "appraisals."),
        ("How do I value something with no brand?",
         "Look for a maker's mark, the material and any sign of age, then compare it with sold "
         "listings for similar items. Expect a lower and wider range than for a branded item, "
         "because buyers cannot search for it by name."),
    ]
    faq_node, faq_html = faq(pairs)
    desc = ("How to value anything secondhand in five steps: identify it from its tags, judge "
            "condition, check sold prices, subtract fees, then check it with a photo.")
    ld = [breadcrumb(key, "What is it worth?"), faq_node]

    return head(key, desc, ld, TOPIC_STYLE, style) + f"""{header(ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › What is it worth?</nav>
<h1>What is it worth? How to value anything secondhand</h1>
<p class="lede">Whether it came out of a closet, an estate sale or a thrift-store rack, a secondhand item is valued the same way: work out exactly what it is, judge its condition, find what the same thing has sold for, and subtract what it costs to sell. Here is each step, and how to do all of it in seconds with a photo.</p>

<nav class="toc" aria-label="On this page"><strong>Five steps</strong><ol>
<li><a href="#identify">Identify the brand and model</a></li>
<li><a href="#condition">Judge the condition honestly</a></li>
<li><a href="#sold">Look up what it has sold for</a></li>
<li><a href="#costs">Subtract what selling costs</a></li>
<li><a href="#photo">Check it with a photo</a></li>
</ol></nav>

<h2 id="identify">1. Identify the brand and model</h2>
<p>Value belongs to a specific item, not a category. "A Patagonia fleece" could be a <a href="/worth/patagonia-better-sweater">Better Sweater</a> or a <a href="/worth/patagonia-synchilla-snap-t">Synchilla Snap-T</a>, and they sell for different prices. So start with what the item tells you about itself:</p>
<ul>
<li><strong>Brand label and care tag.</strong> Between them they usually give the brand, size, material and country of origin. Clothing sold in the US often carries an RN number on the care tag, which identifies the company behind it and can be looked up in the Federal Trade Commission's RN database.</li>
<li><strong>Style codes.</strong> Sneakers carry a style code on the size tag inside the shoe, and on a genuine pair it matches the label on the box. Lululemon prints a style number on the small rip tag inside the garment.</li>
<li><strong>Marks on the base.</strong> Cookware and dishes are often marked underneath. On a Le Creuset pot, the number on the base is its diameter in centimeters, which tells you the size.</li>
<li><strong>Serials and patches.</strong> Coach bags have a creed patch inside, and many have a serial number on it.</li>
<li><strong>Signs of age.</strong> Single-stitch hems on a band T-shirt, a big-E tab on Levi's, or a union-made label on Carhartt each point to an older piece, and older often sells for more.</li>
</ul>
<p>If nothing is legible, a clear photo of the whole item and a reverse image search, such as Google Lens, can narrow it down to a name you can search for.</p>

<h2 id="condition">2. Judge the condition honestly</h2>
<p>Look at the item in good light, the way a buyer will once it arrives. Check:</p>
<ul>
<li>stains, smells and pet hair;</li>
<li>pilling, fading and thinning fabric;</li>
<li>zippers, snaps, buttons and hardware;</li>
<li>soles, heel wear and creasing on shoes;</li>
<li>chips, cracks and missing lids on kitchenware;</li>
<li>whether it works: plug it in and run it.</li>
</ul>
<p>Then pick a tier: deadstock or unworn, like new, good, or worn. Our <a href="/resale-value#condition">resale value page</a> says what each one means. Be strict. Sellers tend to see their own things as a tier better than buyers do, and a buyer is the one who decides.</p>

<h2 id="sold">3. Look up what it has sold for</h2>
<p>Search for the exact item on a large marketplace and filter to sold listings. On eBay that is the Sold items filter; Poshmark and Mercari let you filter a search to sold items too. Keep only the sales that match your model, size and condition, ignore the odd one far above or below the rest, and take the middle. That middle is your item's resale value.</p>
<p>Prices people are asking right now are a weaker guide: anything priced too high stays unsold and keeps showing up. If you find very few sales, widen the search to similar models and price on the cautious side.</p>
<p>For common thrift finds, our guides have already done the looking and give a typical range by condition:</p>
<div class="grid">{popular}</div>
<p><a href="/worth">See all {len(items)} guides</a>.</p>

<h2 id="costs">4. Subtract what selling costs</h2>
<p>A sale price is not what you keep. The marketplace takes a fee: see what <a href="/fees/ebay">eBay</a>, <a href="/fees/poshmark">Poshmark</a>, <a href="/fees/mercari">Mercari</a> and <a href="/fees/depop">Depop</a> take. Shipping can come out too, and on heavy items it adds up: a KitchenAid stand mixer weighs over 20 pounds before it is boxed, so a local pickup can leave you more.</p>
<p>If you are deciding whether to buy something to resell, the sum is simple: the resale price, minus the fee, minus shipping, minus what you pay for it. The <a href="/thrift-flip-calculator">thrift flip calculator</a> does it for you, with the fee rates the SnapWorth app uses, and tells you the most you can pay to still make a profit.</p>

<h2 id="photo">5. Check it with a photo</h2>
<p>At a thrift store you do not have time to do all of that for every item on the rack. That is what SnapWorth is for. Take a photo with the iPhone app and its AI identifies the item and estimates what similar items typically resell for, as a range with a confidence level of High, Medium or Low. Each scan comes with a listing draft, and Thrift Flip works out your profit after the marketplace's fee before you buy.</p>
<p>The estimate is the AI's, not a lookup of live sold listings or market comps, and it is not an appraisal. It is the quick first answer: for anything expensive, check recent sales before you set a price. One scan a day is free, with no account.</p>
{cta_box("What is yours worth?", "Snap a photo and SnapWorth's AI estimates a resale range for your item and its condition, with a confidence level. One scan a day is free.", ct)}

<h2>Train your eye</h2>
<p>The more prices you have seen, the faster you can tell a find from a pass. <a href="/guess">Guess the price</a> shows you ten real secondhand items and how close your guesses come.</p>

{faq_html}

<div class="related"><h2>More</h2>
<a href="/resale-value">Resale value: what it is and what moves it</a>
<a href="/thrift-flip-calculator">Thrift flip calculator: profit after fees and shipping</a>
<a href="/worth">What popular secondhand items resell for</a>
<a href="/guess">Guess the price: test your eye on ten real items</a></div>
""" + tail(ct, footer, analytics, bar_sub)


# ── /thrift-flip-calculator ──────────────────────────────────────────────────

DEFAULTS = dict(paid=Decimal(12), resale=Decimal(40), ship=Decimal(8), mp="ebay")
NO_FEE_KEY = "none"


def calc_options(fees: dict[str, Fee]) -> list[tuple[str, str, Fee, str]]:
    """(key, name, fee, note): every marketplace the app charges a fee on, then none.

    Every marketplace with a rate must have a name, from its fee page; one the
    app adds without a page fails the build here rather than showing a key.
    """
    out = []
    for key, fee in fees.items():
        if not (fee.pct or fee.fixed or fee.flat):
            continue
        meta = build_fees.PUBLISHED.get(key)
        if meta is None:
            raise SystemExit(f"build_topics: the app charges a fee on {key}, which has no "
                             "name in build_fees.PUBLISHED; publish its fee page first")
        note = build_fees.rule(meta["name"], fee) + " " + meta["extra"]
        out.append((key, meta["name"], fee, note))
    out.append((NO_FEE_KEY, "No seller fee (local sale)", Fee(Decimal(0), Decimal(0), None),
                "A local sale for cash has no seller fee, so the only costs are what you paid "
                "and any shipping."))
    return out


def option_attrs(fee: Fee) -> str:
    attrs = f' data-pct="{fee.pct}" data-fixed="{fee.fixed}"'
    if fee.flat:
        attrs += f' data-flat-below="{fee.flat[0]}" data-flat-fee="{fee.flat[1]}"'
    if fee.small:
        attrs += f' data-small-max="{fee.small[0]}" data-small-fixed="{fee.small[1]}"'
    return attrs


CALC_SCRIPT = """<script src="/flip.js"></script>
<script>
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var sel = $("fc-mp");
  if (!sel || !window.SnapFlip) return;
  var F = window.SnapFlip;
  function feeOf() {
    var d = sel.options[sel.selectedIndex].dataset;
    return { pct: parseFloat(d.pct), fixed: parseFloat(d.fixed),
             flatBelow: d.flatBelow ? parseFloat(d.flatBelow) : 0,
             flatFee: d.flatFee ? parseFloat(d.flatFee) : 0,
             smallMax: d.smallMax ? parseFloat(d.smallMax) : 0,
             smallFixed: d.smallFixed ? parseFloat(d.smallFixed) : 0 };
  }
  function render() {
    var fee = feeOf();
    var paid = F.num($("fc-paid").value), resale = F.num($("fc-resale").value);
    var ship = F.num($("fc-ship").value), target = F.num($("fc-target").value);
    var fees = F.feesOn(fee, resale);
    var net = resale - fees - ship - paid;
    var good = net > 0;
    $("fc-out").classList.toggle("is-bad", !good);
    $("fc-verdict").textContent = !(resale > 0)
      ? "Enter the expected resale to see your profit."
      : (good ? "Worth flipping: " + F.money(net) + " profit after fees."
              : "Skip it: " + F.money(net) + " after fees.");
    $("fc-fee").textContent = F.money(fees);
    $("fc-net").textContent = F.money(net);
    $("fc-roi").textContent = paid > 0
      ? (net < 0 ? "\\u2212" : "") + Math.abs(Math.round(net / paid * 100)) + "%" : "\\u2014";
    var max = F.maxPurchase(fee, resale, ship, target);
    $("fc-max").textContent = max === null || max < 0 ? "\\u2014" : F.money(max);
    $("fc-pay").textContent = max === null
      ? "Enter the expected resale to see the most to pay."
      : max < 0
        ? (target > 0 ? "Even a free find won\\u2019t make " + F.money(target) + " at this resale price."
                      : "This resale price doesn\\u2019t cover the fees and shipping.")
        : (target > 0 ? "Pay up to " + F.money(max) + " to make " + F.money(target) + "."
                      : "Pay up to " + F.money(max) + " to break even.");
    $("fc-note").textContent = sel.options[sel.selectedIndex].getAttribute("data-note");
  }
  ["fc-paid", "fc-resale", "fc-ship", "fc-target"].forEach(function (id) {
    $(id).addEventListener("input", render);
  });
  sel.addEventListener("change", render);
  render();
})();
</script>
"""


def flip_calculator(style, header, footer, analytics, items, bounds, bar_sub, fees) -> str:
    key = "thrift-flip-calculator"
    _, ct, _ = PAGES[key]
    e = html.escape
    options = calc_options(fees)
    by_key = {k: (n, f, note) for k, n, f, note in options}
    if DEFAULTS["mp"] not in by_key:
        raise SystemExit(f"build_topics: the default marketplace {DEFAULTS['mp']} has no rate")
    name, fee, note = by_key[DEFAULTS["mp"]]
    paid, resale, ship = DEFAULTS["paid"], DEFAULTS["resale"], DEFAULTS["ship"]
    # The no-script result: the app's rule in Decimal, the same numbers the script prints.
    fee_amt = build_fees.fee_on(fee, resale)
    net = resale - fee_amt - ship - paid
    roi = f"{'−' if net < 0 else ''}{abs(round(net / paid * 100))}%"
    pay = (resale - fee_amt - ship).quantize(Decimal("0.01"), rounding=ROUND_FLOOR)
    opts = "".join(
        f'<option value="{k}"{" selected" if k == DEFAULTS["mp"] else ""}{option_attrs(f)} '
        f'data-note="{e(nt)}">{e(n)}</option>' for k, n, f, nt in options)
    rules = "<ul>" + "".join(
        f'<li>{e(build_fees.rule(n, f))} {e(build_fees.PUBLISHED[k]["extra"])} '
        f'<a href="/fees/{k}">{e(n)} fee calculator</a></li>'
        for k, n, f, _ in options if k != NO_FEE_KEY) + "</ul>"
    # The marketplaces whose fee page says the fee is also charged on shipping.
    on_ship = [n for k, n, *_ in options
               if k != NO_FEE_KEY and build_fees.PUBLISHED[k]["calc_note"]]
    shipped_notes = (f"On a shipped sale, {e(', '.join(on_ship[:-1]) + ' and ' + on_ship[-1] if len(on_ship) > 1 else on_ship[0])} "
                     "also charge their percentage on the shipping the buyer pays, so the "
                     "real fee there is a little higher." if on_ship else "")
    names = ", ".join(n for k, n, *_ in options if k != NO_FEE_KEY)
    desc = (f"Free thrift flip calculator: enter the shop price, expected resale and shipping, "
            f"and see the fee, your profit and the most to pay on {names}.")
    if len(desc) > 165:
        desc = ("Free thrift flip calculator: enter the shop price, expected resale and shipping, "
                "and see the marketplace fee, your profit and the most to pay.")
    ld = [breadcrumb(key, "Thrift flip calculator")]
    verdict = (f"Worth flipping: {money(net)} profit after fees." if net > 0
               else f"Skip it: {money(net)} after fees.")

    return head(key, desc, ld, CALC_STYLE, style) + f"""{header(ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › Thrift flip calculator</nav>
<h1>Thrift flip calculator</h1>
<p class="lede">Enter what the shop wants, what you expect it to resell for and the shipping you will pay. The calculator takes off the marketplace's fee and shows your profit, and the most you can pay and still come out ahead.</p>

<div class="fc" id="fc" role="group" aria-label="Thrift flip calculator">
<div class="fc-grid">
<label class="fc-field"><span>Shop price</span><span class="fc-money"><input id="fc-paid" type="text" inputmode="decimal" value="{paid}" autocomplete="off"></span></label>
<label class="fc-field"><span>Expected resale</span><span class="fc-money"><input id="fc-resale" type="text" inputmode="decimal" value="{resale}" autocomplete="off"></span></label>
<label class="fc-field"><span>Shipping you pay</span><span class="fc-money"><input id="fc-ship" type="text" inputmode="decimal" value="{ship}" autocomplete="off"></span></label>
<label class="fc-field"><span>Target profit (optional)</span><span class="fc-money"><input id="fc-target" type="text" inputmode="decimal" value="" placeholder="0" autocomplete="off"></span></label>
<label class="fc-field wide"><span>Where you'll sell</span><select id="fc-mp">{opts}</select></label>
</div>
<div class="fc-out{'' if net > 0 else ' is-bad'}" id="fc-out">
<p class="fc-verdict" id="fc-verdict" aria-live="polite">{verdict}</p>
<div class="fc-figs">
<div><span>Fee</span><strong id="fc-fee">{money(fee_amt)}</strong></div>
<div class="profit"><span>Profit</span><strong id="fc-net">{money(net)}</strong></div>
<div><span>ROI</span><strong id="fc-roi">{roi}</strong></div>
<div><span>Pay up to</span><strong id="fc-max">{money(pay)}</strong></div>
</div>
<p class="fc-pay" id="fc-pay">Pay up to {money(pay)} to break even.</p>
<p class="fc-note" id="fc-note">{e(note)}</p>
<div class="fc-cta"><p>Not sure what it will resell for? Snap a photo and SnapWorth's AI estimates a resale range, then runs these numbers for you.</p>
<a href="{e(app_store(ct))}">Check it with SnapWorth — free</a></div>
</div>
</div>

<h2>How the math works</h2>
<div class="math">
<p><strong>Profit</strong> = expected resale − marketplace fee − shipping − shop price</p>
<p><strong>ROI</strong> = profit ÷ shop price</p>
<p><strong>Pay up to</strong> = expected resale − marketplace fee − shipping − target profit</p>
</div>
<p>The fee depends only on the resale price, so "pay up to" is exact: pay that much and you make your target, pay less and you make more. It is rounded down to the cent so that paying it never misses the target by a fraction. With no target, it is the price at which you break even.</p>
<p>These are the fee rates the SnapWorth app uses, from the same table:</p>
{rules}
<p>The calculator applies each fee to the sale price only. {shipped_notes} You can type amounts the way you write them: "12,50" and "12.50" both read as twelve dollars fifty.</p>
<p>What the calculator cannot tell you is the number that matters most: what the item will resell for. That is a guess until you check it.</p>

<h2>Where the expected resale comes from</h2>
<p>Use recent sold prices for the same item in the same condition, not what other sellers are asking. Our <a href="/resale-value">guide to resale value</a> explains why, and <a href="/what-is-it-worth">how to value anything secondhand</a> walks through finding them. For {len(items)} common finds, from Levi's 501s to Le Creuset, the <a href="/worth">resale value guides</a> give a typical range by condition. At the rack, SnapWorth's AI gives you an estimated range from a photo; it is an estimate, not a lookup of sold listings, so check recent sales before you pay a lot.</p>

<div class="related"><h2>More</h2>
<a href="/resale-value">Resale value: what it is and what moves it</a>
<a href="/what-is-it-worth">What is it worth? How to value anything secondhand</a>
<a href="/fees/ebay">eBay fee calculator</a>
<a href="/guess">Guess the price: test your eye on ten real items</a></div>
""" + tail(ct, footer, analytics, bar_sub, CALC_SCRIPT)


def build(style: str, header, footer, analytics: str, items: list, bounds,
          bar_sub: str) -> list[tuple[str, pathlib.Path]]:
    """Write the three pages; return (url, file) for the sitemap."""
    fees = app_fees()
    makers = {"resale-value": resale_value, "what-is-it-worth": what_is_it_worth,
              "thrift-flip-calculator": flip_calculator}
    written = []
    for key, (filename, _, _) in PAGES.items():
        path = ROOT / filename
        path.write_text(makers[key](style, header, footer, analytics, items, bounds,
                                    bar_sub, fees), encoding="utf-8")
        written.append((f"{SITE}/{key}", path))
    return written
