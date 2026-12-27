# Localization

The app ships in English (`en`, the development language), Romanian (`ro`),
Spanish (`es`), German (`de`), Simplified Chinese (`zh-Hans`), and since 1.8.1
French (`fr`), Italian (`it`), Brazilian Portuguese (`pt-BR`), Polish (`pl`),
Japanese (`ja`) and Dutch (`nl`), and since 1.9.1 Czech (`cs`), Slovak (`sk`),
Swedish (`sv`) and Danish (`da`), and European Portuguese (`pt-PT`) since
the release after 1.9.2.

The six added in 1.8.1 have not had a native reader. Their voice follows the
existing four: informal (tu, tu, você, ty, je; polite です/ます in Japanese),
the brand and feature names untouched, and money in dollars. A find is
*trouvaille*, *scoperta*, *achado*, *znalezisko*, *お宝* and *vondst*.

The four added in 1.9.1 have not had one either. They are informal too (ty,
ty, du, du), Czech and Slovak avoid past-tense forms that would need the
reader's gender, and Tag's own first person is masculine. A find is *nález*,
*nález*, *fynd* and *fund*; Haul is *Úlovek*, *Úlovok*, *Fångst* and *Fangst*.

European Portuguese has not had a native reader either. It is a separate
translation, not the Brazilian one respelled: *tu* with its own verb forms
rather than *você*, continuous forms as *a + infinitive* (*A analisar…*), and
Apple's European vocabulary — *Definições*, *ecrã bloqueado*, *Atividades em
direto*, *Tempo de ecrã*, *Fotografias*, *fototeca*, *câmara*, *telemóvel*,
*partilhar*, *guardar*, *subscrição*. A scan is a *digitalização*, an item an
*artigo*, a find an *achado*, a flip a *revenda*; Haul is *Lote* in the app and
*Coleção* in the widgets, Rack scan the *Digitalização do expositor*, a thrift
run a *ronda de segunda mão*, and fees and shipping *comissões* and *portes*.
Ask Tag sends `pt-PT`, so its answers come back in European Portuguese too.

## Where the strings live

`App.json` and `Widgets.json` in this folder are the **source**. They are plain
JSON, one entry per key, and they are what a change is written in and reviewed
from:

```json
"Reveal the estimate": {
  "comment": "Button under a covered price.",
  "en": "Reveal the estimate",
  "ro": "Arată estimarea",
  "es": "Ver la estimación",
  "de": "Schätzung zeigen",
  "zh-Hans": "看估价"
}
```

Every string carries a value for every language. A missing one is an error,
reported per language with a count, because the alternative is a screen that is
half translated and nothing that says which half.

`tools/build_xcstrings.py` turns them into the two String Catalogs Xcode
builds — `ios/SnapWorth/Localizable.xcstrings` and
`ios/SnapWorthWidgets/Localizable.xcstrings` — plus `InfoPlist.xcstrings` for
the three permission prompts, from `InfoPlist.json`.

**A string that is in these source files is owned by them.** Editing its
entry in Xcode's catalog editor loses the edit at the next regeneration, and CI
runs `--check`, which fails on a managed entry that has drifted.

The catalogs are not owned outright, though. Both targets build with
`SWIFT_EMIT_LOC_STRINGS = YES`, so Xcode extracts strings during its own builds
and adds any key the catalog does not have — which is the one thing this
arrangement cannot do for itself. A key with an interpolation in it depends on
the *type* of what is interpolated (`%lld` for an integer, `%@` for a string),
and that needs a compiler. Where one was guessed wrong here, Xcode adds the
right key on the first build and the wrong one simply never matches anything.

So the generator keeps entries it does not know about rather than deleting
them, and reports them by name:

```
471 strings  ios/SnapWorth/Localizable.xcstrings, 1 not in App.json
       untranslated: 'Held for %lld days'
```

That line means the string is shipping in English. Move it into the source
file, translate it, and regenerate.

Why not let Xcode own the whole thing: there is no Swift toolchain in this
repository's agent environment, and the CI runner builds only after these
checks have already passed. A source that is plain JSON can be reviewed as a
diff and checked in a second; a catalog that only a build can produce cannot.
The cost is that a missing or misspelled key fails silently — the lookup misses
and the English literal is shown, and nothing says so — which is what
`tools/check_localization.py` is for.

## Adding a string

1. Write it in the code as a literal SwiftUI takes as a key — `Text("…")`,
   `Button("…")`, `.navigationTitle("…")`, `.accessibilityLabel("…")` — or, for
   anything that is a plain `String`, as `String(localized: "…")`.
2. Add an entry to `App.json` or `Widgets.json` keyed by that exact English
   text.
3. Run `python3 tools/build_xcstrings.py`.
4. Commit the source **and** the regenerated catalog.

`tools/check_localization.py` fails CI if step 2 was skipped.

## Two targets, two catalogs

A widget extension cannot read the app's resources: `String(localized:)`
resolves against `Bundle.main`, which is the app in one target and the
extension in the other. The widget model, `ios/Shared/WidgetModel.swift` (see
the root `CLAUDE.md`), is one file compiled into both, so **every string it
uses must be in both catalogs**. `tools/check_localization.py` checks
`ios/Shared` against both and names the catalog an entry is missing from.
Seventeen strings are in both for that reason, which is most of
what the two catalogs have in common — the other three ("Scan", "No finds
yet", "Profit this month") are separate strings that happen to read the same
in the app and in a widget.

The share extension (#410) is a third target with a third catalog,
`Share.json` → `ios/SnapWorthShare/Localizable.xcstrings`, for the same
reason. It shares one file with the app, `ios/Shared/SharedImageInbox.swift`,
which has no user-facing strings, so nothing needs to be in both.

`AppShortcuts.json` → `ios/SnapWorth/AppShortcuts.xcstrings` holds the Siri
and Spotlight phrases in `SnapWorthShortcuts`. iOS reads that file by its name,
so it cannot be folded into `Localizable.xcstrings`. A phrase's key is its
English with `${applicationName}` where the code interpolates
`.applicationName`, and every translation must carry that token exactly once —
`build_xcstrings.py` fails on any that do not.

## Symbol generation is off, on purpose

`STRING_CATALOG_GENERATE_SYMBOLS` is `NO` in all four build configurations.
Xcode 26 otherwise turns every key into a Swift identifier, and eleven pairs in
these catalogs collide when it does: `Nothing scanned yet` (a widget's empty
state) against `nothing scanned yet` (the same fact mid-sentence, for
VoiceOver); `Copied` against `Copied!`; `Search finds` against `Search finds…`;
`Best flip` against `best flip`. Each pair is two strings a reader should see
differently, and the only way to keep the symbols is to bend the English until
an identifier generator is satisfied with it.

Nothing here uses the generated symbols — the code says `Text("…")` and
`String(localized: "…")` — so the setting is off and the copy stays as written.
`tools/build_xcstrings.py` fails if it is turned back on, because the
alternative is finding out four minutes into a build.

## Plurals

Romanian agrees at three boundaries where English agrees at one: `1`, `2–19`,
and `20` and up, where the noun takes *de* — "o zi", "3 zile", "20 **de** zile".
A key whose value depends on a count is written with all three:

```json
"%lld days": {
  "en": { "one": "%lld day", "other": "%lld days" },
  "ro": { "one": "o zi", "few": "%lld zile", "other": "%lld de zile" },
  "es": { "one": "%lld día", "other": "%lld días" },
  "de": { "one": "%lld Tag", "other": "%lld Tage" },
  "zh-Hans": "%lld 天"
}
```

English, Spanish, German, Dutch, Swedish and Danish inflect once, at 1, so they need `one` and
`other`. Romanian needs `few` as well. French, Italian and both Portugueses
need `one`, `many` and `other`: CLDR's `many` is for exact millions, which the
app never counts, so it carries the words of `other`; French and Brazilian Portuguese
put 0 in `one`; Italian and European Portuguese put it in `other`. Polish needs all four: `one` (1), `few` (2–4, 22–24, …), `many`
(0, 5–21, …) and `other`, which only fractions reach and which repeats `many`.
Czech and Slovak need the same four with other edges: `one` (1), `few` (2–4
only), `other` (0 and 5 upwards) and `many`, which only fractions reach and
which repeats `other`.
Chinese and Japanese do not inflect at all, so their value is
a plain string — one form covers every number, and writing it as a one-entry
plural would be a dictionary pretending to a distinction the language does not
make. The builder requires exactly those, and refuses a translation whose format specifiers disagree with the
source string — a `%@` where the code passes an `Int` is a crash at the moment
the string is shown, not a mistranslation. A plural form may leave the number
out entirely ("o zi", not "1 zi"); the rule still consumes the argument.

**One plural key can only agree with one number.** A sentence with two counts,
or a count and an amount, is assembled from parts: each count is inflected on
its own and then placed. `WeeklyDigest.body` and `TrendingCard.rowLabel` are
the worked examples.

## What is deliberately not translated

* **The privacy policy and the terms of service.** They are the English
  documents served at `api.snapworth.eu/privacy` and `/terms`, and a translated
  copy of a legal text is a second legal text to keep in step. The links, the
  headings in Settings, and "Last updated" around them are translated.
* **Listing copy.** `Condition.listingPhrase`, the marketplace fallback
  descriptions in `ListingService`, and the text `copyListing` puts on the
  clipboard are all input to, or output of, a listing the backend writes in
  English. Translating the app's half would produce a Romanian clause inside an
  English listing. `Condition.displayPhrase` is the same grade worded for the
  screen, and is translated.
* **Money.** `NumberFormatter.snapCurrency` is pinned to `en_US` and USD
  because the valuation is in dollars, whatever the phone's region. A Romanian
  user sees "$45–$90" because that is what the estimate is.
  Since 1.8.0 a line under the range restates it in the phone's currency
  ("≈ 185–370 lei · converted from US prices"), from the ECB's daily rates
  via `GET /rates` (`ConvertedPrice`). It is labelled as a conversion on
  purpose: it is not a local market price, and the dollar range stays the
  estimate.
* **Brand, feature and stored names** — "SnapWorth", "Thrift Flip",
  "Snap → Sell", marketplace names, and every enum `rawValue`. Raw values are
  persisted, sent to the backend, and used in SwiftData predicates and mail
  subjects; each of those enums has a separate translated `label`.

  `CFBundleDisplayName` and `CFBundleName` in `InfoPlist.json` are the one
  place a brand name is nonetheless listed in all five languages, with the same
  value in each. Leaving them out is what `SWIFT_EMIT_LOC_STRINGS = YES` turns
  into churn: Xcode re-extracts them on every build as untranslated entries the
  generator does not own, and the catalogs go dirty in the working tree for no
  reason. Written down, they carry `extractionState: manual` and Xcode leaves
  them alone. Five identical values are the point, not an oversight.
* **Server text this build has no words for.** An error body whose `code`
  this build does not know, or that has none (a backend from before the
  codes), shows the server's English `detail` in every language, and so does
  a confidence reason without a known code, or a list of reasons whose codes
  do not line up with it (`ServerCopy.text`,
  `ValuationDetail.shownConfidenceReasons`). The alternative is a fixed
  "Something went wrong", which tells the user less; a new code gets words in
  the build after it.
* **The confidence summary.** `confidence_summary`, the sentence at the top of
  "Why this price", is shown as the server wrote it, in English, in every
  language — to free users too, in the locked teaser
  (`ResultView.lockedDetailTeaser`). The server builds it from the score's band
  and its first two reasons and sends no code for it, and on a free scan the
  reasons' codes are blanked as Pro detail, so there is nothing here to word
  it from.
* **Model-written text.** The item name, brand, condition notes, what drives
  the value and how to improve the estimate are written by the model, which is
  prompted in English and is not told the app's language — a scan request
  carries none. Whether they should follow the app's language is a product
  decision that has not been taken.

`tools/check_localization.py` holds the same list, with the reasons, so a
string that is English on purpose is distinguishable from one that was
forgotten. The server and model text above has no literal in the Swift, so
there is nothing there for it to hold.

### Open: the model's reason for a not-resalable photo

When the model prices a photo at zero on purpose, the 422's `detail` opens with
its reason — "This is a photograph of a cooked meal." — and English shows it.
In Romanian, Spanish, German and Chinese this build shows its own general
sentence for `not_resalable` instead, so the reason is lost there: the loss
`_not_resalable_message` in `backend/main.py` was written to end, where the
user "was told to try again and never told why". That trade was made in code,
not by the owner, and it is theirs to make.

The alternative to put to them: the translated first sentence ("This doesn't
look like something with a resale value.") followed by the model's reason in
English. That needs the reason on its own, as a new field beside `detail`;
cutting it out of the English sentence would tie the client to the server's
wording.

## Conventions, per language

All three translations use the informal second person, matching the English
copy's register — `tu` in Romanian, `tú` in Spanish, `du` in German — and never
the formal form. iOS vocabulary follows Apple's own translations for each
language. Diacritics and sharp s are always written out.

### Romanian

* iOS vocabulary: *ecranul blocat* (Lock Screen), *Activități live* (Live
  Activities), *Centru de control*, *Setări*.
* The app's own nouns: a scan is a *scanare*, a find is a *găselniță*, the
  library is *Găselnițe*, the ledger is *Flipuri*, a flip stays a *flip*.
* Haul (the camera mode, one session of scanning item after item) is a *Lot*,
  and Haul mode is *Modul Lot*. The widgets' "haul" is the whole library and
  is a *Colecție* — see "Two meanings of haul" below.
* Quotation marks are the Romanian pair „ ", not " ".
* *ș* and *ț* are written with the comma below (U+0219, U+021B), not the
  cedilla forms.

### Spanish

* Peninsular Spanish, but avoiding anything that reads oddly in Latin America:
  *tú* rather than *vos*, and no *vosotros* — the app never addresses a group.
* iOS vocabulary: *Ajustes* (Settings), *pantalla bloqueada* (Lock Screen),
  *Actividades en vivo*, *Tiempo de uso* (Screen Time).
* The app's own nouns: a scan is an *escaneo*, a find is a *hallazgo*, the
  library is *Mis hallazgos*, the ledger is *Mis reventas*, a flip is a
  *reventa*, and thrifting is *segunda mano*.
* Haul (the camera mode, one session) is a *Lote* and Haul mode the *modo
  Lote*; the widgets' "haul", the whole library, is a *Colección*.
* Quotation marks are the Spanish angular pair « », not " ".
* Opening ¿ and ¡ are always written.

### German

* *du*, lower-case, as Vinted and Kleinanzeigen address their sellers. Never
  *Sie*, which would make a resale app sound like a bank.
* iOS vocabulary: *Einstellungen* (Settings), *Sperrbildschirm* (Lock Screen),
  *Live-Aktivitäten*, *Mitteilungen* (Notifications), *Bildschirmzeit*.
* The app's own nouns: a scan is a *Scan*, a find is a *Fund*, the library is
  *Meine Funde*, the ledger is *Meine Flips*, a flip stays a *Flip*, and
  thrifting is *Second Hand*.
* Haul (the camera mode, one session) is a *Stapel* and Haul mode the
  *Stapel-Modus*; the widgets' "haul", the whole library, is a *Sammlung*.
* Quotation marks are the German pair „ ", not " ".
* Compounds are written closed or hyphenated as German requires —
  *Wiederverkaufswert*, *Second-Hand-Tour*, *Gratis-Scan* — never spaced.

### Simplified Chinese

* Mainland conventions: `zh-Hans`, full-width punctuation （。，、：！？）, and
  Apple's own curly quotes “ ” rather than 「 」.
* A space sits between Chinese and any Latin text or digit — *扫描 %lld 次*,
  *升级 Pro* — which is Apple's own house style and is what makes a mixed line
  readable.
* iOS vocabulary: *设置* (Settings), *锁定屏幕* (Lock Screen), *实时活动*
  (Live Activities), *灵动岛* (Dynamic Island), *通知*, *屏幕使用时间*
  (Screen Time), *照片*, *邮件*.
* The app's own nouns: a scan is *扫描*, a find is *好物*, the library is
  *我的好物*, the ledger is *我的转卖*, a flip is *转卖*, a haul is *收获*, and
  thrifting is *淘货* / *二手*.
* Haul the camera mode — one session — is *批量* and Haul mode *批量模式*.
  *收获* above is the widgets' haul, the whole library.
* Two arguments swap order more often here than in any other language — Chinese
  puts the period before the price in "前 3 个月 9.99 美元" — so several entries
  use positional specifiers (`%1$@`, `%2$@`). The builder checks that each one
  refers to an argument that exists and reads it as the right type.

## Two meanings of haul

English uses "haul" twice. The widgets call the whole library a haul —
"Your haul", "Haul Value" — and Haul mode (#93) calls one session of
scanning item after item a haul. The translations keep them apart, because
the two are different things to a reader: *Colecție* / *Colección* /
*Sammlung* / *收获* for the library, *Lot* / *Lote* / *Stapel* / *批量* for
the session. The two catalogs are separate, so the key `Haul` holds one
meaning in each: the library in `Widgets.json`, the camera mode in
`App.json`. Whether the English should change too is the owner's call.

## Adding another language

Add the code to `knownRegions` in `project.pbxproj` and to `LANGUAGES` and
`REQUIRED` in `tools/build_xcstrings.py` — `REQUIRED` being the CLDR plural
categories that language actually uses — then add a value per entry in the
three source files and regenerate. Nothing in the Swift changes; the Romanian,
Spanish and German passes each needed none.

Note that the marketplaces the app knows are eBay, Poshmark, Mercari, Depop,
Vinted, OLX, Facebook, Xianyu and Kleinanzeigen, and since 1.12.1 leboncoin,
Wallapop, Subito, Marktplaats and メルカリ (Mercari Japan, a separate case from
the US Mercari). A language whose sellers use
none of them gets a translated app that still points them at the wrong places,
which is a product change and not a translation — Chinese needed Xianyu added
before it could ship, and that was the larger half of the work.

## Listings follow the marketplace, not the interface

A generated listing is read by buyers on the platform, not by its author, so
its language follows the marketplace. Xianyu's is written in Chinese and
Kleinanzeigen's in German, whatever language the seller's phone is in; since
1.12.1 leboncoin's in French, Wallapop's in Spanish, Subito's in Italian,
Marktplaats's in Dutch and メルカリ's in Japanese.
`Condition.xianyuPhrase`, `Condition.kleinanzeigenPhrase` and the five
added beside them (`leboncoinPhrase` … `mercariJPPhrase`) are separate
members from `Condition.listingPhrase` for exactly that reason — that one is an
input to English listing text — and each marketplace's entry in the backend's
`MARKETPLACE_GUIDANCE` says so to the model in as many words.

**The rule is single-country, not non-English.** Xianyu is China and
Kleinanzeigen is Germany, so each has a language, as do the five added in
1.12.1. Wallapop is the near case — it runs in Italy and Portugal too — and is
Spanish because Spain is nearly all of it and Italian sellers start on Subito. Vinted and OLX both operate
across a dozen countries and have no one language, so they stay English;
picking one from the seller's phone would put a German ad on a French listing.
eBay is the same case in reverse — international, and English is the sane
default.

The price in those listings is still in dollars. Converting would need an FX
rate the backend does not have, and a made-up yuan or euro figure is worse than
an honest dollar one.
