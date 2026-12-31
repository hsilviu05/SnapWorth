# What's New — SnapWorth 1.13.0

## Scope

**Submit 1.13.0 (47)** once 1.12.1 (46) has a week of numbers to compare it
with: around 2027-01-07. 1.13.0 aims at retention and trial conversion: trial
tips from the day a trial starts, a checklist and a recap (PR 539), a clearer
Pro price, one likely price per result, free fixes in a free user's first week
and free scans that come back at local midnight (PR 547).

`chore` caveat as always: the bump is a lower bound for 47, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 47)

| What | Tier |
|------|------|
| **Trial tips** at 19:00 on days 1–3 of a trial, counted from its start, and a **recap** the evening before the trial-ending reminder (539) | Trial |
| **Trial checklist** on the camera while a trial runs (Snap → Sell, Ask Tag, Haul), with "Hide this list"; a capsule shows the trial's end (539) | Trial |
| **"Pro until …" / Keep Pro** when a trial's auto-renew is turned off, read from StoreKit's renewal status (539) | Trial, auto-renew off |
| **Paywall:** "1 week free, then $39.99/year" under the headline; the yearly card's grey caption is the price per month ("$3.34/month"), rounded up to the currency's minor unit; the billed amount stays the bold figure (3.1.2(c)). On narrow phones or large text both plan cards stack the price under the plan's name (547) | Free |
| **Result headline:** one likely price ("$45") with "Usually $40–$60" under it; "Not sure" with the range when confidence is low or the range is wide (high ≥ 3× low), and a next step (a label photo for Pro or the free week, otherwise a clearer photo) (547) | Free / Pro |
| **Free fixes:** in the first 7 days after a free install is first seen, one fix of each result ("Not this item?", "Could also be", the label re-read) does not use a free scan: "Free this week: fix it once without using a scan." (547) | Free, first week |
| **Free scans at local midnight:** the counter, "Next free scan at …", the reminder and the widget follow the zone the server counts in (547) | Free |
| What's New sheet for 1.13.0 (3 rows) | Once, after updating |

### Ships with the server

Deployed 2026-12-31 from `6000dec` (`/health` reports that commit). Every
request from 1.12.1 behaves as before: it sends no `X-Time-Zone`, `X-Fix-Offer`
or `fix_of`.

- `X-Time-Zone`: free scans count the subject's local day once a 1.13 build
  sends it; the zone is pinned per subject and may move once in 7 days, with
  the day's count carried across a move. `X-Quota-Time-Zone` names the zone.
- `X-Fix-Offer` / `X-Fix-Ref` / `fix_of`: the free fix. A refused fix is a 402
  that spends nothing.
- `tzdata` is pinned in `requirements.txt`, so the zone database does not
  depend on the base image. Without it every zone reads as unknown and free
  scans silently count UTC days.

### Privacy

New server-side data, all in the privacy policy (both copies, December 30,
2026): the time zone free scans are counted in (up to 400 days), the time a
device was first seen (up to 400 days), and for a free fix a 128-bit
fingerprint of the scanned photo with a keyed device tag (until the first week
ends). The last-scan time sent at a zone change is used and not kept. No new
permission. App Privacy label: owner to confirm before submitting. None of it
is linked to identity or used for tracking, and it serves fraud prevention
like the free-scan counts the label already covers, so it is expected to stay
unchanged. New analytics value: `free_fix_used` (`kind`).

### TestFlight — What to Test

```
Please test on this build:
• Pro page: "1 week free, then $39.99/year" under the headline, and the yearly price per month.
• A result: one price first, the usual range under it. A blurry photo says "Not sure".
• Fresh install, first week: fix a wrong item ("Not this item?") and check the day's free scan is still there.
• After the day's free scan: "Next free scan at 12:00 AM", your own midnight.
• Start a sandbox trial: the checklist on the camera, then turn off auto-renew and look for "Pro until".
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] What's New shows once with 3 rows, after updating from 1.12.1.
- [ ] Paywall, yearly selected: terms line, "$3.34/month" grey, "$39.99/year" bold. Monthly selected: "$4.99/month", no trial line.
- [ ] Paywall in German on a 320 pt phone (or Display Zoom), and at the largest accessibility text size: no price split, both cards the same layout.
- [ ] A result with a High estimate: one price and "Usually …". A low-confidence result: "Not sure", the range, a next step.
- [ ] Fresh install, free: fix a wrong item once → no scan used; a second fix of the same result → paywall, scan not used.
- [ ] Free user in New York (Settings → General → Date & Time): after the day's scan, "Next free scan at 12:00 AM"; the widget, after removing and re-adding it, says the same.
- [ ] Change the phone's time zone after a scan: the next free scan does not come back early.
- [ ] Sandbox trial: day-1 tip at 19:00, the camera checklist, "Hide this list"; auto-renew off → "Pro until <date>" and Keep Pro.
- [ ] Dark mode and VoiceOver on the result and the paywall.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] This PR merged; `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 47" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.
- [ ] Backend live at or after `6000dec` (`curl -s https://api.snapworth.eu/health`), with the `tzdata` pin deployed.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release, from a
      fresh pull of `main`. Organizer shows **1.13.0 (47)** for the app and all
      three extensions.
- [ ] Upload once. A re-archive needs 48.

### 3. TestFlight
- [ ] 47 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.13.0`, select build **47**.
- [ ] What's New in every language: `launch/APP-STORE-PASTE-1.13.0.md` (project files).
- [ ] Screenshots: the result and paywall screenshots show the old layout; retake them (guideline 2.3.3).

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 47 — the archive

- **Archive commit:** `9a61718` (PR 548's squash merge on `main`), from a fresh clone
- **Organizer creation date:** 2026-12-31, 02:41 UTC, Xcode 27.3 (27C47)
- **Uploaded:** 2026-12-31 with the App Store Connect API key, delivery
  `6c3eeed1-ee56-45e1-bca1-1798549782fe`; processed and valid. Export
  compliance as 46 (no non-exempt encryption). In the internal group "Test".
  47 is used: a code change to 1.13.0 now needs build 48.
- **Version page:** 1.13.0 (Prepare for Submission) has build 47 selected and
  What's New in all 21 localizations. Not submitted.
