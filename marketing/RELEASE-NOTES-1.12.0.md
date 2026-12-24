# What's New — SnapWorth 1.12.0

## Scope

**Submit 1.12.0 (42).** 1.11.0 (41) is the build before it. This is the
2026-12-24 audit's fixes plus the first half of the screen simplification
(Result, Paywall, Scan). My Finds, My Flips and Settings follow in 1.12.1.
It's a minor version because the layout of three main screens changes.

`chore` caveat as always: the bump is a lower bound for 42, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 42)

| What | Tier |
|------|------|
| **Result:** about 6 cards instead of ~14; one "Do more with this find" Pro card instead of 7 locked teasers; Next step (copy listing, track it), Improve the estimate (condition, boxes, tag photo, fix it) folded once the price shows; sale details in a sheet; a failed save shown under the photo | Free / Pro |
| **Paywall:** buy button, auto-renew terms, Restore, Invite code, Terms and Privacy pinned to the bottom; 4 benefits plus "See everything in Pro" | — |
| **Scan:** Photo · Haul · Rack · Flip mode switcher; Type it, Extra photos, Daily guess and the thrift run in a "More ways to scan" sheet; one status capsule for scans left, next free scan, reminder, streak and Upgrade | Free / Pro |
| "What a photo can't show": every tick lowers the estimate, also past Used (`PricingRules` 3 re-expresses stored values once) | Free |
| Barcode scanner asks for the camera instead of pointing at Settings when it was never asked | Free |
| A photo shared while the Extra photos tray is open is valued, not dropped | Pro |
| `snapworth://pro` ignored while a Haul is open | — |
| Camera purpose string mentions barcodes (16 languages) | — |
| Weekly reminder punctuation right in Japanese and Chinese | — |
| My Flips (free): "Avg ROI this month", "Best flip this month" | Free |
| Feature vote no longer offers what already shipped | Free |
| Referral links checked against Apple's and our own host | — |
| What's New sheet for 1.12.0 (3 rows) | Once, after updating |

### Known limitation

Share-card "items sold" / "items scanned" still pick between two forms, so Polish, Czech and Slovak use the wrong plural for some counts. A plural key whose forms leave the number out is what would fix it, and Xcode 27's string catalog compiler refuses one ("Plural variation requires referencing the number in the string").

### Ships with the server

Nothing. No backend change.

### Privacy

Nothing new leaves the device. No new permission. The camera purpose string
changed wording only (barcodes have been read since 1.10), which brings it in
line with Guideline 5.1.1. App Privacy label unchanged.

### TestFlight — What to Test

```
Please test on this build:
• Scan an item. The result is shorter: price, Next step, Improve the estimate, and (free) one Pro card. Mark it Sold: the sale details open in a sheet.
• Tick "Damaged or not working" on a find read as Used: the estimate drops.
• Camera: switch between Photo, Haul, Rack and Flip under the viewfinder. The ••• button opens Type it, Extra photos, Daily guess and the thrift run.
• Free: tap the capsule at the top right for the next free scan, the reminder and Upgrade.
• Open the paywall: the buy button is visible without scrolling. Restore, Terms and Privacy are under it.
• Fresh install, "Type it instead", then Scan a barcode: iOS asks for the camera.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] Paywall on iPhone SE and Pro Max at default text size: CTA visible without scrolling, the bar never covers the plans. At the largest accessibility size the bar sits at the end of the scroll.
- [ ] Paywall in German and Romanian: the link row wraps, nothing truncates.
- [ ] Result, free first scan with "Guess before the estimate" on: covered card, then Improve open; after Reveal, Improve folds and the Pro card shows "Try Pro free for 3 days" only when the account is trial-eligible.
- [ ] Result, Pro: "Tailor for a marketplace" holds Snap → Sell; Why this price; Legit check and Tag's tips rows.
- [ ] Result: mark Sold, enter a price, Done; the summary row reopens the sheet; the sold-at-profit review prompt waits for the sheet to close.
- [ ] Result with a label photo taken at scan time: "Sharpen this estimate" never flashes.
- [ ] Scan: each mode for free and Pro; back on Photo after returning; Haul waiting badge.
- [ ] Scan: with the ••• sheet open, fire `snapworth://haul`, `snapworth://pro` and the Daily guess widget: each appears after the sheet closes.
- [ ] Scan: start a thrift run from the sheet, see "Run on", end it from its menu.
- [ ] Update over 1.11.0 with a find that has two ticks on a Good item: its value in My Finds drops once and stays.
- [ ] VoiceOver: shutter first on the camera; failed-save banner first on the result.
- [ ] Dark mode on all three screens.
- [ ] What's New shows once with 3 rows.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] This PR merged; `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 42" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release, from a clean
      checkout of `main`. Organizer shows **1.12.0 (42)** for the app and all
      three extensions.
- [ ] Upload once. A re-archive needs 43.

### 3. TestFlight
- [ ] 42 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.12.0`, select build **42**.
- [ ] What's New in every language: see `APP-STORE-PASTE-1.12.0.md` (project files).
- [ ] Screenshots: the result and camera screenshots now show the old layout.
      Retake them for 1.12.0 or 1.12.1 (Guideline 2.3.3: screenshots must show
      the app in use).

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 42 — the archive

- **Archive commit:** `a4d442c` (this PR's branch, before the squash merge).
  Only these release notes changed after it, so the squash commit on `main`
  builds the same binary.
- **Organizer creation date:** 2026-12-24
- **Uploaded:** 2026-12-24, delivery `9612161a-f48b-4aa7-9628-31481a261569`.
  All 1405 tests passed on that commit (Xcode 27.3, iOS 27.2 simulator).
  42 is used: a code change to 1.12.0 now needs a new archive and build 43,
  which 1.12.1 has already taken, so 1.12.1 would then move to 44.
