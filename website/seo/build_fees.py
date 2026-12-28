#!/usr/bin/env python3
"""Generate the marketplace fee pages: /fees/<marketplace> (#228).

"<marketplace> fee calculator" is searched by exactly the people SnapWorth is
for, and the app already carries the fee table those searches want, with a
source for every rate (ios/SnapWorth/Models/MarketplaceFees.swift). These pages
publish it: the rule in words, worked examples at three prices, a small
calculator, the source, and the date the rate was last checked.

**Every figure comes from the app's table.** The rates are read with
`check_fees.app_fees()`, which parses the Swift file, and the words are built
from those numbers, so a page cannot state a rate the app does not use. The
calculator's arithmetic is `SnapFlip.feesOn` in /flip.js, the homepage's own
rule, not a copy. `check_fees.py` holds the generated pages to the table too.

**A page is published only once its rate has been re-checked** against the
marketplace's own page (`PUBLISHED`, with the date). A fee page repeats its
rate on the one page built to rank for it, so a stale rate does the most harm
here. Marketplaces with no seller fee get no page: one sentence is thin
content, and the homepage calculator already covers them.

Built by `build_seo.py` (which also writes the sitemap); run that, not this.
"""
from __future__ import annotations

import html
import json
import pathlib
from decimal import Decimal

from campaigns import app_store, smart_banner
from check_fees import Fee, app_fees, dollars, percent

ROOT = pathlib.Path(__file__).resolve().parents[1]          # website/
OUT = ROOT / "fees"
SITE = "https://www.snapworth.eu"

# Published pages: the rate re-checked against the source, and when. Add a
# marketplace here only after reading its own fee page on the day.
PUBLISHED: dict[str, dict] = {
    "ebay": dict(
        name="eBay", checked="2026-12-28",
        source="https://www.ebay.com/help/selling/fees/selling-fees",
        source_name="eBay's selling fees page",
        extra="That is the rate for most categories without an eBay Store; "
              "some categories differ, such as books, handbags, jewelry and "
              "athletic shoes over $150.",
        calc_note="eBay charges the percentage on the total amount of the "
                  "sale, including shipping and sales tax. The calculator "
                  "applies it to the sale price, so on a shipped sale the fee "
                  "is 13.6% of the postage and tax higher."),
    "poshmark": dict(
        name="Poshmark", checked="2026-10-06",
        source="https://support.poshmark.com/s/article/297755057", source_name="Poshmark's fee article",
        extra="The buyer pays for the prepaid shipping label, so shipping is not "
              "part of the fee.",
        calc_note=None),
    "mercari": dict(
        name="Mercari", checked="2026-12-28",
        source="https://www.mercari.com/us/help_center/article/169",
        source_name="Mercari's help center",
        extra="Since 6 January 2025 there is no separate payment processing "
              "fee, and the fee is charged on the item price plus any shipping "
              "the buyer pays.",
        calc_note="The calculator applies the fee to the sale price. If your "
                  "buyer pays shipping, Mercari takes 10% of that too."),
    "depop": dict(
        name="Depop", checked="2026-10-06",
        source="https://www.depop.com/sell/fees/", source_name="Depop's fee page",
        extra="Depop dropped its 10% selling fee for US sellers in July 2024. "
              "What remains is payment processing, charged on the item price "
              "and shipping together.",
        calc_note="The calculator applies the processing fee to the sale price. "
                  "On a shipped sale it is 3.3% of the postage higher."),
}

EXAMPLE_PRICES = (Decimal(10), Decimal(40), Decimal(120))


def fee_on(fee: Fee, resale: Decimal) -> Decimal:
    """`MarketplaceFee.fees(on:)`, in Decimal: the same rule as /flip.js."""
    if resale <= 0:
        return Decimal(0)
    if fee.flat and resale < fee.flat[0]:
        return fee.flat[1]
    fixed = fee.small[1] if fee.small and resale <= fee.small[0] else fee.fixed
    return (resale * fee.pct + fixed).quantize(Decimal("0.01"))


def rule(name: str, fee: Fee) -> str:
    """The fee in one sentence, from the numbers alone."""
    if fee.flat:
        below, flat = fee.flat
        return (f"{name} takes a flat {dollars(flat)} on sales under {dollars(below)}, "
                f"and {percent(fee.pct)} of the sale price at {dollars(below)} and above.")
    if fee.fixed and fee.small:
        at_most, small = fee.small
        return (f"{name} takes {percent(fee.pct)} of the sale price plus "
                f"{dollars(fee.fixed)} per order, or {dollars(small)} per order "
                f"on sales of {dollars(at_most)} or less.")
    if fee.fixed:
        return (f"{name} takes {percent(fee.pct)} of the sale price plus "
                f"{dollars(fee.fixed)} per sale.")
    return f"{name} takes {percent(fee.pct)} of the sale price."


def money(d: Decimal) -> str:
    return f"${d:,.2f}"


# ── Long-form content ───────────────────────────────────────────────────────
#
# Each page was ~250 words: the rule, a calculator and three rows. The people
# who search "<marketplace> fee calculator" also ask who pays shipping, when
# the money arrives, what else is charged and how to keep more of a sale, so
# each page answers those too.
#
# Every fact here was read on the marketplace's own pages on the date in
# `checked` of FACTS_SOURCES, which the page prints with links. Anything those
# pages did not say on that day is left out, not hedged in. A fee figure in the
# prose is either the app's rate (worked out from `fee`, never typed) or
# quoted from those pages; refresh both together.
#
# `sections` are rendered like guide_sections.SECTIONS (h2, paras, bullets);
# `faqs` go on the page and in its FAQPage schema from one list, which
# check_faq_visible.py holds together.

FACTS_CHECKED = "2026-12-28"

FACTS_SOURCES: dict[str, list[tuple[str, str]]] = {
    "ebay": [
        ("https://www.ebay.com/help/selling/fees-credits-invoices/selling-fees?id=4822",
         "Selling fees"),
        ("https://www.ebay.com/help/selling/getting-paid/getting-paid-items-sold-?id=4814",
         "Getting paid for items you've sold"),
    ],
    "poshmark": [
        ("https://poshmark.com/sell", "Sell on Poshmark"),
        ("https://poshmark.com/posh_protect", "Posh Protect"),
        ("https://poshmark.com/posh_authenticate", "Posh Authenticate"),
    ],
    "mercari": [
        ("https://www.mercari.com/us/help_center/article/169", "Fees on Mercari"),
        ("https://www.mercari.com/us/help_center/article/6004/", "Getting paid"),
        ("https://www.mercari.com/us/help_center/article/380/", "Ratings for Sellers"),
    ],
    "depop": [
        ("https://www.depop.com/sell/fees/", "Selling fees"),
    ],
}


def _pct_of(part: Decimal, whole: Decimal) -> str:
    return f"{(part / whole * 100).quantize(Decimal('1'))}%"


def _ebay(fee: Fee) -> dict:
    item, ship = Decimal(40), Decimal(8)
    on_item, on_total = fee_on(fee, item), fee_on(fee, item + ship)
    small = fee_on(fee, Decimal(10))
    return dict(sections=[
        {"h2": "What eBay counts as the sale",
         "paras": [
             "eBay's final value fee is a percentage of the total amount of the sale, plus a per-order "
             "fee. eBay defines that total as the item price, any handling charges, any shipping the "
             "buyer pays, sales tax and any other applicable fees. So when the buyer pays for postage, "
             "you pay the percentage on the postage too.",
             f"Say you sell a jacket for {money(item)} and the buyer pays {money(ship)} for shipping. "
             f"Before sales tax, the fee is {percent(fee.pct)} of {money(item + ship)} plus "
             f"{dollars(fee.fixed)}, which is {money(on_total)}, against {money(on_item)} on the item "
             f"price alone. Sales tax raises it a little more.",
             f"An order is any number of items one buyer pays for at checkout with the same shipping "
             f"method, and the per-order fee is charged once per order. On a {money(Decimal(10))} sale "
             f"the fee is {money(small)}, about {_pct_of(small, Decimal(10))} of the price."],
         "bullets": [
             "If you offer free domestic shipping, eBay charges no final value fee on shipping.",
             "If you offer 1-day or international shipping as well as a cheaper domestic option, the "
             "fee on shipping is worked out on the cheapest domestic option you offer.",
             "If you ship abroad with eBay International Shipping, the fee on shipping is worked out "
             "on your cost to ship to the US shipping hub."]},
        {"h2": "Other eBay fees to know",
         "paras": ["The rate above is for most categories without an eBay Store. These are the other "
                   "charges a casual seller is most likely to meet."],
         "bullets": [
             "Insertion fees: up to 250 listings a month are free, or more with an eBay Store. After "
             "that, most categories cost $0.35 per listing, and it is not refunded if the item does "
             "not sell.",
             "Different category rates: 15.3% for books, movies and music, 15% for women's bags and "
             "handbags up to $2,000 and for jewelry up to $5,000, and 8% with no per-order fee for "
             "athletic shoes that sell for $150 or more.",
             "International fee: 1.65% of the total amount of the sale when the buyer or the delivery "
             "address is outside the US and you are not using eBay International Shipping.",
             "Optional upgrades: for example, Bold costs $4.00 on a fixed price listing. Up to 24 "
             "photos and scheduled listings are free.",
             "Seller performance: if your account is rated Below Standard at the monthly evaluation, "
             "eBay adds 6% to the final value fees on your sales the following month.",
             "Advertising, such as promoted listings, has its own terms and fees, which appear on "
             "your monthly statement."]},
        {"h2": "When eBay pays you",
         "paras": [
             "eBay takes its fees out automatically when the item sells. Your proceeds then typically "
             "become available for payout within 48 hours of the buyer's payment, or later if the "
             "funds are on hold.",
             "You can take scheduled payouts daily, weekly, every two weeks or monthly, or withdraw "
             "on demand. A payout can take up to 2 business days to clear at your bank, and it goes "
             "to a checking account: eBay does not pay out to a savings or PayPal account. Express "
             "payouts to an eligible debit card or bank account typically arrive within 30 minutes, "
             "for a flat $2.00 each.",
             "From November 4, 2026, eBay is introducing eBay balance to eligible US private sellers "
             "step by step. With it, payouts are on demand by default, so your earnings stay in your "
             "balance until you withdraw them or spend them on eBay."]},
        {"h2": "How to keep more of an eBay sale",
         "bullets": [
             "Ship a buyer's items as one order, so you pay one per-order fee instead of several.",
             "Stay within your free listings each month, and end listings you no longer need before "
             "they renew: each listing past the allowance is charged, sold or not.",
             "Use eBay International Shipping for buyers abroad, which avoids the 1.65% international fee.",
             "Keep your seller level at Above Standard to avoid the extra 6%.",
             "Skip paid upgrades unless the item needs them, and wait for a standard payout rather than "
             "paying $2.00 for an express one."]},
    ], faqs=[
        ("Does eBay charge its fee on shipping?",
         "Yes, in most cases. The final value fee is calculated on the total amount of the sale, "
         "which includes the shipping the buyer pays and sales tax. If you offer free domestic "
         "shipping, no final value fee is charged on shipping."),
        ("Is there a separate payment processing fee on eBay?",
         "No. eBay charges one final value fee when your item sells, and no separate third-party "
         "payment processing fee."),
        ("How long does eBay take to pay you?",
         "Proceeds typically become available for payout within 48 hours of the buyer's payment, "
         "unless they are on hold. A standard payout can then take up to 2 business days to reach "
         "your bank. An express payout typically arrives within 30 minutes and costs $2.00."),
    ])


def _poshmark(fee: Fee) -> dict:
    below, flat = fee.flat
    under = below - 1
    tiny = Decimal(5)
    keep_under, keep_at = under - fee_on(fee, under), below - fee_on(fee, below)
    return dict(sections=[
        {"h2": f"The {dollars(below)} line",
         "paras": [
             f"Below {dollars(below)}, Poshmark's fee is a flat {dollars(flat)} whatever the price, so "
             f"it takes a large share of a cheap sale. On a {money(tiny)} item it is "
             f"{_pct_of(fee_on(fee, tiny), tiny)} of the price, and you keep "
             f"{money(tiny - fee_on(fee, tiny))}.",
             f"At {dollars(below)} the fee switches to {percent(fee.pct)}. A {money(under)} sale leaves "
             f"you {money(keep_under)}, and a {money(below)} sale leaves you {money(keep_at)}, so an "
             f"item priced just under the line earns you less than one priced at it. If a buyer's "
             f"offer would take the price just under {dollars(below)}, work out both before you accept."]},
        {"h2": "Who pays for shipping on Poshmark",
         "paras": [
             "Poshmark gives you a shipping label for each sale. Each label comes prepaid and "
             "pre-addressed: you print it, package the item and get it to USPS. Because the label is "
             "prepaid, the postage does not come out of what you keep, and the fee is worked out on "
             "the sale price alone."]},
        {"h2": "When Poshmark pays you",
         "paras": [
             "Your earnings are held until the buyer has the item. Under Posh Protect, the buyer "
             "inspects the order on delivery and accepts it, which releases the payment to you. If the "
             "buyer neither accepts it nor opens a return case within 3 days of delivery, the payment "
             "is released automatically. Once it is released, the sale is final, and you can cash out.",
             "A buyer who believes an item has undisclosed damage, is the wrong item, is not as "
             "described or is not authentic has 72 hours after delivery to open a return case, with "
             "photos. If Poshmark verifies the claim, it sends the buyer a label to return the item "
             "and refunds them. Posh Protect does not cover an item that simply does not fit or that "
             "the buyer changed their mind about."]},
        {"h2": "Luxury sales and authentication",
         "paras": [
             "Select luxury items sold for $500 or more go through Posh Authenticate: the order is "
             "sent to Poshmark first, examined, and then shipped to the buyer. All categories qualify "
             "except Electronics, Home, Pets, Toys and Games. Poshmark says the service is free for "
             "qualifying orders, for sellers and buyers, and usually takes 1 to 3 business days once "
             "the item arrives. If authenticity cannot be confirmed, the order is cancelled, the item "
             "is returned to you, and it cannot be relisted."]},
        {"h2": "How to keep more of a Poshmark sale",
         "bullets": [
             f"Avoid listing items for a few dollars on their own: the flat {dollars(flat)} takes most "
             f"of the price.",
             f"Price with the {dollars(below)} line in mind, and check offers that would cross it.",
             "Describe flaws in the listing and photograph them. A buyer can return an item that does "
             "not match its description, and you lose the sale.",
             "Keep the whole sale on Poshmark. Posh Protect does not cover trades or transactions "
             "completed off the platform."]},
    ], faqs=[
        ("When does Poshmark release my payment?",
         "When the buyer accepts the order after delivery, or automatically if no return case is "
         "opened within 3 days of delivery. After that the sale is final."),
        ("Does Poshmark charge sellers to authenticate luxury items?",
         "No. Posh Authenticate is free for qualifying orders, which are select luxury items sold "
         "for $500 or more, for both sellers and buyers."),
        ("Can a Poshmark buyer return an item that doesn't fit?",
         "Not under Posh Protect. It covers undisclosed damage, an incorrect or missing item, an "
         "item not as described, an item that is not authentic, and an order that never shipped."),
    ])


def _mercari(fee: Fee) -> dict:
    item, ship = Decimal(40), Decimal(8)
    on_item, on_total = fee_on(fee, item), fee_on(fee, item + ship)
    return dict(sections=[
        {"h2": "What Mercari charges the fee on",
         "paras": [
             f"Mercari's selling fee is {percent(fee.pct)} of the item price plus any shipping the "
             f"buyer pays. Listing an item is free, and there is no separate payment processing fee "
             f"on listings created or updated since January 6, 2025.",
             f"Say you sell a pair of shoes for {money(item)} and the buyer pays {money(ship)} for "
             f"shipping. The fee is {percent(fee.pct)} of {money(item + ship)}, which is "
             f"{money(on_total)}, against {money(on_item)} on the item price alone. If you offer "
             f"free shipping and pay for the label yourself, the fee is on the item price only, but "
             f"the label comes out of what you keep.",
             "Buyers pay a Buyer Protection fee of 3.6% of the item price and buyer-paid shipping. "
             "That is added at checkout and does not come out of your earnings."]},
        {"h2": "When Mercari pays you",
         "paras": [
             "After delivery, the buyer has 3 days to check the item and rate the transaction. Once "
             "they rate it, the funds are released to your Mercari balance. If they don't rate it in "
             "time, Mercari rates it automatically with 5 stars, unless the buyer has reported a "
             "problem."],
         "bullets": [
             "Direct Deposit: free, once a day, to a checking account. Requests are processed on the "
             "next business day, and the money can take up to 5 business days to arrive. A request "
             "your bank rejects costs $2.",
             "Instant Pay: $3 per cash-out, to an eligible Visa or Mastercard debit card, once a day "
             "and up to $600 a month, after an ID check. It can take up to 30 minutes to show in "
             "your account."]},
        {"h2": "Other Mercari charges",
         "bullets": [
             "Cancelation fee: if you cancel orders often, Mercari may charge 5% of the item price, "
             "up to $25.",
             "Mercari Authenticate: $5, paid by the seller, and $10 for a certificate of authenticity.",
             "Shipping: Mercari's prepaid labels cover USPS, UPS and FedEx for packages up to 100 lb. "
             "A package heavier or larger than its label allows can bring extra charges, and so can "
             "the wrong packaging, such as a Flat Rate box with a Mercari label."]},
        {"h2": "How to keep more of a Mercari sale",
         "bullets": [
             "Cash out with Direct Deposit rather than Instant Pay, unless you need the money today: "
             "it saves $3 each time.",
             "Weigh and measure the packed item before you choose a label, so you are not charged "
             "for an underpaid one.",
             "Only accept orders you can ship, to avoid the cancelation fee.",
             "Check your checking account details before you request a deposit: a rejected request "
             "costs $2."]},
    ], faqs=[
        ("Does Mercari still charge a payment processing fee?",
         "No. Since January 6, 2025 there is no separate payment processing fee on new or updated "
         f"listings. The {percent(fee.pct)} selling fee is the main charge on a sale."),
        ("How long does Mercari take to pay you?",
         "Funds reach your Mercari balance once the buyer rates the transaction, which they are "
         "asked to do within 3 days of delivery. A free Direct Deposit can then take up to 5 "
         "business days to arrive; Instant Pay is faster and costs $3."),
        ("Who pays Mercari's Buyer Protection fee?",
         "The buyer. It is 3.6% of the item price and buyer-paid shipping, added at checkout."),
    ])


def _depop(fee: Fee) -> dict:
    item, ship, tiny = Decimal(40), Decimal(8), Decimal(5)
    on_item, on_total = fee_on(fee, item), fee_on(fee, item + ship)
    return dict(sections=[
        {"h2": "How the processing fee works out",
         "paras": [
             f"Depop charges no selling fee in the US. The fee you pay is payment processing: "
             f"{percent(fee.pct)} plus {dollars(fee.fixed)} per sale, on the item price and shipping "
             f"together.",
             f"Say you sell a top for {money(item)} and the buyer pays {money(ship)} for shipping. "
             f"The fee is {percent(fee.pct)} of {money(item + ship)} plus {dollars(fee.fixed)}, which "
             f"is {money(on_total)}, against {money(on_item)} on the item price alone.",
             f"The fixed {dollars(fee.fixed)} matters most on cheap items. On a {money(tiny)} sale "
             f"the fee is {money(fee_on(fee, tiny))}, about {_pct_of(fee_on(fee, tiny), tiny)} of "
             f"the price; on a {money(item)} sale it is about {_pct_of(on_item, item)}."]},
        {"h2": "Who pays for shipping on Depop",
         "paras": [
             "Depop says shipping is prepaid by the buyer, so you don't have to cover it. With Depop "
             "Shipping you don't need a printer either: you scan a QR code and drop the parcel off at "
             "a location near you."]},
        {"h2": "Discounts, offers and boosting",
         "paras": [
             "Depop's fee page lists discounting, negotiating and boosting among the tools it gives "
             "sellers. Discounts and accepted offers lower the sale price, and the processing fee "
             "follows the price, so try the calculator above with the price you would accept. "
             "Boosting is a separate feature and is not part of the processing fee on this page: "
             "check what it costs in the Depop app before you turn it on."]},
        {"h2": "How to keep more of a Depop sale",
         "bullets": [
             f"Sell cheap items together in one listing rather than one at a time: each sale pays "
             f"the fixed {dollars(fee.fixed)}.",
             "Let the buyer's prepaid shipping cover postage instead of offering to pay it yourself.",
             "Compare the total with other marketplaces in the table below before you list."]},
    ], faqs=[
        ("Does Depop charge a selling fee in the US?",
         f"No. Depop charges no selling fee in the US; a payment processing fee applies, which is "
         f"{percent(fee.pct)} plus {dollars(fee.fixed)} per sale."),
        ("Who pays shipping on Depop?",
         "The buyer. Depop says shipping is prepaid by the buyer, so you don't have to cover it."),
        ("Do I need a printer to ship on Depop?",
         "Not with Depop Shipping. You scan a QR code and drop the parcel off at a nearby location."),
    ])


LONG_FORM = {"ebay": _ebay, "poshmark": _poshmark, "mercari": _mercari, "depop": _depop}


def sections_html(sections: list[dict]) -> str:
    """The same shape build_seo.sections_html renders for the guides."""
    e = html.escape
    out = []
    for sec in sections:
        part = [f"<h2>{e(sec['h2'])}</h2>"]
        part += [f"<p>{e(p)}</p>" for p in sec.get("paras", [])]
        if sec.get("bullets"):
            part.append("<ul>" + "".join(f"<li>{e(b)}</li>" for b in sec["bullets"]) + "</ul>")
        out.append("\n".join(part))
    return "\n\n".join(out)


def compare_html(here: str, fees: dict[str, Fee], price: Decimal = Decimal(40)) -> str:
    """The same sale on every published marketplace, from the app's table."""
    e = html.escape
    rows = "".join(
        f"<tr><td>{'<strong>' if k == here else ''}{e(v['name'])}{'</strong>' if k == here else ''}</td>"
        f"<td class='val'>{money(fee_on(fees[k], price))}</td>"
        f"<td class='val'>{money(price - fee_on(fees[k], price))}</td></tr>"
        for k, v in PUBLISHED.items() if k in fees)
    return (f"<h2>The same {money(price)} sale on other marketplaces</h2>\n"
            f"<table><thead><tr><th>Marketplace</th><th style=\"text-align:right\">Fee</th>"
            f"<th style=\"text-align:right\">You keep</th></tr></thead><tbody>{rows}</tbody></table>\n"
            f"<p class='disclaimer'>Each marketplace's own rate from the SnapWorth app's fee table, on "
            f"the sale price alone, before shipping.</p>")



def links(here: str) -> str:
    others = "".join(f'<a href="/fees/{k}">{html.escape(v["name"])} fees</a>'
                     for k, v in PUBLISHED.items() if k != here)
    return others


def page(key: str, fee: Fee, style: str, header, footer, analytics: str,
         fees: dict[str, Fee] | None = None) -> str:
    meta = PUBLISHED[key]
    fees = fees if fees is not None else {key: fee}
    long_form = LONG_FORM[key](fee)
    faqs = long_form["faqs"]
    name, e = meta["name"], html.escape
    ct = f"fees_{key}"
    url = f"{SITE}/fees/{key}"
    sentence = rule(name, fee)
    title = f"{name} Fee Calculator: What You Keep From a Sale"
    desc = f"{sentence} Work out your {name} fee and what you keep, with examples."
    rows = "".join(
        f"<tr><td>{money(p)}</td><td class='val'>{money(fee_on(fee, p))}</td>"
        f"<td class='val'>{money(p - fee_on(fee, p))}</td></tr>" for p in EXAMPLE_PRICES)
    flat_attrs = (f' data-flat-below="{fee.flat[0]}" data-flat-fee="{fee.flat[1]}"'
                  if fee.flat else "")
    if fee.small:
        flat_attrs += f' data-small-max="{fee.small[0]}" data-small-fixed="{fee.small[1]}"'

    calc_note = (f"<p class='disclaimer'>{e(meta['calc_note'])}</p>"
                 if meta["calc_note"] else "")
    ld = json.dumps({"@context": "https://schema.org", "@graph": [
        {"@type": "BreadcrumbList",
         "itemListElement": [
             {"@type": "ListItem", "position": 1, "name": "Home", "item": f"{SITE}/"},
             {"@type": "ListItem", "position": 2, "name": f"{name} fees", "item": url}]},
        {"@type": "FAQPage",
         "mainEntity": [{"@type": "Question", "name": q,
                         "acceptedAnswer": {"@type": "Answer", "text": a}}
                        for q, a in faqs]}]}, ensure_ascii=False)
    faqs_html = "".join(f"<details><summary>{e(q)}</summary><p>{e(a)}</p></details>"
                        for q, a in faqs)
    sources = ", ".join(f'<a href="{e(u)}" rel="nofollow">{e(t)}</a>'
                        for u, t in FACTS_SOURCES[key])
    return f"""<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
{smart_banner('banner_fees', url)}<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="article"><meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="/favicon-32.png" sizes="32x32">
<style>{style}
.fee-calc{{background:var(--card);border-radius:16px;padding:22px 24px;margin:20px 0;}}
.fee-calc label{{font-weight:600;display:block;margin-bottom:8px;}}
.fee-calc input{{font:inherit;font-size:20px;width:100%;max-width:220px;padding:10px 14px;border:1px solid var(--border);border-radius:10px;background:var(--surface);color:var(--ink);}}
.fee-out{{display:flex;gap:28px;flex-wrap:wrap;margin-top:16px;font-variant-numeric:tabular-nums;}}
.fee-out div span{{display:block;font-size:13px;text-transform:uppercase;letter-spacing:.5px;color:var(--warm-gray);}}
.fee-out div strong{{font-family:'Fraunces',serif;font-size:28px;color:var(--ink);}}
.fee-out .keep strong{{color:var(--sage-text);}}
.checked{{font-size:14px;color:var(--warm-gray);}}
</style>
<script type="application/ld+json">{ld}</script>
</head><body>
{header(ct)}
<main><div class="wrap">
<nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a> › {e(name)} fees</nav>
<h1>{e(name)} fees: what you keep from a sale</h1>
<p class="lede">{e(sentence)} {e(meta['extra'])}</p>

<div class="fee-calc" id="fee-calc" data-mp="{key}" data-pct="{fee.pct}" data-fixed="{fee.fixed}"{flat_attrs}>
<label for="fee-price">Sale price</label>
<input id="fee-price" inputmode="decimal" value="$40" aria-describedby="fee-result">
<div class="fee-out" id="fee-result" aria-live="polite">
<div><span>{e(name)} fee</span><strong id="fee-fee">{money(fee_on(fee, Decimal(40)))}</strong></div>
<div class="keep"><span>You keep</span><strong id="fee-keep">{money(Decimal(40) - fee_on(fee, Decimal(40)))}</strong></div>
</div>
{calc_note}
</div>

<h2>{e(name)} fee examples</h2>
<table><thead><tr><th>Sale price</th><th style="text-align:right">{e(name)} fee</th><th style="text-align:right">You keep</th></tr></thead>
<tbody>{rows}</tbody></table>
<p class="disclaimer">“You keep” is before what you paid for the item and any shipping you cover.</p>

{sections_html(long_form["sections"])}

{compare_html(key, fees)}

<h2>{e(name)} fee questions</h2>
{faqs_html}

<h2>Is it worth flipping?</h2>
<p>The fee is only half the answer. The <a href="/#thrift-flip">Thrift Flip calculator</a> takes what you paid and shipping too, across nine marketplaces, and tells you whether a find is worth buying. The SnapWorth app runs the same numbers on a photo, and estimates what the item resells for.</p>

<div class="cta"><h3>Know the resale value before you pay the fee</h3>
<p>Snap a photo and SnapWorth's AI estimates a resale range for your item and its condition, then works out your profit after {e(name)}'s fee.</p>
<a href="{e(app_store(ct))}">Download SnapWorth — free</a></div>

<p class="checked">Rate checked {meta['checked']} against <a href="{e(meta['source'])}" rel="nofollow">{e(meta['source_name'])}</a>. Fees change: this page is generated from the same fee table the SnapWorth app uses.
The other details on this page were read on {FACTS_CHECKED} on {e(name)}'s own pages: {sources}.</p>

<div class="related"><h2>More</h2>{links(key)}
<a href="/worth">What popular secondhand items resell for</a>
<a href="/guess">Guess the price: test your eye on ten real items</a></div>
</div></main>
{footer()}
<script src="/flip.js"></script>
<script>
(function () {{
  "use strict";
  var box = document.getElementById("fee-calc");
  if (!box || !window.SnapFlip) return;
  var d = box.dataset;
  var fee = {{ pct: parseFloat(d.pct), fixed: parseFloat(d.fixed),
              flatBelow: d.flatBelow ? parseFloat(d.flatBelow) : 0,
              flatFee: d.flatFee ? parseFloat(d.flatFee) : 0,
              smallMax: d.smallMax ? parseFloat(d.smallMax) : 0,
              smallFixed: d.smallFixed ? parseFloat(d.smallFixed) : 0 }};
  var input = document.getElementById("fee-price");
  function render() {{
    var price = SnapFlip.num(input.value);
    var f = SnapFlip.feesOn(fee, price);
    document.getElementById("fee-fee").textContent = SnapFlip.money(f);
    document.getElementById("fee-keep").textContent = SnapFlip.money(price - f);
  }}
  input.addEventListener("input", render);
  render();
}})();
</script>
{analytics}</body></html>"""


def build(style: str, header, footer, analytics: str) -> list[tuple[str, pathlib.Path]]:
    """Write the published pages; return (url, file) for the sitemap."""
    fees = app_fees()
    OUT.mkdir(parents=True, exist_ok=True)
    written = []
    for key in PUBLISHED:
        if key not in fees:
            raise SystemExit(f"build_fees: {key} is published but not in MarketplaceFees.defaults")
        fee = fees[key]
        if not fee.pct and not fee.fixed and not fee.flat:
            raise SystemExit(f"build_fees: {key} charges nothing; it gets no page")
        path = OUT / f"{key}.html"
        if key not in LONG_FORM or key not in FACTS_SOURCES:
            raise SystemExit(f"build_fees: {key} has no LONG_FORM or FACTS_SOURCES entry")
        path.write_text(page(key, fee, style, header, footer, analytics, fees),
                        encoding="utf-8")
        written.append((f"{SITE}/fees/{key}", path))
    # A page from a marketplace no longer published must not linger.
    for stale in OUT.glob("*.html"):
        if stale.stem not in PUBLISHED:
            stale.unlink()
    return written
