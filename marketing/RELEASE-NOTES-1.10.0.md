# What's New — SnapWorth 1.10.0

## Scope

**Submit 1.10.0 (40).** European Portuguese (#503) and the top two non-eBay
answers from the 2026-11 feature vote (#504). It's a minor version because
there are two new features.

`chore` caveat as always: the bump is a lower bound for 40, not the build.
Record the archive commit and Organizer's date below.

### Ships in the binary (users get it only with 40)

| PR | What | Visible? |
|----|------|----------|
| #503 | European Portuguese (pt-PT) across the app, the widgets, Ask Tag and the listing | Yes, on a pt-PT phone |
| #504 | Scan a barcode in Type it instead: VisionKit reads an EAN-13, EAN-8 or UPC-E, `/barcode` names it, and the description fills the field. Get the value then prices it as a typed scan | Yes, on A12 and later |
| #504 | Shipping (optional) on a sold flip, subtracted from profit, with a new Shipping column in the CSV. Thrift Flip saves fees and shipping separately | Yes |
| #504 | What's New sheet for 1.10.0 | Yes, once, after updating |

### Ships with the server (#504, live once merged to `main`)

`POST /barcode`. It's free, spends no scan, and has its own limit of 15 an
hour per device. ISBNs go to Open Library first, and everything else goes to
UPCitemdb's trial endpoint, which allows **100 uncached lookups a day for the
whole server**. When that runs out, the app says lookup is unavailable and
asks for the title. To lift the cap, set `UPCITEMDB_KEY` to a paid plan's key;
no app release is needed. Optional: set `BARCODE_CONTACT` to the contact you
want Open Library to see in the User-Agent.

Before relying on the trial endpoint, read UPCitemdb's own terms for
commercial use. They were not verified when this was written.

**Order:** merge #504 (Railway deploys the backend on push to `main`) before
the build reaches testers or review. The reviewer will try the barcode button.

Privacy: only the barcode digits go from the server to Open Library or
UPCitemdb, with no device or user identifier. Nothing new is collected from
the user, so App Privacy is unchanged. The camera permission and its purpose
string are the ones the app already has. The Privacy Policy, both the served
copy and the one in the app, now names Open Library and UPCitemdb as service
providers, dated December 13, 2026.

### TestFlight — What to Test

```
Please test on this build:
• Scan tab → Type it instead → Scan a barcode. Point it at a book's barcode: the title and author fill the field. Get the value prices it.
• Try a game or DVD barcode, and a barcode the app can't find: it says so and leaves the field for typing.
• Mark a find Sold, add Shipping: profit drops by that amount; the CSV export has a Shipping column.
• Thrift Flip with a shipping cost, Save to My Flips: Fees and Shipping show separately on the find.
• Set the iPhone to Português (Portugal): the app, widgets and Ask Tag are in European Portuguese.
• Scans, purchases, restore and Redeem a code work as before.
```

### Device checks (once, before submitting)

- [ ] Barcode on a book (ISBN), a DVD or game (UPC), and a small UPC-E pack: each fills the field or says no match. No scan is spent until Get the value.
- [ ] Camera refused in Settings: Scan a barcode shows the camera placeholder, and Cancel returns to the sheet.
- [ ] Airplane mode: the lookup says it isn't available. Nothing crashes.
- [ ] VoiceOver: the button reads its hint, and the found description is announced.
- [ ] Update over 1.9.x with sold flips saved: they open normally with no prompt. Profit is unchanged; Shipping is empty.
- [ ] A sold flip with shipping: the My Flips totals and the widget's month profit include it.
- [ ] What's New shows once after the update.
- [ ] pt-PT phone: spot-check the scan screen, a result, My Flips, the paywall and a widget.
- [ ] iOS caches widget snapshots: remove and re-add the widget before trusting it.

---

## Release checklist (owner)

### 1. Before archiving
- [ ] #504 merged, backend deployed, and `/health/ready` OK.
- [ ] `main` includes the bump:
      `grep -m1 "CURRENT_PROJECT_VERSION = 40" ios/SnapWorth.xcodeproj/project.pbxproj`.
- [ ] CI green on that commit.

### 2. Archive
- [ ] Xcode 27 (`.xcode-version`), scheme **SnapWorth**, Release, from a clean
      checkout of `main`. Organizer shows **1.10.0 (40)** for the app and all
      three extensions.
- [x] Upload once. A re-archive needs 41.

### 3. TestFlight
- [ ] 40 has no *Missing Compliance* badge.
- [ ] Paste *What to Test*, then run the device checks above.

### 4. Version page
- [ ] Create version `1.10.0`, select build **40**.
- [ ] Add the **Portuguese (Portugal)** localization and paste its fields from
      `marketing/app_store_listing.pt-PT.md`.
- [ ] Paste What's New in every language from `APP-STORE-PASTE-1.10.0.md`
      (project files).
- [ ] App Privacy: no change. Screenshots: unchanged.

### 5. Release
- [ ] Phased Release for Automatic Updates: on.
- [ ] Submit for review (owner only).

### Build 40 — the archive

- **Archive commit:** `5168c6c` (main after #504), from a clean worktree
- **Organizer creation date:** 2026-12-13 23:45:11 EET, Xcode 27.2
- **Upload:** 2026-12-13 23:48:28 EET, accepted, no warnings. App, widgets,
  share and stickers all 1.10.0 (40). Not submitted for review.
