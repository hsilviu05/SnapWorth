#!/usr/bin/env python3
"""Generate the /worth guides in German, Spanish, Romanian, French and Italian: /<lang>/worth/<slug>.

The app and its store listing speak these languages; the site spoke English
only, so a search in German for what a Le Creuset is worth could not find us.
Fewer sites answer those searches in those languages than in English.

**The figures are the English guide's own.** Every range comes from
`build_seo.condition_bounds` and the item's condition table, in dollars, the
way the app shows an estimate (ios/Localization/README.md, "Money"): the
valuation is in US prices whatever the reader's country, and the page says so
rather than converting. A conversion at build time would be a rate frozen into
a committed page, and would read as a local market price, which it is not.
Only the words come from the locale files in `worth_locales/`.

**Marketplaces are the reader's.** Each locale names the marketplaces people
there actually sell on (Kleinanzeigen, Wallapop, OLX, Leboncoin, Subito, Vinted) ahead of the
item's own list, from which the US-only ones are dropped. The /fees pages are
not linked: their rates are the US sites'.

Built by `build_seo.py` (which also writes the sitemap); run that, not this.
"""
from __future__ import annotations

import html
import importlib
import json
import pathlib
import re

import build_qr
import guide_hub
from campaigns import app_store, smart_banner

ROOT = pathlib.Path(__file__).resolve().parents[1]          # website/
SITE = "https://www.snapworth.eu"
LANGS = ("de", "es", "ro", "fr", "it")

# Marketplaces in an item's English list that a reader in Germany, Spain,
# Romania, France or Italy cannot sell on.
US_ONLY = {"Poshmark", "Mercari", "Craigslist", "OfferUp"}


def locale(lang: str):
    return importlib.import_module(f"worth_locales.{lang}")


def deep(lang: str):
    """A locale's long-form guide sections and extra FAQs, or None before it has any.

    `worth_locales/sections_<lang>.py` holds SECTIONS[slug] and FAQS[slug] in
    guide_sections' shapes, translated from the English guide and with "where
    to sell" written for that country's marketplaces. A guide without them
    stays the short translated page.
    """
    try:
        return importlib.import_module(f"worth_locales.sections_{lang}")
    except ModuleNotFoundError:
        return None


def sections_html(sections) -> str:
    """Long-form sections: each an h2 with paragraphs, an optional list, then an
    optional two-column table whose first row is its header."""
    e = html.escape
    out = []
    for sec in sections:
        part = [f"<h2>{e(sec['h2'])}</h2>"]
        part += [f"<p>{e(para)}</p>" for para in sec.get("paras", [])]
        if sec.get("bullets"):
            part.append("<ul>" + "".join(f"<li>{e(b)}</li>" for b in sec["bullets"]) + "</ul>")
        if sec.get("table"):
            head, *body = sec["table"]
            part.append(f"<table class='sec'><thead><tr><th>{e(head[0])}</th><th style=\"text-align:right\">{e(head[1])}</th></tr></thead><tbody>"
                        + "".join(f"<tr><td>{e(a)}</td><td class='val'>{e(b)}</td></tr>" for a, b in body)
                        + "</tbody></table>")
        out.append("\n".join(part))
    return "\n\n".join(out) + ("\n" if out else "")


def alternates(path: str) -> str:
    """hreflang links for a /worth page: English plus every locale, and x-default.

    `path` is the English path, "/worth" or "/worth/<slug>". Every version
    names all the others and itself, as Google asks.
    """
    links = [f'<link rel="alternate" hreflang="en" href="{SITE}{path}">']
    links += [f'<link rel="alternate" hreflang="{l}" href="{SITE}/{l}{path}">' for l in LANGS]
    links.append(f'<link rel="alternate" hreflang="x-default" href="{SITE}{path}">')
    return "\n".join(links) + "\n"


def switcher(path: str, current: str) -> str:
    names = {"en": "English", "de": "Deutsch", "es": "Español", "ro": "Română",
             "fr": "Français", "it": "Italiano"}
    parts = []
    for l in ("en", *LANGS):
        href = path if l == "en" else f"/{l}{path}"
        if l == current:
            parts.append(f'<strong lang="{l}">{names[l]}</strong>')
        else:
            parts.append(f'<a href="{href}" lang="{l}" hreflang="{l}" style="display:inline;margin-right:0">{names[l]}</a>')
    return '<p class="langs" style="margin-top:10px">' + " · ".join(parts) + "</p>"


def platforms(item, loc) -> list[str]:
    seen, out = set(), []
    for p in [*loc.LOCAL_PLATFORMS, *item["platforms"]]:
        if p in US_ONLY or p in seen:
            continue
        seen.add(p)
        out.append(p)
    return out[:5]


def money(low: int, high: int) -> str:
    return f"${low:,}–${high:,}"


# What a search result shows of a title before cutting it, as build_seo.py's
# English titles assume.
TITLE_MAX = 60


def guide_title(loc, t, rng):
    """The guide's question with its range, as the English title carries it.

    Search Console showed the English guides clicked on 0.5% of impressions
    while the title asked a question and kept the answer behind the click;
    the range in the link fixed that, and the translations asked the same
    question without it. Most localized questions already run 45-60
    characters, so the range rides on the question only where the two fit;
    otherwise the shorter "<name>: <resale value> <range>" (`title_short`),
    and the bare "<name>: <range>" (`title_bare`) only for a name too long
    even for that.
    The figure is `money(*bounds(item))`, the page's own headline range.
    """
    for title in (f"{t['title']} {rng}",
                  loc.CHROME["title_short"].format(name=t["name"], range=rng)):
        if len(title) <= TITLE_MAX:
            return title
    return loc.CHROME["title_bare"].format(name=t["name"], range=rng)


def header(loc, ct):
    c = loc.CHROME
    return (f'<header class="site"><div class="wrap">'
            f'<a class="logo" href="/{loc.LANG}"><img src="/logo-84.webp" width="28" height="28" alt="">SnapWorth</a>'
            f'<a class="nav-cta" href="{html.escape(app_store(ct))}">{html.escape(c["get_app"])}</a>'
            f'</div></header>')


def footer(loc, path, year):
    c = loc.CHROME
    return ('<footer class="site"><div class="wrap">'
            f'<a href="/{loc.LANG}">{html.escape(c["home"])}</a>'
            f'<a href="/{loc.LANG}/worth">{html.escape(c["hub"])}</a>'
            f'<a href="/support">Support</a>'
            f'<a href="https://api.snapworth.eu/privacy">{html.escape(c["privacy"])}</a>'
            + switcher(path, loc.LANG) +
            f'<div style="margin-top:12px">© {year} SnapWorth</div>'
            '</div></footer>')


def cta(loc, ct):
    c = loc.CHROME
    return (f'<div class="cta"><h3>{html.escape(c["cta_h"])}</h3>'
            f'<p>{html.escape(c["cta_p"])}</p>'
            f'<a href="{html.escape(app_store(ct))}">{html.escape(c["cta_button"])}</a></div>')


def quick_cta(ct, label):
    """The download button under the headline range.

    The closing CTA sits below the table, the factors and the platform list,
    so a reader who came from search for the number got it in the range box
    and left: 89% of visits were one page. This puts the next step beside the
    answer, where that reader already is.
    """
    return (f'<p class="quick-cta"><a href="{html.escape(app_store(ct))}">'
            f'{html.escape(label)}</a></p>')


def _high(v):
    nums = [int(n.replace(",", "")) for n in re.findall(r"\d[\d,]*\d|\d", v)]
    return max(nums) if nums else 0


def tier_rows(pairs):
    """The by-condition table's rows, each value with a bar scaled to the top tier.

    The bar is drawn from the row's own figures, so it shows exactly what the
    number beside it says: how far a worn one falls from a like-new one.
    """
    e = html.escape
    top = max((_high(v) for _, v in pairs), default=0) or 1
    return "".join(
        f"<tr><td>{e(label)}</td><td class='val'><span class='bar' aria-hidden='true'>"
        f"<i style='width:{max(12, round(_high(v) * 100 / top))}%'></i></span>{e(v)}</td></tr>"
        for label, v in pairs)


# For the guides alone (not in STYLE, which /fees and /guess share). The QR code
# shows only where a phone camera is the way across, a wide screen with a mouse:
# the button above it opens the App Store, which cannot install the app there.
GUIDE_STYLE = """
.pc-qr{display:none;}
@media(min-width:1024px) and (hover:hover) and (pointer:fine){.pc-qr{display:flex;align-items:center;gap:16px;border-top:1px solid var(--border);margin-top:18px;padding-top:18px;}}
.pc-qr .qr{flex:none;display:block;border-radius:12px;box-shadow:0 0 0 1px var(--border);}
.pc-qr p{margin:0;font-size:13px;line-height:1.5;color:var(--warm-gray);animation:none;}
.pc-qr strong{display:block;margin-bottom:3px;font-size:15px;line-height:1.35;color:var(--ink);}
/* A section's table can hold words beside the figures, which must wrap on a phone. */
@media(max-width:600px){table.sec td.val{white-space:normal;}}
"""


def price_card(kicker, range_text, ct, cta_label, text):
    """The answer a searcher came for, and the next step, in one card under the h1."""
    e = html.escape
    return (f'<div class="price-card"><div class="pc-kicker">{e(kicker)}</div>'
            f'<div class="range">{e(range_text)}</div>{quick_cta(ct, cta_label)}'
            f'<div class="pc-qr">{build_qr.svg("guide", text["qr_alt"])}'
            f'<p><strong>{e(text["qr_h"])}</strong>{e(text["qr_p"])}</p></div></div>')


def basis(kind, text):
    """What a guide's prices rest on, after its disclaimer; nothing for a guide not checked."""
    return f' {html.escape(text["checked"])} {html.escape(text["basis_" + kind])}' if kind else ""


def hero(text_html, photo_html=""):
    cls = "hero has-photo" if photo_html else "hero"
    return f'<div class="{cls}"><div class="hero-text">{text_html}</div>{photo_html}</div>'


def mobile_bar(ct, label, sub):
    """A download bar pinned to the bottom on phones, like the homepage's.

    The header's "Get the app" scrolls away within a screen. Hidden at 768px
    and up, where the header is in view for longer and there is no thumb reach
    to design for. No script: unlike the homepage there is no hero button for
    it to give way to.
    """
    e = html.escape
    # Placed after the footer: the spacer keeps the bar off its last line. The
    # bottom padding it stands in for would have landed on every page sharing
    # the stylesheet, /guess included.
    return (f'<div class="mbar-space"></div><div class="mbar"><span class="mbar-txt"><strong>SnapWorth</strong>'
            f'<span>{e(sub)}</span></span>'
            f'<a href="{e(app_store(ct))}">{e(label)}</a></div>')


def head(loc, title, desc, url, path, og_type, ld, style):
    e = html.escape
    return f"""<!doctype html><html lang="{loc.LANG}"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{smart_banner(f'banner_worth_{loc.LANG}', url)}<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">
{alternates(path)}<meta property="og:type" content="{og_type}"><meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{url}">
<meta property="og:locale" content="{loc.OG_LOCALE}">
<meta property="og:image" content="{SITE}/og-image.png">
<meta property="og:image:width" content="1200"><meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}"><meta name="twitter:description" content="{e(desc)}">
<meta name="twitter:image" content="{SITE}/og-image.png">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<style>{style}</style>
<script type="application/ld+json">{json.dumps(ld, ensure_ascii=False)}</script>
</head><body>"""


def page_html(loc, item, related, bounds, style, analytics, year, price_basis):
    e = html.escape
    c = loc.CHROME
    t = loc.ITEMS[item["slug"]]
    low, high = bounds(item)
    path = f"/worth/{item['slug']}"
    url = f"{SITE}/{loc.LANG}{path}"
    ct = f"worth_{loc.LANG}_{item['slug']}"
    desc = c["desc"].format(name=t["name"], range=money(low, high))
    title = guide_title(loc, t, money(low, high))

    # The labels are translated; the figures beside them are the English
    # table's, row for row.
    if len(t["conditions"]) != len(item["conditions"]):
        raise ValueError(f"{loc.LANG}/{item['slug']}: {len(t['conditions'])} condition "
                         f"labels for {len(item['conditions'])} rows")
    rows = tier_rows([(label, v) for label, (_, v) in zip(t["conditions"], item["conditions"])])
    factors = "".join(f"<li>{e(f)}</li>" for f in t["factors"])
    plats = "".join(f"<li>{e(p)}</li>" for p in platforms(item, loc))
    extra = deep(loc.LANG)
    faqs = list(t["faqs"]) + (extra.FAQS.get(item["slug"], []) if extra else [])
    long_form = sections_html(extra.SECTIONS.get(item["slug"], [])) if extra else ""
    faqs_html = "".join(f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>" for q, a in faqs)
    related_html = "".join(
        f'<a href="/{loc.LANG}/worth/{r["slug"]}">{e(loc.ITEMS[r["slug"]]["name"])} '
        f'<span>{money(*bounds(r))}</span></a>' for r in related)

    ld = {"@context": "https://schema.org", "@graph": [
        {"@type": "FAQPage", "inLanguage": loc.LANG, "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}}
            for q, a in faqs]},
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": c["home"], "item": f"{SITE}/{loc.LANG}"},
            {"@type": "ListItem", "position": 2, "name": c["hub"], "item": f"{SITE}/{loc.LANG}/worth"},
            {"@type": "ListItem", "position": 3, "name": t["name"], "item": url}]},
    ]}

    return head(loc, title, desc, url, path, "article", ld, style + GUIDE_STYLE) + f"""
{header(loc, ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="{e(c['breadcrumb'])}"><a href="/{loc.LANG}">{e(c['home'])}</a> › <a href="/{loc.LANG}/worth">{e(c['hub'])}</a> › {e(t['name'])}</nav>
{hero(f"<h1>{e(t['h1'])}</h1><p class='lede'>{e(t['intro'])}</p>" + price_card(c['by_condition'], money(low, high), ct, c['quick_cta'], c))}

<h2>{e(c['by_condition'])}</h2>
<table><thead><tr><th>{e(c['th_condition'])}</th><th style="text-align:right">{e(c['th_resale'])}</th></tr></thead>
<tbody>{rows}</tbody></table>
<p class="disclaimer">{e(c['disclaimer'])}{basis(price_basis.get(item["slug"]), c)}</p>

<h2>{e(c['factors_h'])}</h2>
<ul>{factors}</ul>

<h2>{e(c['platforms_h'])}</h2>
<ul>{plats}</ul>

{long_form}
{cta(loc, ct)}

<h2>{e(c['faq_h'])}</h2>
{faqs_html}

<div class="related"><h2>{e(c['related_h'])}</h2>{related_html}
<a href="/guess">{e(c['guess'])}</a>
<a href="/{loc.LANG}/worth" style="color:var(--terra-text);font-weight:700;margin-top:8px">{e(c['all'])}</a></div>
</div></main>
{footer(loc, path, year)}
{mobile_bar(ct, c['get_app'], c['bar_sub'])}
{analytics}</body></html>"""


def hub_html(loc, items, bounds, style, analytics, year, photos):
    e = html.escape
    c = loc.CHROME
    url = f"{SITE}/{loc.LANG}/worth"
    ct = f"worth_{loc.LANG}_hub"
    names = {it["slug"]: loc.ITEMS[it["slug"]]["name"] for it in items}
    prices = {it["slug"]: money(*bounds(it)) for it in items}
    blocks = guide_hub.cards(items, loc.CATEGORIES, names, prices, f"/{loc.LANG}/worth", photos)
    ld = {"@context": "https://schema.org", "@graph": [
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": c["home"], "item": f"{SITE}/{loc.LANG}"},
            {"@type": "ListItem", "position": 2, "name": c["hub"], "item": url}]},
        {"@type": "ItemList", "name": c["hub"], "numberOfItems": len(items), "itemListElement": [
            {"@type": "ListItem", "position": n, "name": loc.ITEMS[it["slug"]]["name"],
             "url": f"{url}/{it['slug']}"} for n, it in enumerate(items, start=1)]},
    ]}
    return head(loc, c["hub_title"], c["hub_desc"], url, "/worth", "website", ld, style + guide_hub.STYLE).replace("</head>", guide_hub.NOSCRIPT + "</head>") + f"""
{header(loc, ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="{e(c['breadcrumb'])}"><a href="/{loc.LANG}">{e(c['home'])}</a> › {e(c['hub'])}</nav>
<h1>{e(c['hub_h1'])}</h1>
<p class="lede">{e(c['hub_lede'])}</p>
<p class="disclaimer">{e(c['disclaimer'])}</p>
{guide_hub.search(c)}
{guide_hub.empty(c, ct)}
{blocks}
{guide_hub.credits(c, names, photos)}
{cta(loc, ct)}
</div></main>
{footer(loc, "/worth", year)}
{mobile_bar(ct, c['get_app'], c['bar_sub'])}
{guide_hub.SCRIPT}
{analytics}</body></html>"""


def build(items, bounds, style, analytics, year, photos, price_basis):
    """Write every locale's guides and hub; return (url, path) pairs for the sitemap."""
    pages = []
    for lang in LANGS:
        loc = locale(lang)
        missing = {it["slug"] for it in items} - set(loc.ITEMS)
        if missing:
            raise ValueError(f"worth_locales/{lang}.py has no translation for {sorted(missing)}")
        out = ROOT / lang / "worth"
        out.mkdir(parents=True, exist_ok=True)
        hub = out / "index.html"
        hub.write_text(hub_html(loc, items, bounds, style, analytics, year, photos),
                       encoding="utf-8")
        pages.append((f"{SITE}/{lang}/worth", hub))
        for i, item in enumerate(items):
            related = [items[(i + k) % len(items)] for k in (1, 2, 3, 4)]
            path = out / f"{item['slug']}.html"
            path.write_text(page_html(loc, item, related, bounds, style, analytics,
                                      year, price_basis), encoding="utf-8")
            pages.append((f"{SITE}/{lang}/worth/{item['slug']}", path))
    return pages
