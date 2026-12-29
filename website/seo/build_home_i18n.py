"""The homepage in German, Spanish, Romanian, French and Italian: /de, /es, /ro, /fr, /it.

France is the second download market and converts best in the store (82% of
product-page views install), with Germany and Italy close behind, and all of
them landed on an English homepage: the only translated pages were the /worth
guides. Each of these is its own page rather than a translation of index.html,
whose demo, Thrift Flip calculator and mascot tour are English script: what a
visitor needs is the same story in their language — what the app does, three
steps, four real finds by condition, the fee math, the plans, the questions —
and a way into the translated guides.

The words are `HOME` in each worth_locales file, and they make only the claims
the store listing in that language makes (marketing/app_store_listing.<lang>.md):
no price figure (each storefront's tier is in its own currency), the estimate
in dollars with the line under it in the phone's currency, one free scan a day
in every plan mention. The finds' figures are the English guides' own rows.

Every homepage, the English one included, names all six versions with hreflang;
index.html carries the same block by hand, and `check_index` stops the build
when the two differ.

Built by `build_seo.py` (which also writes the sitemap); run that, not this.
"""
from __future__ import annotations

import html
import json

import build_qr
import build_worth_i18n
import guide_hub
from build_worth_i18n import LANGS, ROOT, SITE, locale, money, tier_rows
from campaigns import app_store, smart_banner

# The homepage's Real finds, in its order.
FINDS = ("maison-margiela-replica-sneakers", "coach-leather-handbag",
         "levis-501-vintage", "stone-island-hoodie")

# The guides a visitor is offered below the plans: the deepest English guides,
# whose translations exist in every locale.
POPULAR = ("levis-501-vintage", "north-face-nuptse-700", "coach-leather-handbag",
           "air-jordan-1", "adidas-samba", "le-creuset-dutch-oven",
           "dr-martens-1460-boots", "kitchenaid-stand-mixer")

NAMES = {"en": "English", "de": "Deutsch", "es": "Español", "ro": "Română",
         "fr": "Français", "it": "Italiano"}


def home_url(lang: str) -> str:
    return f"{SITE}/" if lang == "en" else f"{SITE}/{lang}"


def alternates() -> str:
    """hreflang for the homepages: English, every locale and x-default (English)."""
    links = [f'<link rel="alternate" hreflang="en" href="{home_url("en")}">']
    links += [f'<link rel="alternate" hreflang="{l}" href="{home_url(l)}">' for l in LANGS]
    links.append(f'<link rel="alternate" hreflang="x-default" href="{home_url("en")}">')
    return "\n".join(links) + "\n"


def switcher(current: str) -> str:
    parts = []
    for l in ("en", *LANGS):
        href = "/" if l == "en" else f"/{l}"
        if l == current:
            parts.append(f'<strong lang="{l}">{NAMES[l]}</strong>')
        else:
            parts.append(f'<a href="{href}" lang="{l}" hreflang="{l}" '
                         f'style="display:inline;margin-right:0">{NAMES[l]}</a>')
    return '<p class="langs" style="margin-top:10px">' + " · ".join(parts) + "</p>"


HOME_STYLE = """
.hh{padding:28px 0 8px;}
.hh .kicker{font-size:12.5px;font-weight:700;letter-spacing:.8px;text-transform:uppercase;color:var(--terra-text);margin:0 0 10px;}
.hh h1{font-size:44px;line-height:1.08;margin:0 0 14px;}
.hh .lede{max-width:640px;}
.hh-cta{display:flex;flex-wrap:wrap;align-items:center;gap:14px;margin:20px 0 8px;}
.hh-cta a.btn{display:inline-block;background:var(--terra-fill);color:#fff;text-decoration:none;font-weight:700;font-size:17px;padding:13px 22px;border-radius:14px;}
.hh-note{font-size:14px;color:var(--warm-gray);margin:0;}
.hh-honest{font-size:13.5px;color:var(--text-muted);margin:6px 0 0;}
.hh .pc-qr{max-width:440px;}
.steps{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px;margin:14px 0 8px;padding:0;list-style:none;counter-reset:s;}
.steps li{background:var(--card);border-radius:16px;padding:16px 18px;counter-increment:s;}
.steps li::before{content:"0" counter(s);display:block;font-family:'Fraunces',serif;font-weight:700;font-size:22px;color:var(--terra-text);margin-bottom:4px;}
.steps h3,.feats h3{font-size:17px;margin:0 0 6px;}
.steps p,.feats p{margin:0;font-size:15px;}
.finds{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;margin:14px 0 8px;}
.find{background:var(--surface);border:1px solid var(--border);border-radius:16px;padding:14px 16px;}
.find-top{display:flex;align-items:center;gap:12px;margin-bottom:8px;}
.find-top img{flex:none;width:64px;height:64px;border-radius:10px;object-fit:cover;}
.find-top h3{font-size:17px;margin:0;line-height:1.3;}
.find-top .r{display:block;font-family:'Fraunces',serif;font-weight:700;font-size:20px;color:var(--ink);}
.find table{width:100%;margin:0 0 8px;font-size:15px;}
.find td{padding:7px 4px;}
.find td.val{text-align:right;white-space:nowrap;}
.find .bar{display:none;}
.find a.more{font-weight:700;font-size:15px;}
.credits{font-size:13px;color:var(--text-muted);}
.feats{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;margin:14px 0 8px;}
.feats div{background:var(--card);border-radius:16px;padding:16px 18px;}
.plans{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px;margin:14px 0 6px;}
.plans div{background:var(--surface);border:1px solid var(--border);border-radius:16px;padding:16px 18px;}
.plans h3{font-size:20px;margin:0 0 8px;}
.plans ul{margin:0 0 0 18px;font-size:15px;}
.plans .pro{border-color:var(--terra-text);}
@media(max-width:700px){.hh h1{font-size:34px;}.steps,.finds,.feats,.plans{grid-template-columns:1fr;}.hh-cta a.btn{display:block;text-align:center;width:100%;}}
"""


def find_card(loc, item, bounds, photos) -> str:
    e = html.escape
    t = loc.ITEMS[item["slug"]]
    h = loc.HOME
    if len(t["conditions"]) != len(item["conditions"]):
        raise ValueError(f"{loc.LANG}/{item['slug']}: condition labels and rows differ")
    rows = tier_rows([(label, v) for label, (_, v) in zip(t["conditions"], item["conditions"])])
    pic = (f'<img src="/finds/{item["slug"]}-thumb.webp" width="64" height="64" loading="lazy" '
           f'decoding="async" alt="">' if item["slug"] in photos else "")
    return (f'<div class="find"><div class="find-top">{pic}<h3>{e(t["name"])}'
            f'<span class="r">{money(*bounds(item))}</span></h3></div>'
            f'<table class="tiers" aria-label="{e(t["name"])}">{rows}</table>'
            f'<a class="more" href="/{loc.LANG}/worth/{item["slug"]}">{e(h["guide_link"])} →</a></div>')


def page_html(loc, items, bounds, style, analytics, year, photos) -> str:
    e = html.escape
    c, h = loc.CHROME, loc.HOME
    url = home_url(loc.LANG)
    ct = f"home_{loc.LANG}"
    by_slug = {it["slug"]: it for it in items}
    if len(h["title"]) > 60:
        raise SystemExit(f"build_home_i18n: the {loc.LANG} title is {len(h['title'])} characters, over 60")

    finds = "".join(find_card(loc, by_slug[s], bounds, photos) for s in FINDS)
    credited = {s: loc.ITEMS[s]["name"] for s in FINDS
                if s in photos and photos[s].get("source") != "owner"}
    credits = guide_hub.credits(c, credited, {s: photos[s] for s in credited}) if credited else ""
    steps = "".join(f"<li><h3>{e(a)}</h3><p>{e(b)}</p></li>" for a, b in h["steps"])
    feats = "".join(f"<div><h3>{e(a)}</h3><p>{e(b)}</p></div>" for a, b in h["features"])
    free = "".join(f"<li>{e(x)}</li>" for x in h["free_items"])
    pro = "".join(f"<li>{e(x)}</li>" for x in h["pro_items"])
    faqs = "".join(f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>" for q, a in h["faqs"])
    guides = "".join(f'<a href="/{loc.LANG}/worth/{s}">{e(loc.ITEMS[s]["name"])} '
                     f'<span>{money(*bounds(by_slug[s]))}</span></a>' for s in POPULAR)

    ld = {"@context": "https://schema.org", "@graph": [
        {"@type": "WebPage", "@id": url, "url": url, "name": h["title"],
         "description": h["desc"], "inLanguage": loc.LANG},
        {"@type": "MobileApplication", "name": "SnapWorth", "operatingSystem": "iOS",
         "applicationCategory": "ShoppingApplication", "inLanguage": loc.LANG,
         "url": url,
         # The download is free, as on index.html's node. Google's app markup
         # names `offers` as required, so a node without it is reported as an
         # invalid item in Search Console.
         "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}},
        {"@type": "FAQPage", "inLanguage": loc.LANG, "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
            for q, a in h["faqs"]]},
    ]}

    return f"""<!doctype html><html lang="{loc.LANG}"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{smart_banner(f'banner_home_{loc.LANG}', url)}<title>{e(h['title'])}</title>
<meta name="description" content="{e(h['desc'])}">
<link rel="canonical" href="{url}">
{alternates()}<meta property="og:type" content="website"><meta property="og:title" content="{e(h['title'])}">
<meta property="og:description" content="{e(h['desc'])}"><meta property="og:url" content="{url}">
<meta property="og:locale" content="{loc.OG_LOCALE}">
<meta property="og:image" content="{SITE}/og-image.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(h['title'])}"><meta name="twitter:description" content="{e(h['desc'])}">
<meta name="twitter:image" content="{SITE}/og-image.png">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<style>{style}{build_worth_i18n.GUIDE_STYLE}{HOME_STYLE}</style>
<script type="application/ld+json">{json.dumps(ld, ensure_ascii=False)}</script>
</head><body>
{build_worth_i18n.header(loc, ct)}
<main><div class="wrap">
<section class="hh">
<p class="kicker">{e(h['kicker'])}</p>
<h1>{e(h['h1'])}</h1>
<p class="lede">{e(h['lede'])}</p>
<div class="hh-cta"><a class="btn" href="{e(app_store(ct))}">{e(c['cta_button'])}</a></div>
<p class="hh-note">{e(h['note'])}</p>
<p class="hh-honest">{e(h['honest'])}</p>
<div class="pc-qr">{build_qr.svg("site", c["qr_alt"])}<p><strong>{e(c["qr_h"])}</strong>{e(c["qr_p"])}</p></div>
</section>
<h2>{e(h['steps_h'])}</h2>
<ol class="steps">{steps}</ol>
<h2>{e(h['finds_h'])}</h2>
<p>{e(h['finds_p'])}</p>
<div class="finds">{finds}</div>
<p class="disclaimer">{e(h['finds_note'])}</p>
{credits}
<h2>{e(h['flip_h'])}</h2>
<p>{e(h['flip_p'])}</p>
<p>{e(h['flip_local'])}</p>
<p><a href="/thrift-flip-calculator" hreflang="en">{e(h['flip_link'])}</a></p>
<h2>{e(h['features_h'])}</h2>
<div class="feats">{feats}</div>
<h2>{e(h['pricing_h'])}</h2>
<div class="plans"><div><h3>{e(h['free_h'])}</h3><ul>{free}</ul></div><div class="pro"><h3>{e(h['pro_h'])}</h3><ul>{pro}</ul></div></div>
<p class="disclaimer">{e(h['pricing_note'])}</p>
<h2>{e(c['faq_h'])}</h2>
{faqs}
<h2>{e(h['guides_h'])}</h2>
<p>{e(h['guides_p'])}</p>
<div class="grid">{guides}</div>
<p><a href="/{loc.LANG}/worth" style="color:var(--terra-text);font-weight:700">{e(c['all'])}</a></p>
<div class="cta"><h3>{e(h['end_h'])}</h3><p>{e(h['end_p'])}</p><a href="{e(app_store(ct))}">{e(c['cta_button'])}</a></div>
</div></main>
<footer class="site"><div class="wrap">
<a href="/{loc.LANG}/worth">{e(c['hub'])}</a><a href="/support">Support</a>
<a href="https://api.snapworth.eu/privacy">{e(c['privacy'])}</a>
{switcher(loc.LANG)}
<div style="margin-top:12px">© {year} SnapWorth</div>
</div></footer>
{build_worth_i18n.mobile_bar(ct, c['get_app'], c['bar_sub'])}
{analytics}</body></html>"""


def check_index() -> None:
    """index.html is hand-written: refuse to build while its hreflang block differs from ours."""
    if alternates() not in (ROOT / "index.html").read_text(encoding="utf-8"):
        raise SystemExit("index.html: its hreflang links must be exactly build_home_i18n.alternates():\n"
                         + alternates())


def build(items, bounds, style, analytics, year, photos):
    """Write /<lang>/index.html for every locale; return (url, path) pairs for the sitemap."""
    check_index()
    pages = []
    for lang in LANGS:
        loc = locale(lang)
        out = ROOT / lang / "index.html"
        out.write_text(page_html(loc, items, bounds, style, analytics, year, photos), encoding="utf-8")
        pages.append((home_url(lang), out))
    return pages
