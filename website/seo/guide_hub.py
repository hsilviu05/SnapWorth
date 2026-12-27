"""The /worth hubs' cards and search box, shared by English and the translations.

build_seo.py builds the English hub and build_worth_i18n.py the others; what
differs is words, so each passes its own strings and this holds the rest.

The page is complete without JavaScript: every card is in the HTML, the box is
hidden by a <noscript> style, and the script only hides cards that don't match.
"""
from __future__ import annotations

import html

from campaigns import app_store

STYLE = """
.cat h2{animation:none;}
.grid .gc{display:flex;align-items:center;gap:14px;padding:12px 16px 12px 12px;transition:border-color .18s ease;}
.grid .gc:hover{border-color:var(--terra-text);}
.gc img,.gc .gc-ph{flex:0 0 64px;width:64px;height:64px;border-radius:10px;}
.gc img{display:block;object-fit:cover;background:var(--surface);}
.grid .gc .gc-ph{display:grid;place-items:center;margin:0;background:var(--surface);border:1px solid var(--border);color:var(--warm-gray);}
.gc-ph svg{width:30px;height:30px;fill:none;stroke:currentColor;stroke-width:1.5;stroke-linecap:round;stroke-linejoin:round;opacity:.8;}
.grid .gc .gc-txt{min-width:0;margin:0;font-size:inherit;font-weight:600;line-height:1.35;color:var(--ink);overflow-wrap:break-word;}
.grid .gc .gc-name{display:block;margin:0;font-size:16px;font-weight:600;color:var(--ink);}
.grid .gc .gc-price{margin-top:2px;}
.hub-search{margin:26px 0 0;}
.hub-search label{display:block;font-weight:600;margin-bottom:8px;}
.hub-search input{width:100%;font:inherit;color:var(--ink);background:var(--surface);border:1px solid var(--text-muted);border-radius:14px;padding:12px 16px;-webkit-appearance:none;appearance:none;}
.hub-search input::placeholder{color:var(--text-muted);opacity:1;}
.hub-search input:focus-visible{outline:2px solid var(--terra-text);outline-offset:2px;}
.hub-count{min-height:23px;margin:8px 0 0;font-size:14px;color:var(--warm-gray);animation:none;}
.hub-count.is-none{opacity:0;}/* the card below says it on screen; this one is for screen readers */
.hub-search~.cat:not(.cat~.cat) h2{margin-top:12px;}
.hub-none{background:var(--card);border:1px solid var(--border);border-radius:20px;padding:24px;margin:20px 0;}
.hub-none h2{font-size:22px;margin:0 0 8px;}
.hub-none .quick-cta{margin-bottom:0;}
.hub-none h2,.hub-none p{animation:none;}
.credits{font-size:12px;line-height:1.7;color:var(--warm-gray);margin:28px 0 0;}
.credits a{color:var(--warm-gray);}
[hidden],.grid .gc[hidden]{display:none;}
"""

NOSCRIPT = "<noscript><style>.hub-search{display:none}</style></noscript>"

# One line drawing per category, for a guide with no photo of its own.
ICONS = {
    "Accessories": '<circle cx="6.5" cy="14" r="3.5"/><circle cx="17.5" cy="14" r="3.5"/><path d="M10 13.2q2-1.4 4 0M3 13.5 5.5 7M21 13.5 18.5 7"/>',
    "Bags": '<path d="M5 9h14l1.2 11H3.8z"/><path d="M8.5 9V7.5a3.5 3.5 0 0 1 7 0V9"/>',
    "Clothing": '<path d="M9 4 3.5 7l2 4.5L8 10.5V20h8v-9.5l2.5 1 2-4.5L15 4q-3 3-6 0z"/>',
    "Home": '<path d="M5 10h14v6.5a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3zM3 12h2M19 12h2M4.5 10q1-3 7.5-3t7.5 3M12 7V5"/>',
    "Shoes": '<path d="M3 7.5q2.5 2 5.5 0l4.5 4.5q2 1.7 5 2.2 3 .5 3 3.3H3zM3 15h18M10.5 11.5l1.5-1.5M12.5 13.3l1.4-1.5"/>',
}

# Matching is by substring, every word typed, against the card's name, its
# category and its slug: the slug is the English name, which is what a reader
# of a translated hub types for "dutch oven". Accents, case and apostrophes
# don't count, and a hyphenated word also matches written as one ("tshirt").
SCRIPT = """<script>
(function () {
  var box = document.getElementById('guide-q');
  var count = document.getElementById('guide-count'), none = document.getElementById('guide-none');
  function plain(s) {
    return s.normalize('NFD').replace(/[\\u0300-\\u036f'\\u2019]/g, '').toLowerCase();
  }
  function words(s) { return plain(s).replace(/[^a-z0-9]+/g, ' ').trim(); }
  var cats = [].map.call(document.querySelectorAll('.cat'), function (cat) {
    var name = cat.querySelector('h2').textContent;
    return { el: cat, cards: [].map.call(cat.querySelectorAll('.gc'), function (a) {
      var label = a.querySelector('.gc-name').textContent + ' ' + name;
      return { el: a, text: words(label + ' ' + a.pathname.split('/').pop()) + ' ' + plain(label).replace(/-/g, '') };
    }) };
  });
  function filter() {
    var typed = words(box.value), tokens = typed ? typed.split(' ') : [], shown = 0, total = 0;
    // Only punctuation, or a script no guide is written in: nothing matches.
    var nothing = !typed && box.value.trim() !== '';
    cats.forEach(function (cat) {
      var any = false;
      cat.cards.forEach(function (card) {
        var on = !nothing && tokens.every(function (t) { return card.text.indexOf(t) > -1; });
        card.el.hidden = !on;
        total++;
        if (on) { any = true; shown++; }
      });
      cat.el.hidden = !any;
    });
    none.hidden = shown > 0;
    count.classList.toggle('is-none', !shown);
    count.textContent = shown === 0 ? none.querySelector('h2').textContent
      : shown === total && !typed ? '' : count.dataset.text.replace('{n}', shown).replace('{total}', total);
  }
  box.addEventListener('input', filter);
  box.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && box.value) { box.value = ''; filter(); }
  });
  box.form.addEventListener('submit', function (e) {
    e.preventDefault();
    // Puts the phone keyboard away; with a real keyboard, focus stays put.
    if (matchMedia('(pointer: coarse)').matches) box.blur();
  });
  // A browser restores the typed text on reload or Back, without an input event.
  filter();
  window.addEventListener('pageshow', filter);
})();
</script>"""


def search(text: dict) -> str:
    e = html.escape
    return (f'<form class="hub-search" role="search"><label for="guide-q">{e(text["search_label"])}</label>'
            f'<input id="guide-q" type="search" placeholder="{e(text["search_hint"])}" autocomplete="off" '
            f'autocapitalize="off" spellcheck="false" enterkeyhint="search">'
            f'<p class="hub-count" id="guide-count" role="status" data-text="{e(text["search_count"])}"></p></form>')


def empty(text: dict, ct: str) -> str:
    """What the search shows when nothing matches: the app covers what no guide does."""
    e = html.escape
    return (f'<div class="hub-none" id="guide-none" hidden><h2>{e(text["none_h"])}</h2>'
            f'<p>{e(text["none_p"])}</p><p class="quick-cta"><a href="{e(app_store(ct))}">'
            f'{e(text["none_button"])}</a></p></div>')


def card(href: str, name: str, price: str, item: dict, photos: dict) -> str:
    e = html.escape
    if item["slug"] in photos:
        # Decorative: the name is right beside it, and the guide's own photo has the alt text.
        picture = (f'<img src="/finds/{item["slug"]}-thumb.webp" width="64" height="64" '
                   f'loading="lazy" decoding="async" alt="">')
    else:
        picture = (f'<span class="gc-ph" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false">'
                   f'<use href="#cat-{item["cat"].lower()}"/></svg></span>')
    return (f'<a class="gc" href="{href}">{picture}<span class="gc-txt">'
            f'<span class="gc-name">{e(name)}</span> <span class="gc-price">{price}</span></span></a>')


def cards(items: list, categories: dict, names: dict, prices: dict, base: str,
          photos: dict) -> str:
    """Every category with its cards. `categories` maps the English name to the shown one."""
    grouped: dict[str, list] = {}
    for item in items:
        grouped.setdefault(item["cat"], []).append(item)
    symbols = "".join(f'<symbol id="cat-{cat.lower()}" viewBox="0 0 24 24">{ICONS[cat]}</symbol>'
                      for cat in sorted(grouped))
    blocks = f'<svg width="0" height="0" style="position:absolute" aria-hidden="true">{symbols}</svg>'
    for cat in sorted(grouped):
        inner = "".join(card(f'{base}/{it["slug"]}', names[it["slug"]], prices[it["slug"]], it, photos)
                        for it in grouped[cat])
        blocks += (f'\n<section class="cat"><h2>{html.escape(categories[cat])}</h2>'
                   f"<div class='grid'>{inner}</div></section>")
    return blocks


def credits(text: dict, names: dict, photos: dict) -> str:
    """The thumbnails' photographers and licences, which the licences ask for."""
    e = html.escape
    parts = []
    for slug, c in photos.items():
        if c.get("source") == "owner":      # not openly licensed: no author link or licence
            parts.append(f'{e(names[slug])}: {e(c["author"])}')
            continue
        licence = (f'<a href="{e(c["license_url"])}" target="_blank" rel="noopener license">{e(c["license"])}</a>'
                   if c.get("license_url") else e(c["license"]))
        parts.append(f'{e(names[slug])}: <a href="{e(c["file_page_url"])}" target="_blank" rel="noopener">'
                     f'{e(c["author"])}</a>, {licence}')
    return f'<p class="credits">{e(text["credits"])} ' + " · ".join(parts) + "</p>"
