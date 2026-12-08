# App Store Listing — Română (storefront `ro`)

Romanian metadata for the App Store, pasted onto **1.5.1**. The app itself
has been in Romanian since 1.4.2; its store page never has been — the `ro`
storefront still shows the English listing (checked 2026-09-26). This file is
what closes that gap. Name, subtitle and keywords are indexed per locale, so a
Romanian listing is also a fresh 100-character keyword field, not a
translation of the old one.

Mirrors `app_store_listing.md`, including its accuracy rules: no claim of sold
listings, comps or market data; the one-scan-a-day limit is stated wherever a
plan is; Thrift Flip is free in full since #128, so it is in the free list,
not the Pro one. The full list of claims it does not make is in the English
file, under *Claims this listing does not make*.

## Read this before pasting

**Not live yet (checked 2026-09-26).** The live 1.5.0 carries no Romanian
metadata: the `ro` storefront shows the English page. Add Romanian to the
1.5.1 version page and paste everything below — see *Paste with 1.5.1* in
`app_store_listing.md`.

**Adding a language is version-scoped.** Name, subtitle, keywords, description
and What's New belong to a *version*, so Romanian can only be added to a
version you can still edit. That version is **1.5.1**, before it is
submitted; once it is in review, the next chance is 1.5.2. The Romanian app
shipped in 1.4.2, but no Romanian metadata reached the store with it or with
any version since (`app_store_listing.md`, *The live store is not this file*).
**Promotional text is the exception**: it can be changed on a live version at
any time, but only for locales the version already has, so it cannot be used to
sneak Romanian in early.

**Who sees this page.** In Apple's table of App Store localizations, the
Romania storefront's *default* language is English (U.K.), and Romanian is an
*additional* one; no other storefront lists Romanian. So on `ro` this page
reaches people whose device is set to Romanian. Everyone else there gets what
Apple calls "the next most relevant localization" — for an English device,
the en-US page, since this account has no English (U.K.) one. It is also why
the storefront lookup needs `&lang=ro_ro`. Romanian keywords are searched on
`ro` only: Apple indexes a localization's keywords "in all countries or
regions where the App Store supports" its language. Source:
[App Store localizations](https://developer.apple.com/help/app-store-connect/reference/app-store-localizations/)
and [Localize app information](https://developer.apple.com/help/app-store-connect/manage-app-information/localize-app-information)
(read 2026-09-27).

**Screenshots are optional per locale.** With none uploaded for `ro`, Apple
falls back to the English set, and 1.5.1's new set (#203) is English. That is
this page's weak spot — English screenshots of an app that opens in Romanian —
and a set captured from the Romanian interface is for a later version.

**Feature names match the Romanian app,** so the description uses the words
the screens carry: a find is a *găselniță*, Haul mode is *Modul Lot*, and
„De ce prețul ăsta” is *Why this price* (App.json has translated it since
the app went Romanian, 028d90f). "Thrift Flip" and "Snap → Sell" are brand
names, English in the app, and English here.

**Prices.** The text does not name a figure. Romanian tiers are Apple's RON
tiers, not a conversion of $4.99 and $39.99, and this environment cannot read
App Store Connect. If you want the numbers in the text, take them from the
Romania row of each subscription's price schedule and substitute them into the
`GRATUIT ȘI PRO` block — don't convert the dollar prices.

## Native reader

**TODO(owner):** record who read these once before pasting, or "no native
reader".

New or changed for 1.5.1:

* *Nivel de încredere* (was *Scor de încredere*).
* The Pro list's Haul line (*Modul Lot — …*) and portfolio line (*Istoricul
  valorii colecției și trendurile*). Both are the paywall's own words from
  `App.json`, so they were translated with the app; read them here as
  listing copy.
* „De ce prețul ăsta” in the Pro list, where the listing had the English
  „Why this price”.
* The trial line: *cel anual include o perioadă gratuită, iar durata ei o
  vezi înainte să te abonezi*.

The confidence, Thrift Flip and widgets lines from #196 have not been read
either (`app_store_listing.md`, end).

---

## App name (30 chars max)
SnapWorth: Scanner Second Hand

30 characters. **For 1.9.2 (2026-12-08)**: the US listing's new pattern in this language (a thrift/second-hand scanner in the name; resale value and price check in the subtitle), at the owner's request. Machine-translated, not yet read by a native speaker. Was:
`SnapWorth: Preț Revânzare`

25 characters. Indexes `preț` and `revânzare` — the two terms a Romanian
reseller actually types — and keeps the brand in front, so the icon and the
name still match what English-storefront word of mouth points at.

## Subtitle (30 chars max)
Preț de Revânzare și Valoare

28 characters. **For 1.9.2 (2026-12-08)**: the US listing's new pattern in this language (a thrift/second-hand scanner in the name; resale value and price check in the subtitle), at the owner's request. Machine-translated, not yet read by a native speaker. Was:
`Scanner second hand și flip`

27 characters. `second hand` is the phrase this market searches with; it is
written as two words in Romanian usage and is worth more than any single word
here. `scanner` is the English spelling because that is what people type on a
phone keyboard — the correct Romanian `scaner` is carried in the keyword field
instead, so both spellings are covered.

**Alternatives**, if the search-terms report argues for a different angle:

* `Scanner second hand: cât face` (29) — colloquial, promises the answer
  rather than naming the category. Drops `flip`.
* `Cât valorează la second hand` (28) — the question a shopper asks, indexes
  `valorează`. Drops `scanner`.

---

## Promotional Text (170 chars — update anytime without resubmitting)

**Primary — pain-led (164 chars).** The Romanian reading of the English hook.

Geaca aia de 25 de lei poate face 350. Scanează orice găsești la second hand și afli în câteva secunde cât valorează la revânzare. O scanare gratuită în fiecare zi.

**Alternative — offer-led (131 chars).**

O scanare gratuită în fiecare zi. Îndreaptă camera spre orice lucru second hand și afli pe loc cât valorează. Fără cont, fără card.

**Alternative — short (130 chars).**

Află cât valorează înainte să-l cumperi. O poză, o estimare de preț, câteva secunde. O scanare gratuită în fiecare zi — fără cont.

---

## Description (4000 chars max; 3,916 with line breaks)

Ai luat vreodată ceva dintr-un second hand și te-ai întrebat dacă valorează ceva? SnapWorth îți spune pe loc.

Îndreaptă camera spre orice lucru la mâna a doua — o geacă, o pereche de sneakers, un aparat foto vintage, o geantă de firmă — iar AI-ul îl recunoaște și estimează în câteva secunde un interval de preț la revânzare.

Gata cu ghicitul. Gata cu lăsat pe raft lucruri care fac bani.

--------------------------

CUM FUNCȚIONEAZĂ

1. Îndreaptă camera spre orice lucru second hand
2. Apasă pe declanșator — sau alege o poză din galerie
3. Primești pe loc o estimare de preț la revânzare
4. Copiază anunțul gata scris și pune-l la vânzare azi

--------------------------

CE PRIMEȘTI

• Preț de revânzare pe loc — un interval estimat, de la minim la maxim
• Nivel de încredere — cât de bine e susținută estimarea de poză și de identificare
• Anunț scris de AI — titlu și descriere gata de postat, la fiecare scanare
• Thrift Flip — scanezi obiectul, adaugi prețul din magazin și vezi cât îți rămâne după comisioanele platformei, înainte să-l cumperi
• Istoricul scanărilor — fiecare găselniță salvată automat, cu valoarea ei
• Total — cât valorează tot ce ai scanat, dintr-o privire
• Widgeturi — totalul găselnițelor pe ecranul de blocare; ultimele găselnițe, scanările rămase și scanarea dintr-o atingere pe ecranul principal
• Stickere pentru iMessage — 20 de stickere cu Tag, mascota noastră (patru animate), ca să te lauzi cu ce ai găsit
• Distribuie în SnapWorth — trimite o poză sau o captură de ecran din Vinted, OLX sau orice altă aplicație și afli cât valorează
• Siri și Spotlight — scurtătura „Evaluează un obiect” deschide camera

--------------------------

PENTRU CINE

• Pentru cine umblă prin second hand și vrea să revândă cu profit
• Pentru vânzătorii de pe OLX, Vinted, eBay, Poshmark, Mercari, Depop și Facebook Marketplace
• Pentru cine merge la talciocuri, anticariate și licitații
• Pentru oricine s-a întrebat vreodată „merită să iau asta?”

--------------------------

GRATUIT ȘI PRO

SnapWorth se folosește gratuit, fără cont. Primești o scanare gratuită în fiecare zi, pentru totdeauna. Fiecare găselniță se salvează pe telefonul tău cu valoarea ei, iar istoricul rămâne al tău, fie că plătești sau nu.

Pro adaugă:
• Scanări nelimitate (în limita utilizării rezonabile)
• Modul Lot — fotografiezi obiect după obiect și fiecare e evaluat pe loc, cu totalul la vedere
• Lotul ca prezentare — distribuie lotul ca slide-uri pentru TikTok și Instagram
• Inteligență vizuală (iOS 26) — evaluează cu SnapWorth o captură de ecran sau o căutare cu camera
• Scanare raft — o fotografie a unui stand, raft sau coș și articolele care merită o privire mai atentă
• Verificare originalitate — prim-planuri ghidate, analizate pentru semnele obișnuite ale unei replici. O observație despre fotografiile tale, nu o certificare a autenticității.
• Anunțuri rescrise pentru platforma pe care o alegi — OLX, Vinted, eBay, Poshmark, Mercari, Depop sau Facebook Marketplace
• „De ce prețul ăsta” — explicația completă din spatele estimării, inclusiv scara de prețuri și ce a cântărit
• Citirea etichetei — fotografiază eticheta de întreținere pentru o estimare mai exactă
• Istoricul valorii colecției și trendurile
• Registrul de profit — cât ai dat, cu cât ai vândut și cât ți-a rămas după comisioane, cu export CSV

• Abonament lunar sau anual; cel anual include o perioadă gratuită, iar durata ei o vezi înainte să te abonezi. Prețul în lei apare în aplicație, pe pagina de abonament.

Poți anula oricând din setările iPhone-ului.

--------------------------

CONFIDENȚIALITATE

Pozele sunt procesate în timp real și nu sunt stocate pe serverele noastre. Istoricul scanărilor rămâne pe telefonul tău. Nu îți vindem datele. Niciodată.

--------------------------

LEGAL

Politica de confidențialitate: https://api.snapworth.eu/privacy
Termeni de utilizare: https://api.snapworth.eu/terms

snapworth.eu

---

## Keywords (100 chars max)
talcioc,haine,vintage,chilipir,flip,profit,evaluare,revinde,scaner,estimare,anticariat,bazar

92 bytes. **For 1.9.2 (2026-12-08)**: the US listing's new pattern in this language (a thrift/second-hand scanner in the name; resale value and price check in the subtitle), at the owner's request. Machine-translated, not yet read by a native speaker. Was:
`talcioc,haine,vintage,chilipir,valoare,profit,evaluare,revinde,scaner,estimare,anticariat,bazar`

95 characters. **Changed 2026-10-24:** `olx`, `vinted` and `okazii` are out —
App Store Connect Help, *Platform version information*: "Names of other apps
or companies aren't allowed" in Keywords (Guideline 2.3.7 says the same).
`anticariat` and `bazar`, the first two of the add-backs below, took their
place. The description still names OLX and Vinted as marketplaces the app
writes listings for. Was:
`talcioc,haine,vintage,olx,vinted,okazii,chilipir,valoare,profit,evaluare,revinde,scaner,estimare`
(96). Words already in the Romanian name or subtitle (preț, revânzare, scanner,
second, hand, flip) are indexed from there and are not repeated. `scaner` is
here as the correct-spelling twin of the subtitle's `scanner`; Apple normalises
diacritics in most locales, but the two spellings differ by a letter, not an
accent, so both are worth the characters.

Dropped for space, in the order to add them back: `sneakers`, `licitatie`.

---

## What's New (Version 1.5.0) — Română

```
Nou: stickere cu Tag, mascota noastră, pentru iMessage — 20, dintre care patru animate. Le găsești la stickere, în tastatura emoji.
```

## What's New (Version 1.4.3) — Română — ARCHIVED, do not paste

1.4.3 is approved and live; kept for the record.

This is the one to paste.

```
Fă cunoștință cu Tag.

Tag, noua noastră mascotă, îți ține companie cât SnapWorth îți analizează obiectul și te așteaptă în Găselnițe și Flipuri până salvezi ceva.

Thrift Flip arată acum totul gratuit: profitul net, ROI-ul și toate comisioanele platformei pe care o alegi. Poți salva un flip în Flipuri direct din verdict, cu sau fără Pro.

Pro: „Curăță poza” din Snap → Sell scoate obiectul de pe fundalul din magazin, direct pe telefon, și îl pune pe alb sau gri deschis, la formatul platformei: pătrat pentru majoritatea, 4:5 pentru Depop.
```

## What's New (Version 1.4.2) — Română — ARCHIVED, do not paste

1.4.2 is approved and live; kept for the record.

```
SnapWorth e acum în română.

Toată aplicația, nu doar meniurile: camera, ecranul cu rezultatul, Găselnițe, Flipuri și toate widgeturile.

Aplicația ia limba telefonului singură. Din Setări o poți alege și separat, doar pentru SnapWorth.

Estimările rămân în dolari, oriunde ai fi. Atât face lucrul, iar o sumă convertită ar fi doar o presupunere.
```

## What's New (Version 1.4.1) — Română — ARCHIVED, do not paste

1.4.1 went to review English-only, so this has no storefront to appear on.
Kept as the translation of the English entry, and in case a widget fix
line is wanted again.

```
Corecții pentru widgeturi.

• „Scans left” arată acum „Unlimited” pentru abonații Pro, în loc de o cifră care nu însemna nimic.

• „Recent finds” umple tot widgetul — mai multe găselnițe pe dimensiunea medie și pe cea mare.

• Stabilitate la salvarea scanărilor.
```

## What's New (Version 1.4.0) — Română

Here in case Romanian first ships attached to a version that still carries the
widgets — and as the translation of the entry the English listing already has.

```
Widgeturi, și încă multe.

Totalul găselnițelor tale pe Lock Screen — ca cerc, ca panou sau pe un singur rând, lângă ceas.

„Recent finds” pe Home Screen: ultimele lucruri scanate și cât valorează fiecare.

Câte scanări gratuite ți-au mai rămas azi, dintr-o privire.

Profitul lunii din ce ai vândut, pentru abonații Pro.

Și thrift runs. Pornești una când intri în magazin, iar totalul turei rămâne pe Lock Screen și în Dynamic Island cât timp scanezi — așa știi cât face haul-ul înainte să te hotărăști la următorul lucru.

Pe iPhone 15 Pro și mai nou poți pune Scan pe Action Button sau în Control Centre și intri direct în cameră.
```

---

## Category, age rating, URLs

Unchanged from the English listing — these are not per-locale fields.

## What is *not* localized

**Values are in dollars.** `NumberFormatter.snapCurrency` is pinned to
`en_US`/USD because the valuation is in dollars whatever the phone's region, so
a Romanian user sees "$45–$90". That is what the estimate is, not a formatting
bug — but it is the first thing a reviewer will ask about.

**The privacy policy and the terms** are the English documents served at
api.snapworth.eu. The links in the listing point at them.

**The listing text the app generates** is written in English by the backend.
Snap → Sell produces an English title and description whatever the interface
language, which matters for a seller posting to OLX — see
`ios/Localization/README.md`.
