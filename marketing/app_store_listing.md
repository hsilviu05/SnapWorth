# App Store Listing

English (`en-US`), the primary storefront. The app also ships in Romanian,
Spanish, German and Simplified Chinese, each with its own listing beside this
one — `app_store_listing.ro.md`, `.es.md`, `.de.md`, `.zh-Hans.md`. Those four are metadata for an
app that is translated; the listing and the interface ship together, because a
localized store page that opens an English app is worse than neither.

## The live store is not this file (checked 2026-09-26)

Read with the iTunes lookup
(`https://itunes.apple.com/lookup?id=6788521307&country=de`) on the `us`,
`de`, `es`, `ro` and `cn` storefronts. Control apps return localized text by
the same method — WhatsApp on `de`, `es` and `ro`, WeChat on `cn` — so the
result is not the lookup's fault. `ro` defaults to English even for a
localized app; add `&lang=ro_ro` there.

* **Name** is "SnapWorth: Resell & Flip" on every storefront. That was set in
  App Store Connect and recorded nowhere in git; this file said
  "SnapWorth: Resale Value".
* **No localized metadata.** Every storefront shows the English page, although
  the binary has been in five languages since 1.4.2 (Apple lists EN, DE, RO,
  ZH, ES). RELEASE-NOTES-1.5.0.md assumed the four translations carried over
  to 1.5.0; they did not, or were never added.
* **The English description is an older copy**: seven marketplaces rather
  than nine (no Kleinanzeigen, no Xianyu), no iMessage stickers line on the
  sticker release, and "accurate" still in the second paragraph.

All of it is version-scoped, so it is fixed by the next submission and not
before — see *Paste with 1.5.1* at the end of this file.

## Claims this listing does not make

Every locale follows these; the translated files point here.

* **Sold listings, comps or market data.** SnapWorth has no such source. The
  estimate is the model's.
* **"Accurate", "exact" or "precise" about the estimate** — nor *exactă*,
  *precisă*, *exacta*, *precisa*, *genau*, *exakt*, *准确*, *精准*. No accuracy
  figure has ever been measured (`docs/EVALUATION.md`: "zero measurements
  taken"). Until one is, the estimate is an AI estimate with a range and a
  confidence level, and nothing stronger. "Accurate" sat in the description
  from a26e321 until 1.5.1 and was live on the US store.
* **"Unlimited scans" without its fair-use qualifier** — in every locale, and
  in the paywall's footnote it mirrors. Pro scans are capped per device per
  hour on the server (`PRO_SCAN_RATE_MAX_REQUESTS`, 60; RUNBOOK §5.8), and one
  address is capped at 60 requests an hour across scans, drafts and trends.
  Nor a number: the caps are server configuration, and a figure here would
  outlive a change to them.
* **Confidence as "how clearly the AI identified the item".** That was v1,
  the model rating itself. The score since v2 (`backend/scan/confidence.py`) weighs
  whether the brand was read, how tight the range is, how clear the photo is,
  the category, and — at low weight — the model's own certainty. Describe it
  as how strongly the photo and the identification back the estimate.
* **Confidence as a score or a number.** A result shows a band — High,
  Medium or Low confidence (`snapConfidencePhrase`) — and the site says
  "confidence level" (`website/seo/build_seo.py`). The 0–100 figure behind the
  band is Pro detail inside *Why this price*. Every locale names the band:
  *Confidence level*, *Nivel de încredere*, *Nivel de confianza*,
  *Sicherheit (hoch, mittel oder gering)*, *置信度（高、中等、低）* — the last
  two in the app's own band words (`High confidence` in `App.json`). Never
  *score*, *scor*, *puntuación*, *Punktzahl* or *分数*.

The care-tag line's comparative ("sharper"; *mai exactă*, *genauere*, *更准* in
the translations) is also unmeasured. It stays as the app words it, because
the listing mirrors the app: change "Read the care tag for a sharper estimate"
in `ios/Localization/App.json` first if it changes.

## App name (30 chars max)
SnapWorth: Thrift Scanner

25 characters. **For 1.9.2 (2026-12-08)**, with the subtitle below, from a
reader's US search ranks on 2026-12-07: SnapWorth was #27 for "resale value",
#58 for "thrift price checker", #94 for "thrift", and outside the top 200 for
"price checker" (in the subtitle) and for "thrift scanner" and "resale
scanner", two Apple autocomplete phrases with few established apps. Those
ranks are one person's tool, not App Store Connect's; compare Acquisition →
Sources → Search terms before and after. The description already calls the app
"a thrift scanner". US only: the other storefronts keep their own names.

Was "SnapWorth: Thrift Resale Value" (30), live until 1.9.1:

30 characters. **Proposed 2026-10-24 for the version after 1.6.0** (name,
subtitle and keywords are per version; a version in review cannot take them).
The name is the most heavily weighted search field, and the category's two
main terms, `resale` and `value`, were in neither it nor the subtitle; `thrift`
names who it is for. Counts: `python3 tools/check_listing_limits.py`.

Was "SnapWorth: Resell & Flip" (24), kept for 1.5.1 (owner, 2026-09-28). Its
`resell` and `flip` move to the keywords below. The alternative considered
then, "SnapWorth: Resale Value", is this one without `thrift`.

## Subtitle (30 chars max)
Resale Value & Price Checker

28 characters. **For 1.9.2**, with the name above. `resale value` moves here
from the old name, so the best-ranked phrase stays indexed, and `price checker`
stays. None of its words repeat the name.

Was "What's It Worth? Price Checker" (30), live until 1.9.1. Its `worth`
moves to the keywords:

30 characters. **Proposed 2026-10-24**, with the name above. It is the
question a thrifter types, word for word, and `price checker` is the other
phrase this audience searches. None of its words repeat the name.

**TODO(owner):** 1.6.0 went to review with a new subtitle from the
2026-10-19 analytics review (`RELEASE-NOTES-1.6.0.md`), and that subtitle is
not recorded here. Write it here before replacing it, and compare
Acquisition → Sources → Search terms before and after.

Was "Thrift Store Flip Scanner" (25), which repeated the name's "Flip".

The previous subtitle, "Resale Value in Seconds", repeated the two words
already in the app name — the one field Apple both indexes for search *and*
shows on the results card was spent saying the same thing twice. Six weeks of
data: 16.8K impressions, 2.1% tapped through, 18.6% of those installed. The
page converts; the card does not. This subtitle adds four searched terms
(thrift, store, flip, scanner) and tells a thrifter in three words that this
is for them. Re-check Acquisition → Sources → Search terms a week after the
change.

---

## Promotional Text (170 chars — update anytime without resubmitting)

This field is not tied to a build. It can be swapped any time from App Store
Connect, which makes it the right place to test hooks and to carry anything
seasonal or time-limited. Keep the standing terms in the Description instead.

**Proposed — search-led (145 chars).** Opens with the subtitle's question,
and carries `thrift`, `resale value` and `estimate` in the first line. Can be
pasted any time, without a new version.

What's it worth? Snap any thrift find and get an AI resale value estimate in seconds, before you pay. One free scan every day, no account needed.

**Live — pain-led (153 chars).** Reuses the onboarding headline, so the
store page and first launch say the same thing. The strongest hook of the three.

That $4 jacket might be $90. Snap any thrift find and get an AI resale estimate in seconds — before you're at the till guessing. One free scan every day.

**Alternative — offer-led (151 chars).** Was live until September 2026.

One free scan every day. Point your camera at any thrift find and instantly know what it's worth — an AI resale estimate in seconds. No account needed.

**Alternative — short (141 chars).** Least reliant on a specific figure.

Know what it's worth before you buy it. One photo, one AI resale estimate, about four seconds. One free scan every day — no account, no card.

Every option states the one-scan-a-day limit. None claims sold listings, comps
or market data — SnapWorth has no such source.

---

## Description (4000 chars max; 3,691 with line breaks)

What's it worth? Ever picked up something at a thrift store and wondered if it's worth reselling? SnapWorth is a thrift scanner and price checker for resellers: one photo, and you know in seconds.

Point your camera at any secondhand item — a jacket, a pair of sneakers, a vintage camera, a designer bag — and our AI identifies it and estimates its resale value as a price range, with a confidence level.

Clothing, shoes, accessories, electronics, books, furniture, homeware, sports gear, toys and collectibles.

No more guessing at the till. No more leaving $100 flips on the shelf.

--------------------------

HOW IT WORKS

1. Point your camera at any secondhand item
2. Tap the shutter — or pick a photo from your library
3. Get an instant AI resale-value estimate
4. Copy your ready-to-post listing and sell it today

--------------------------

WHAT YOU GET

• Instant resale value — an estimated low-to-high range for your item
• Confidence level — how strongly the photo and the identification back the estimate
• AI listing draft — a ready-to-post title and description with every scan
• Thrift Flip — scan an item, add its shelf price, and see what you'd make after marketplace fees before you buy
• Scan history — every find saved automatically with its value
• Total haul tracker — see what your collection is worth at a glance
• Widgets — your haul's total on the Lock Screen; recent finds, scans left and one-tap scan on the Home Screen
• iMessage stickers — 20 stickers of Tag, our mascot (four animated), for bragging about a find
• Share to SnapWorth — share a photo or screenshot from Vinted, eBay or any other app and see what it's worth
• Siri and Spotlight — say "What's this worth in SnapWorth" to open the camera

--------------------------

BUILT FOR

• Thrift store shoppers who want to flip for profit
• Resellers on eBay, Poshmark, Mercari, Depop, Facebook Marketplace, Vinted, OLX, Kleinanzeigen and Xianyu
• Estate sale and yard sale hunters
• Anyone who's ever thought "is this worth buying?"

--------------------------

FREE & PRO

SnapWorth is free to try — no account needed. You get one free scan every day, forever. Every find is saved to your device with its value, and your history is yours whether you pay or not.

Pro adds:
• Unlimited scans (fair use applies)
• Haul mode — snap item after item while each is valued, with a running total
• Haul slideshow — share a haul as slides for TikTok and Instagram
• Visual intelligence (iOS 26) — value a screenshot or a camera search with SnapWorth
• Rack scan — one photo of a rail, shelf or bin, and the items most worth a closer look
• Legit check — guided close-ups, read for the usual signs of a replica. An observation about your photos, not a certification of authenticity.
• Listing drafts rewritten for the marketplace you pick — eBay, Poshmark, Mercari, Depop, Facebook Marketplace, Vinted, OLX, Kleinanzeigen or Xianyu
• Why this price — the full breakdown behind an estimate, including the price ladder and what drove the value
• Read the care tag — photograph the label for a sharper estimate
• Portfolio value history and thrift trends
• Your profit ledger — what you paid, what it sold for, and what you actually made after fees, with CSV export

• Monthly: $4.99/month
• Yearly: $39.99/year — includes a free trial; its length is shown before you subscribe

Cancel anytime from your iPhone settings.

--------------------------

PRIVACY

Photos are processed in real time and never stored on our servers. Your scan history stays on your device. We don't sell your data. Ever.

LEGAL

Privacy Policy: https://api.snapworth.eu/privacy
Terms of Use: https://api.snapworth.eu/terms

snapworth.eu

---

## Keywords (100 chars max)
worth,flip,flipping,resell,reseller,item,secondhand,vintage,estimate,profit,clothes,sneakers,haul

97 bytes, **for 1.9.2**: `scanner` is now in the name, so it leaves, and
`worth`, which left the subtitle, takes its place. Nothing else changed.

Was, until 1.9.1:
`scanner,flip,flipping,resell,reseller,item,secondhand,vintage,estimate,profit,clothes,sneakers,haul`
(99 bytes), for the proposed name and subtitle above, and none of their words
repeated (thrift, resale, value, what's, worth, price, checker). **No other
company's name.** App Store Connect Help, *Platform version information*
(read 2026-10-24), on Keywords: "Names of other apps or companies aren't
allowed", and Guideline 2.3.7 says the same of all metadata. The line before
this one led with goodwill, poshmark, mercari, depop and ebay; the
description still names the marketplaces the app writes listings for, which
is a feature, not a keyword. `tools/check_listing_limits.py` now fails on
another company in any locale's Keywords.

`resell` and `flip` come down from the old name. `item` pairs with the
name's `value` for "item value". Check Acquisition → Sources → Search terms
a week after it goes live.

The previous line, kept for the record:
`resale,value,secondhand,vintage,goodwill,poshmark,mercari,depop,ebay,thrifting,worth,price,profit`
(97 characters), for the name "SnapWorth: Resell & Flip". `resale` and `value`,
the category's two main search terms, are in neither the name nor the
subtitle, so they lead here. Words already in the name or subtitle (resell,
flip, thrift, store, scanner) are indexed from there and are not repeated.
`reseller` and `sell` were dropped to make room: they are the two nearest to
the name's "Resell". That is a judgment, not a measurement: check Acquisition
→ Sources → Search terms a week after it goes live. Poshmark, Mercari and
Depop are searched by exactly this audience and are honest claims from 1.3.4.
Vinted was dropped as a keyword only; it is still supported and still named in
the description.

## Screenshots — proposed order (2026-10-24)

The value result moves to first: the name and subtitle above ask "what's it
worth?", and the first frame should answer it on the search card. Thrift
Flip, first in `SCREENSHOT-SPEC.md` §1, follows it directly. Frames 1–4 and
7–10 are the spec's existing frames with their existing captions where
unchanged; 5 and 6 are the 1.6.0 Pro features. Every Pro frame says Pro on
the frame (Guideline 2.3.2), every free frame is captured on the free tier,
and every screen must be the app as it ships (2.3.3). The accent word is in
*italics*, as `build_screenshots.py` sets it.

| # | Frame | Tier | Headline | Line under it |
|---|---|---|---|---|
| 1 | Result | Free | What's it *worth?* | An AI resale estimate from one photo, with its confidence level. |
| 2 | Thrift Flip | Free | Profit, after *fees.* | Shop price in, fees out: a verdict before you buy. Free with your daily scan. |
| 3 | Haul mode | **Pro** | Scan a whole *haul.* | With Pro: snap item after item while each is valued, with a running total. |
| 4 | Snap → Sell | **Pro** | Your listing, already *written.* | With Pro: a title and description tailored to where you sell, on nine marketplaces. |
| 5 | Rack scan | **Pro** | Which one's *worth it?* | With Pro: one photo of a rail, shelf or bin, and the items most worth a closer look. |
| 6 | Legit check | **Pro** | Check the *details.* | With Pro: guided close-ups, read for the usual signs of a replica. Not a certification. |
| 7 | My Flips | Free | Every flip, *tracked.* | What you paid, what it sold for, and what you made after fees. |
| 8 | Widgets | Free | Your finds, at a *glance.* | Home Screen and Lock Screen widgets: total value, recent finds, one-tap scan. |
| 9 | Privacy | Free | Your photos stay *yours.* | Never stored on our servers. No account. Your scan history stays on your device. |
| 10 | Plans | — | One *free* scan, every day. | Then Pro, when you want more. Cancel anytime. |

* **Frame 1's headline is new**; the screen is the spec's frame 3 (range,
  confidence band, *AI estimate*), and its line is unchanged. The result
  shows *AI estimate*, never sold listings or comps (`SCREENSHOT-SPEC.md`,
  *Never show*).
* **Frames 5 and 6 need capturing**: the Rack scan picks screen and a Legit
  check verdict with its disclaimer visible. Frame 6's line repeats the
  app's own "not a certification" wording, so the frame cannot read as an
  authentication service.
* 1.6.0's first screenshot may already have changed (*Subtitle*, TODO above).
  If it did, record which before replacing it, so the two can be compared in
  Acquisition → Sources.
* The localized captions follow `SCREENSHOT-SPEC.md` §5: a caption in a
  language goes only over a screen captured in that language.

---

## Category
Primary: Shopping
Secondary: Utilities

## Age Rating
4+

## Support URL
https://snapworth.eu/support

## Privacy Policy URL
https://api.snapworth.eu/privacy

## Marketing URL
https://snapworth.eu

---

## What's New (Version 1.1.2) — ARCHIVED, do not paste

Historical record of what shipped with 1.1.2, when the free tier was three a
day. It is now one. Do not reuse this text.

More free scans, every day.

• You now get 3 free scans every single day — use them up and they refresh tomorrow. No account, no card.

• Faster, more reliable valuations behind the scenes.

• Clearer, more honest results — every estimate is labeled as an AI estimate with a confidence level.

• General polish and bug fixes.

Happy hunting! Got a feature request? Email her.silviu.i@gmail.com

---

## What's New (Version 1.1)

New: Share Cards & My Flips profit tracking

• Share Cards — turn any valuation into a clean, shareable card with the resale range and a scan-me QR code. Perfect for posting your finds to stories and groups.

• My Flips — your new profit ledger. Mark items as sold, track what you actually made vs. what you paid, and see your total profit on a dashboard. Export your numbers or share your monthly haul.

• Polished the My Finds screen so empty and no-results states are now cleanly centered.

• Plus performance improvements and bug fixes.

Happy hunting! Got a feature request? Email her.silviu.i@gmail.com

---

## Paste with 1.5.1

Metadata is per version and a version in review cannot be edited, so all of
this goes onto 1.5.1 before it is submitted.

- [ ] **TODO(owner): before overwriting anything, record the live subtitle
      and keywords** — on #202 and in *The live store is not this file*
      above. The 2026-09-26 check read only the name and the description;
      once 1.5.1 is pasted, the old values are gone.
- [ ] **Add five localizations** and paste each from its own file: name,
      subtitle, keywords, description, promotional text.
      * Romanian — `app_store_listing.ro.md`
      * German — `app_store_listing.de.md`
      * Simplified Chinese — `app_store_listing.zh-Hans.md`
      * Spanish (Spain) — `app_store_listing.es.md`
      * **Spanish (Mexico)** — `app_store_listing.es.md` again, with the
        *offer-led* promotional text instead of the primary (which names
        euros). Spanish (Spain) reaches the Spain storefront only. Spanish
        (Mexico) is the default language of Mexico and fifteen other Latin
        American storefronts, and a supported one in Belize, Uruguay and the
        US; without it, none of them searches the Spanish keywords. Reasons
        and Apple's sources are in the Spanish file, *Spanish (Spain) and
        Spanish (Mexico)*.

      The 1.5.1 What's New per locale comes from `RELEASE-NOTES-1.5.1.md`;
      Spanish (Mexico) takes the Spanish one.
- [ ] **Keywords are pasted as written**: ASCII commas with no spaces.
      Apple's reference gives the keyword limit as 100 *bytes*, not
      characters; every Latin-script line fits either way, and the Chinese
      one does not — see *Keywords* in `app_store_listing.zh-Hans.md` for
      what to paste if App Store Connect refuses it.
- [x] **App name**: decided 2026-09-28: keep "SnapWorth: Resell & Flip" (see
      *App name* above). Nothing to change in App Store Connect.
- [ ] **Keywords** (`en-US`): paste the one line under *Keywords* above,
      which now matches the name.
- [ ] **Description** (`en-US`): re-paste in full. Against the live
      copy it names nine marketplaces rather than seven, and adds the
      stickers, Thrift Flip and widgets lines, the new confidence wording,
      and drops "accurate".
- [ ] **Description** (other locales): paste in full; each gained the
      same Thrift Flip, widgets and confidence lines.
- [ ] **The Pro list changed in all five for 1.5.1**, each line in the
      locale's own paywall wording (`ios/Localization/App.json`):
      * *Haul mode* is new. **If #93's device checks hold Haul back, delete
        the Haul line from every locale before pasting** (and the Haul frame
        from the screenshots).
      * The portfolio line is now *Portfolio value history and thrift
        trends*: the total is free on everyone's History tab; only its
        history and the trends are Pro.
      * "Unlimited scans (fair use applies)" mirrors the paywall's fair-use
        footnote. The cap it qualifies is the server's (RUNBOOK §5.8), not
        the binary's, so the line is true whichever build is live.
- [ ] **The trial line names no length**, in any locale. The paywall shows
      the trial StoreKit returns, so its length is purely an App Store
      Connect setting now: changing it no longer leaves the store page
      wrong until the next version.
- [ ] **"Confidence level"**, not "score", in English; each translation uses
      a band word (see *Claims this listing does not make*).
- [ ] **App Privacy** (app-level, not per version, but it must match the
      manifest in the 1.5.1 binary): add Purchases → Purchase History, used
      for App Functionality, linked to the user, not used for tracking. The
      reasoning is in `ios/SnapWorth/PrivacyInfo.xcprivacy`.
- [ ] After release, open apps.apple.com/de/app/id6788521307 (and `/es`,
      `/mx`, `/ro`, `/cn`) and confirm the page is in that language — or
      re-run the iTunes lookup above per storefront, adding `mx`.

The new translated lines — confidence, Thrift Flip and widgets in each of the
four files, and the 1.5.1 lines each file lists under *Native reader* — were
written without a native reader; have each read once before pasting.
**TODO(owner):** record the reader, or "no native reader", in each file.
