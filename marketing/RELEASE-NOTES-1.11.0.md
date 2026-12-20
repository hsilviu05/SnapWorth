# What's New — SnapWorth 1.11.0

## Scope

**Submit 1.11.0 (41).** 1.10.0 (40) is live. This is everything merged since
its archive commit `5168c6c`: #506 (the 1.11 quick wins) and #511 (the Reddit
feedback items plus Offer for the lot). It's a minor version because it adds
features.

`chore` caveat as always: the bump is a lower bound for 41, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 41)

| PR | What | Tier |
|----|------|------|
| #506 | Thrift Flip: **Pay up to**, the most to pay for an item to make the target profit | Free |
| #506 | Thrift Flip: net profit at the low, expected and best price | Pro |
| #506 | Thrift Flip and Snap → Sell start on the region's usual marketplace | Free |
| #506 | **Not this item? Fix it**: re-value a fresh result with a corrected brand and model | Pro |
| #511 | **Could also be**: up to two other identities under a photo result. Seeing them is free; tapping one runs the Pro re-value | Free / Pro |
| #511 | **What a photo can't show**: stains or smell, damaged or not working, missing parts. Each tick drops the condition one grade and re-prices | Free |
| #511 | Upload progress on the analysing overlay; "Slow connection" after 12 s | Free |
| #511 | "Where did you hear about SnapWorth?", asked once in the first three results | Free |
| #511 | **Offer for the lot** on the Haul summary | Pro (Haul is Pro) |
| this | What's New sheet for 1.11.0 | Once, after updating |

### Ships with the server (live once merged to `main`)

- #506: `/scan` takes an optional identity for the corrected re-read. Already
  deployed.
- #511: `alternative_identities` on photo scans (`SCAN_ALTERNATIVES=0` turns
  it off) and the neutral rack prompt `rack-v2`
  (`RACK_PROMPT_VERSION=rack-v1` rolls it back). The 1.10 app ignores the new
  key, so the server can go first.

**Order:** merge #511, then this PR. Railway deploys the backend on push to
`main`, so the reviewer's build talks to a server that sends alternatives.

### Privacy

Nothing new leaves the device except the `heard_about` analytics event: one
fixed value from a list, never typed text, not linked to identity. The
privacy manifest already declares Product Interaction for Analytics, so the
App Privacy label should not need to change. Confirm in App Store Connect that
the published label also lists Product Interaction → Analytics, not linked.
No new permission, so no new purpose string.

### TestFlight — What to Test

```
Please test on this build:
• Thrift Flip: enter a target profit. "Pay up to" shows the most to pay. The marketplace starts on your country's usual one.
• Pro: Thrift Flip shows net profit at the low, expected and best price.
• Scan something ambiguous. "Could also be" lists other matches. Tapping one asks free users for Pro and re-values for Pro.
• Under the condition chips, tick "What a photo can't show" boxes: the estimate drops; untick and it comes back. Save, reopen: the ticks are kept.
• On a slow connection, the analysing screen shows upload progress, then "Slow connection" after about 12 seconds.
• "Where did you hear about SnapWorth?" appears once, on one of your first three results, never beside the Pro offer.
• Pro: finish a haul. "Offer for the lot" shows a total; leaving an item out changes it.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] Upload progress on cellular, with certificate pinning still enforced on `/scan` (a proxy like Charles must still fail the scan).
- [ ] Update over 1.10.0 with finds saved: they open normally (lightweight migration for `conditionIssuesRaw`). No ticks shown on old finds.
- [ ] Could also be on a free account: tapping a name opens the paywall, no scan spent.
- [ ] Not this item? Fix it on Pro: the re-valued result replaces the old one, and saving keeps the corrected name.
- [ ] Offer for the lot with a low-confidence item: it counts at its low estimate. Leaving every item out doesn't crash or show a negative offer.
- [ ] Region marketplace: with the phone's region set to Germany, Romania and the US, Thrift Flip and Snap → Sell start on that region's usual marketplace.
- [ ] What's New shows once after the update, with 4 rows; "Offer for the lot" carries the Pro badge.
- [ ] Spot-check one non-English phone (de or ro): the new rows and the condition box are translated.
- [ ] iOS caches widget snapshots: remove and re-add the widget before trusting it.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] #511 merged and this PR merged; backend deployed; `/health/ready` OK.
- [ ] `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 41" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [x] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release, from a clean
      checkout of `main`. Organizer shows **1.11.0 (41)** for the app and all
      three extensions.
- [x] Upload once. A re-archive needs 42.

### 3. TestFlight
- [ ] 41 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.11.0`, select build **41**.
- [ ] Paste What's New in every language from `APP-STORE-PASTE-1.11.0.md`
      (project files).
- [ ] Paste name, subtitle and keywords in **every** language from
      `KEYWORDS-1.11.0.md` (project files). US name stays
      "SnapWorth: Thrift Scanner"; the subtitle becomes
      "What Is It Worth? Resale Value". This also removes the company names
      still in the live German, Spanish and Romanian keywords (Guideline 2.3.7).
- [ ] Portuguese (Portugal): paste the description from
      `APP-STORE-PASTE-1.10.0.md`; the live page still shows English.
- [ ] App Privacy: confirm as above. Screenshots: optional new one for Pay up to.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only). Review is usually slower Dec 23–27.

### Build 41 — the archive

- **Archive commit:** `31eb82c` (main after #512), from a clean worktree
- **Organizer creation date:** 2026-12-20 18:29:55 EET, Xcode 27.3 (27C47)
- **Upload:** 2026-12-20 18:32:58 EET, accepted, no warnings, delivery
  `db6b256f-9e07-4f75-b7cb-ce28a571c883`. App, widgets, share and stickers
  all 1.11.0 (41). Not submitted for review.
