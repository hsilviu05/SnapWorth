# Custom product pages in search

Four custom product pages (CPPs), each assigned keywords so that someone who
searches that word sees screenshots about it instead of the default page.
English (U.S.) first; the other locales follow once these have three to five
weeks of numbers.

## How it works (read 2026-12-08)

- Since WWDC 2025 a CPP can be assigned keywords in App Store Connect and then
  shows in organic search for them, in place of the default page. Up to 70
  CPPs. Apple: "each keyword combination is unique to a single product page",
  so a keyword goes on one page only.
  <https://developer.apple.com/app-store/custom-product-pages/>
- A CPP can only take keywords that are already in the version's **Keywords**
  field. Words in the name or subtitle (thrift, resale, value, worth, price,
  checker) cannot be assigned. That is from MobileAction's write-up, not from
  Apple's page; if App Store Connect offers more, it is wrong and Apple wins.
  <https://www.mobileaction.co/blog/custom-product-pages-meet-organic-search/>
- A CPP's screenshots, promotional text and keywords go through review, but
  they don't need a new build.
- Deep links need iOS 18, and the `pro`, `haul` and `rack` routes need 1.9.0
  or later (`STORE-DEEP-LINKS.md`). A new install goes through onboarding and
  drops the link; App Store Connect's own per-page downloads count those.
- Everything on `app_store_listing.md`'s *Claims this listing does not make*
  applies. No other company's name in promotional text (Guideline 2.3.7).
  Every Pro frame says Pro on the frame (2.3.2), and every screen is the app
  as it ships (2.3.3).

## The pages

The keywords field today (1.9.1, en-US):
`scanner,flip,flipping,resell,reseller,item,secondhand,vintage,estimate,profit,clothes,sneakers,haul`

`scanner`, `item`, `estimate` and `resell` stay on the default page. They are
the general "value anything" searches the default page already answers.

| Page (ASC name) | Keywords assigned | Deep link |
|---|---|---|
| `sneakers` | sneakers | `snapworth://scan?src=cpp_sneakers` |
| `vintage` | vintage, clothes, secondhand | `snapworth://scan?src=cpp_vintage` |
| `flippers` | flip, flipping, profit, reseller | `snapworth://flips?src=cpp_flippers` |
| `haul` | haul | `snapworth://haul?src=cpp_haul` |

### 1. sneakers

**Promotional text** (156 chars)
```
Snap any pair of sneakers for an instant resale estimate with a confidence level. Check the details with Pro's legit check, and track what every flip makes.
```

| # | Screen | Tier | Headline | Line under it |
|---|---|---|---|---|
| 1 | Result for a **sneaker** scan (needs capturing) | Free | What are your sneakers *worth?* | An AI resale estimate from one photo, with its confidence level. |
| 2 | Legit check verdict, disclaimer visible | **Pro** | Check the *details.* | With Pro: guided close-ups, read for the usual signs of a replica. Not a certification. |
| 3 | Thrift Flip | Free | Profit, after *fees.* | Shop price in, fees out: a verdict before you buy. Free with your daily scan. |
| 4 | My Flips | Free | Every flip, *tracked.* | What you paid, what it sold for, and what you made after fees. |
| 5 | Plans | — | One *free* scan, every day. | Then Pro, when you want more. Cancel anytime. |

### 2. vintage

**Promotional text** (166 chars)
```
Found a vintage piece on the rack? Snap it for an instant resale estimate, and with Pro read the care tag for a sharper one. Know before you buy. One free scan a day.
```

| # | Screen | Tier | Headline | Line under it |
|---|---|---|---|---|
| 1 | Result for a **vintage clothing** scan (needs capturing; a denim jacket or band tee) | Free | Vintage find? See what it's *worth.* | An AI resale estimate from one photo, with its confidence level. |
| 2 | Rack scan picks | **Pro** | Which one's *worth it?* | With Pro: one photo of a rail, shelf or bin, and the items most worth a closer look. |
| 3 | Care tag read on a result (needs capturing) | **Pro** | Read the *tag.* | With Pro: photograph the label for a sharper estimate. |
| 4 | Thrift Flip | Free | Profit, after *fees.* | Shop price in, fees out: a verdict before you buy. Free with your daily scan. |
| 5 | Plans | — | One *free* scan, every day. | Then Pro, when you want more. Cancel anytime. |

### 3. flippers

**Promotional text** (162 chars)
```
Know your profit before you buy. Add the shelf price, see what you'd make after marketplace fees, and track every flip from purchase to sale. One free scan a day.
```

| # | Screen | Tier | Headline | Line under it |
|---|---|---|---|---|
| 1 | Thrift Flip | Free | Profit, after *fees.* | Shop price in, fees out: a verdict before you buy. Free with your daily scan. |
| 2 | My Flips | Free | Every flip, *tracked.* | What you paid, what it sold for, and what you made after fees. |
| 3 | Snap → Sell | **Pro** | Your listing, already *written.* | With Pro: a title and description tailored to where you sell, on nine marketplaces. |
| 4 | Result | Free | What's it *worth?* | An AI resale estimate from one photo, with its confidence level. |
| 5 | Plans | — | One *free* scan, every day. | Then Pro, when you want more. Cancel anytime. |

The ledger's CSV export and profit history are Pro (description, *Pro adds*).
If frame 2 shows either, it says Pro on the frame.

### 4. haul

**Promotional text** (159 chars)
```
Brought home a whole haul? With Pro, snap item after item while each is valued, with a running total, then share it as slides. One free scan a day without Pro.
```

| # | Screen | Tier | Headline | Line under it |
|---|---|---|---|---|
| 1 | Haul mode with a running total | **Pro** | Scan a whole *haul.* | With Pro: snap item after item while each is valued, with a running total. |
| 2 | Haul summary | **Pro** | Your haul, *added up.* | With Pro: every item and its range, totalled. |
| 3 | Result | Free | What's it *worth?* | An AI resale estimate from one photo, with its confidence level. |
| 4 | My Flips | Free | Every flip, *tracked.* | What you paid, what it sold for, and what you made after fees. |
| 5 | Plans | — | One *free* scan, every day. | Then Pro, when you want more. Cancel anytime. |

Frames 1 and 2 are Pro and say so. Haul mode is Pro only (a free user who
opens it gets the paywall), so nothing on this page may suggest a free user
can scan a haul.

## What needs capturing

Three new screens, all on the shipping build. Use real items, never a sold
listing or comps (`SCREENSHOT-SPEC.md`, *Never show*):

1. A free-tier result for a pair of sneakers (page 1, frame 1)
2. A free-tier result for a vintage clothing piece (page 2, frame 1)
3. A Pro result after the care tag was read (page 2, frame 3)

Everything else reuses frames that `app_store_listing.md` already lists. Haul
summary (page 4, frame 2) needs capturing if it isn't already in the set.

## Setting it up in App Store Connect

1. App → **Custom Product Pages** → **+** → name it as in the table. Start
   from a copy of the default page, then replace the screenshots.
2. Paste the promotional text, set the deep link, and assign the keywords
   (each keyword on one page only).
3. **Submit for Review.** No build is needed.
4. After three to five weeks, compare each page against the default page in
   App Analytics → Acquisition: impressions, conversion rate, downloads. Keep
   what converts better and rework what doesn't.

## Later

- The same four pages in the 15 other locales, using each locale's own
  Keywords field. A caption in a language goes only over a screen captured
  in that language (`SCREENSHOT-SPEC.md` §5).
- If the 1.9.2 keywords change, check this mapping against them: a keyword
  that leaves the Keywords field drops off its page.
