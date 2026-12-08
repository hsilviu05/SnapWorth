# App Store Listing — Deutsch (storefronts `de`, `at`, `ch`)

German metadata for the App Store, shipping alongside the German app.

One `de` listing covers Germany, Austria and German-speaking Switzerland.
Germany is the largest secondhand-fashion market in Europe and now the one
where the app's marketplace support is complete: Kleinanzeigen, Vinted and
eBay.de all have real fee tables in `MarketplaceFees`, and the Kleinanzeigen ad
is generated in German.

Mirrors `app_store_listing.md`, including its accuracy rules: no claim of sold
listings, comps or market data; the one-scan-a-day limit in every plan mention;
Thrift Flip in the free list rather than the Pro one, because it is free in
full (#128). The full list of claims it does not make is in the English file,
under *Claims this listing does not make*.

## Read this before pasting

**Not live yet (checked 2026-09-26).** The live 1.5.0 carries no German
metadata: the `de` storefront shows the English page. Add this locale to
1.5.1 and paste everything below — see *Paste with 1.5.1* in
`app_store_listing.md`.

**Adding a language is version-scoped.** Name, subtitle, keywords, description
and What's New belong to a *version*, so `de` can only be added to a version
you can still edit. It ships with the version that carries the German app.

**`du`, not `Sie`.** The app says `du` throughout, and so does this listing.
Vinted and Kleinanzeigen both address their sellers that way; `Sie` would make
a resale app for twenty-somethings sound like a bank. It is a real choice and
it should stay consistent between the store page and the first launch.

**Feature names match the German app** — *Meine Funde*, *Meine Flips*,
*Scans übrig*; Haul mode is the *Stapel-Modus*, and "Why this price" is
*„Warum dieser Preis“*, as the app has said since it went German (52d2e74).
"Thrift Flip" and "Snap → Sell" are brand names, English in the app, and
English here.

**Prices.** No figure appears. Euro and Swiss franc tiers are Apple's own, and
one listing covers three currencies.

**Values are in dollars.** The valuation is in USD whatever the phone's region,
so a German user sees "$45–$90". That is what the estimate is, and it is the
first thing a reviewer will ask about.

## Native reader

**TODO(owner):** record who read these once before pasting, or "no native
reader".

New or changed for 1.5.1:

* *Sicherheit (hoch, mittel oder gering)*: the band, in the app's own words
  (*Hohe / Mittlere / Geringe Sicherheit*), where the line said only
  *Sicherheit*.
* The Pro list's Haul line (*Stapel-Modus – …*) and portfolio line
  (*Wertverlauf deiner Sammlung und die Trends*). Both are the paywall's own
  words from `App.json`, so they were translated with the app; read them
  here as listing copy.
* „Warum dieser Preis“ in the Pro list, where the listing had the English
  „Why this price“.
* The trial line: *das Jahresabo enthält eine Gratis-Testphase, und wie lange
  sie läuft, siehst du vor dem Abschluss*.

The confidence, Thrift Flip and widgets lines from #196 have not been read
either (`app_store_listing.md`, end).

---

## App name (30 chars max)
SnapWorth: Second-Hand-Scanner

30 characters. **For 1.9.2 (2026-12-08)**: the US listing's new pattern in this language (a thrift/second-hand scanner in the name; resale value and price check in the subtitle), at the owner's request. Machine-translated, not yet read by a native speaker. Was:
`SnapWorth: Wiederverkaufswert`

29 characters. One compound that carries both halves of the search —
`wiederverkauf` and `wert` — which is what German compounding buys you in a
30-character field.

## Subtitle (30 chars max)
Wiederverkaufswert, Preischeck

30 characters. **For 1.9.2 (2026-12-08)**: the US listing's new pattern in this language (a thrift/second-hand scanner in the name; resale value and price check in the subtitle), at the owner's request. Machine-translated, not yet read by a native speaker. Was:
`Second Hand Wert scannen`

24 characters. `Second Hand` is written as two words in German usage and is
the phrase this market searches with. `Wert` and `scannen` are the other two
terms worth having.

**Alternatives**, if the search-terms report argues otherwise:

* `Second Hand: Wert & Gewinn` (26) — profit-led, indexes `gewinn`, drops `scannen`.
* `Kleidung verkaufen & schätzen` (29) — clothes-first, indexes `kleidung`.

---

## Promotional Text (170 chars — update anytime without resubmitting)

**Proposed — search-led (156 chars), 2026-10-24.** Opens with the question
a buyer types, as the English page's does. Needs a native reader before it
replaces the primary.

Was ist es wert? Fotografier jeden Second-Hand-Fund und sieh in Sekunden eine KI-Schätzung für den Wiederverkauf – bevor du zahlst. Ein Gratis-Scan pro Tag.

**Primary — pain-led (162 chars).**

Die Jacke für 4 € kann 90 wert sein. Scann jeden Second-Hand-Fund und sieh in Sekunden, was er im Wiederverkauf bringt – bevor du zahlst. Ein Gratis-Scan pro Tag.

**Alternative — offer-led (133 chars).**

Jeden Tag ein Gratis-Scan. Halt die Kamera auf irgendeinen Second-Hand-Fund und sieh sofort, was er wert ist. Ohne Konto, ohne Karte.

**Alternative — short (116 chars).**

Wissen, was es wert ist, bevor du es kaufst. Ein Foto, eine Schätzung, ein paar Sekunden. Jeden Tag ein Gratis-Scan.

---

## Description (4000 chars max; 3,990 with line breaks)

Schon mal etwas im Second-Hand-Laden in der Hand gehabt und dich gefragt, ob es etwas wert ist? SnapWorth sagt es dir sofort.

Halt die Kamera auf irgendeinen gebrauchten Artikel – eine Jacke, ein Paar Sneaker, eine Vintage-Kamera, eine Designertasche – und die KI erkennt ihn und schätzt in Sekunden eine Preisspanne für den Wiederverkauf.

Schluss mit Raten. Schluss damit, Dinge im Regal zu lassen, die Geld bringen.

--------------------------

SO GEHT'S

1. Halt die Kamera auf irgendeinen gebrauchten Artikel
2. Auslöser drücken – oder ein Foto aus der Mediathek wählen
3. Du bekommst sofort eine Schätzung für den Wiederverkauf
4. Kopier das fertige Inserat und stell es noch heute ein

--------------------------

WAS DU BEKOMMST

• Wiederverkaufswert sofort – eine geschätzte Spanne, von unten bis oben
• Sicherheit (hoch, mittel oder gering) – wie gut Foto und Erkennung die Schätzung stützen
• Inserat von der KI – Titel und Beschreibung, fertig zum Einstellen, bei jedem Scan
• Thrift Flip – scann den Artikel, gib den Ladenpreis ein und sieh vor dem Kauf, was nach den Plattformgebühren übrig bleibt
• Verlauf – jeder Fund wird automatisch gespeichert, mit seinem Wert
• Summe – was alles, was du gescannt hast, zusammen wert ist
• Widgets – die Summe deiner Sammlung auf dem Sperrbildschirm; deine letzten Funde, die übrigen Scans und Scannen mit einem Tipp auf dem Home-Bildschirm
• iMessage-Sticker – 20 Sticker mit Tag, unserem Maskottchen (vier animiert), um mit deinen Funden anzugeben
• Mit SnapWorth teilen – Foto oder Screenshot aus jeder App teilen und den Wert sehen
• Siri und Spotlight – „Artikel bewerten“ öffnet die Kamera

--------------------------

FÜR WEN

• Für alle, die Second Hand durchstöbern und mit Gewinn weiterverkaufen wollen
• Für alle, die auf Kleinanzeigen, Vinted, eBay, Poshmark, Mercari, Depop oder Facebook Marketplace verkaufen
• Für Flohmarkt-, Trödel- und Haushaltsauflösungs-Gänger
• Für alle, die sich schon mal gefragt haben: „Lohnt sich das?“

--------------------------

GRATIS UND PRO

SnapWorth ist gratis und braucht kein Konto. Du bekommst jeden Tag einen Gratis-Scan, dauerhaft. Jeder Fund wird mit seinem Wert auf deinem Gerät gespeichert, und der Verlauf gehört dir, ob du zahlst oder nicht.

Pro bringt dazu:
• Unbegrenzte Scans (im Rahmen fairer Nutzung)
• Stapel-Modus – Artikel für Artikel fotografieren, jeder wird nebenbei bewertet, mit laufender Summe
• Stapel als Diashow für TikTok und Instagram
• Visuelle Intelligenz (iOS 26) – Screenshots mit SnapWorth bewerten
• Regal-Scan – ein Foto einer Stange, eines Regals oder einer Kiste und die Artikel, die einen genaueren Blick wert sind
• Echtheits-Check – geführte Nahaufnahmen, geprüft auf die üblichen Anzeichen einer Replik. Eine Beobachtung zu deinen Fotos, keine Echtheitszertifizierung.
• Inserate, neu geschrieben für die Plattform, die du wählst – Kleinanzeigen, Vinted, eBay, Poshmark, Mercari, Depop oder Facebook Marketplace. Die Kleinanzeigen-Anzeige wird auf Deutsch geschrieben.
• „Warum dieser Preis“ – die ganze Erklärung hinter der Schätzung, mit den Preispunkten und dem, was gewogen hat
• Etikett lesen – fotografier das Pflegeetikett für eine genauere Schätzung
• Wertverlauf deiner Sammlung und die Trends
• Gewinnbuch – was du bezahlt hast, wofür du verkauft hast und was nach Gebühren übrig blieb, mit CSV-Export

• Abo monatlich oder jährlich; das Jahresabo enthält eine Gratis-Testphase, und wie lange sie läuft, siehst du vor dem Abschluss. Der Preis steht in der App, auf der Abo-Seite.

Kündbar ist es jederzeit in den iPhone-Einstellungen.

--------------------------

DATENSCHUTZ

Fotos werden in Echtzeit verarbeitet und nicht auf unseren Servern gespeichert. Der Verlauf bleibt auf deinem Gerät. Wir verkaufen deine Daten nicht. Nie.

--------------------------

Die Werte werden in Dollar angezeigt.

RECHTLICHES

Datenschutzerklärung: https://api.snapworth.eu/privacy
Nutzungsbedingungen: https://api.snapworth.eu/terms

snapworth.eu

---

## Keywords (100 chars max)
flohmarkt,trödel,kleidung,vintage,gebraucht,verkaufen,gewinn,schätzen,preis,sneaker,schnäppchen

**Changed 2026-10-24.** `kleinanzeigen`, `vinted` and `ebay` are out: App
Store Connect Help, *Platform version information*: "Names of other apps or
companies aren't allowed" in Keywords (Guideline 2.3.7 says the same). The
description still names all three as marketplaces the app writes listings
for. In their place, the words a German buyer searches with rather than the
platform they sell on: `flohmarkt` leads, `trödel` is back, and `preis`,
`sneaker` and `schnäppchen` are new. `marke` came out to fit.

Words already in the name or subtitle (wiederverkaufswert, wert, second, hand,
scannen) are not repeated. Byte count by `tools/check_listing_limits.py`: each
*ä* and *ö* is two bytes. **TODO(owner):** a native reader, as for the rest.

The previous line, kept for the record:
`kleinanzeigen,vinted,ebay,kleidung,vintage,flohmarkt,verkaufen,gewinn,gebraucht,schätzen,marke`
(95 bytes).

---

## What's New (Version 1.5.0) — Deutsch

```
Neu: iMessage-Sticker mit Tag, unserem Maskottchen – 20 Stück, vier davon animiert. Du findest sie bei deinen Stickern in der Emoji-Tastatur.
```

## What's New (Version 1.4.3) — Deutsch — ARCHIVED, do not paste

1.4.3 is approved and live; kept for the record.

```
Das ist Tag.

Tag, unser neues Maskottchen, leistet dir Gesellschaft, während SnapWorth deinen Artikel analysiert, und wartet in Meine Funde und Meine Flips, bis du etwas gespeichert hast.

Thrift Flip zeigt jetzt alles gratis: Nettogewinn, ROI und alle Gebühren der Plattform, die du auswählst. Einen Flip speicherst du direkt aus dem Ergebnis in Meine Flips – mit oder ohne Pro.

Pro: „Foto freistellen“ in Snap → Sell löst deinen Artikel direkt auf dem Handy vom Hintergrund im Laden und setzt ihn auf Weiß oder Hellgrau, im Format der Plattform: quadratisch für die meisten, 4:5 für Depop.
```

## What's New (Version 1.4.2) — Deutsch — ARCHIVED, do not paste

1.4.2 is approved and live; kept for the record.

```
SnapWorth gibt es jetzt auf Deutsch.

Die ganze App: Kamera, Ergebnisse, Gewinnbuch und alle Widgets.

Und Kleinanzeigen ist dabei: Die Anzeige wird auf Deutsch geschrieben, so wie man sie dort schreibt, und die Gebühren stehen in der Gewinnrechnung – privat verkaufen kostet dort keine Provision.

Widgets: die Summe deiner Sammlung auf dem Sperrbildschirm, deine letzten Funde und die übrigen Scans auf dem Home-Bildschirm, und mit Pro der Gewinn des Monats.

Starte eine Tour, wenn du in einen Laden gehst, und die Summe dieser Tour bleibt beim Scannen auf dem Sperrbildschirm und in der Dynamic Island.
```

---

## Category, age rating, URLs

Unchanged from the English listing — these are not per-locale fields.

## Screenshots

None uploaded for `de`, so Apple falls back to the English set. Worth revisiting
once the German app has shipped, for the same reason as the Spanish page.
